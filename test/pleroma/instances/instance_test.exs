# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: test/pleroma/instances/instance_test.exs
# Purpose: Exercise bounded instance probes and persistent federation health.
# Responsibilities: Cover recovery, metadata races and concurrent health writers.
# This file does not contact production peers or change federation policy.

defmodule Pleroma.Instances.InstanceTest do
  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.Tests.ObanHelpers
  alias Pleroma.Web.CommonAPI

  use Pleroma.DataCase

  import ExUnit.CaptureLog
  import Pleroma.Factory

  setup_all do: clear_config([:instance, :federation_reachability_timeout_days], 1)

  describe "set_reachable/1" do
    test "clears `unreachable_since` of existing matching Instance record having non-nil `unreachable_since`" do
      unreachable_since = NaiveDateTime.to_iso8601(NaiveDateTime.utc_now())
      instance = insert(:instance, unreachable_since: unreachable_since)

      assert {:ok, instance} = Instance.set_reachable(instance.host)
      refute instance.unreachable_since
    end

    test "keeps nil `unreachable_since` of existing matching Instance record having nil `unreachable_since`" do
      instance = insert(:instance, unreachable_since: nil)

      assert {:ok, instance} = Instance.set_reachable(instance.host)
      refute instance.unreachable_since
    end

    test "creates a reachable Instance record in case of no existing matching record" do
      host = "reachable-#{System.unique_integer([:positive])}.example"

      unrelated =
        insert(:instance,
          unreachable_since: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        )

      refute Repo.get_by(Instance, host: host)
      assert {:ok, instance} = Instance.set_reachable(host)

      assert instance.host == host
      refute instance.unreachable_since

      assert [%Instance{host: ^host, unreachable_since: nil}] =
               Repo.all(Ecto.Query.from(i in Instance, where: i.host == ^host))

      assert Instance.reachable?(host)
      assert Repo.get!(Instance, unrelated.id).unreachable_since == unrelated.unreachable_since
    end
  end

  describe "set_unreachable/1" do
    test "creates new record having `unreachable_since` to current time if record does not exist" do
      assert {:ok, instance} = Instance.set_unreachable("https://domain.com/path")

      instance = Repo.get(Instance, instance.id)
      assert instance.unreachable_since
      assert "domain.com" == instance.host
    end

    test "sets `unreachable_since` of existing record having nil `unreachable_since`" do
      instance = insert(:instance, unreachable_since: nil)
      refute instance.unreachable_since

      assert {:ok, _} = Instance.set_unreachable(instance.host)

      instance = Repo.get(Instance, instance.id)
      assert instance.unreachable_since
    end

    test "does NOT modify `unreachable_since` value of existing record in case it's present" do
      instance =
        insert(:instance, unreachable_since: NaiveDateTime.add(NaiveDateTime.utc_now(), -10))

      assert instance.unreachable_since
      initial_value = instance.unreachable_since

      assert {:ok, _} = Instance.set_unreachable(instance.host)

      instance = Repo.get(Instance, instance.id)
      assert initial_value == instance.unreachable_since
    end
  end

  describe "set_unreachable/2" do
    test "sets `unreachable_since` value of existing record in case it's newer than supplied value" do
      instance =
        insert(:instance, unreachable_since: NaiveDateTime.add(NaiveDateTime.utc_now(), -10))

      assert instance.unreachable_since

      past_value = NaiveDateTime.add(NaiveDateTime.utc_now(), -100)
      assert {:ok, _} = Instance.set_unreachable(instance.host, past_value)

      instance = Repo.get(Instance, instance.id)
      assert past_value == instance.unreachable_since
    end

    test "does NOT modify `unreachable_since` value of existing record in case it's equal to or older than supplied value" do
      instance =
        insert(:instance, unreachable_since: NaiveDateTime.add(NaiveDateTime.utc_now(), -10))

      assert instance.unreachable_since
      initial_value = instance.unreachable_since

      assert {:ok, _} = Instance.set_unreachable(instance.host, NaiveDateTime.utc_now())

      instance = Repo.get(Instance, instance.id)
      assert initial_value == instance.unreachable_since
    end
  end

  describe "health recording" do
    setup do
      clear_config([:instances, :reachability_backoff_base_minutes], 30)
      clear_config([:instances, :reachability_backoff_max_minutes], 60)
    end

    test "records failures with a bounded backoff window" do
      assert {:ok, _instance} =
               Instance.set_unreachable(
                 "backoff.example",
                 Instances.reachability_datetime_threshold()
               )

      assert {:ok, instance} =
               Instance.record_failure("backoff.example", :timeout, source: "test")

      assert instance.metadata.failure_count == 1
      assert instance.metadata.last_failure_reason == "test:timeout"
      assert instance.metadata.last_status == "unreachable"
      assert %DateTime{} = instance.metadata.backoff_until

      refute Enum.any?(
               Instance.get_consistently_unreachable(),
               fn {host, _unreachable_since} -> host == "backoff.example" end
             )
    end

    test "records success and clears failure state" do
      assert {:ok, _instance} =
               Instance.record_failure("https://restored.example/users/alice", :timeout,
                 source: "test"
               )

      assert {:ok, instance} =
               Instance.record_success("https://restored.example/users/alice", source: "test")

      refute instance.unreachable_since
      assert instance.host == "restored.example"
      assert instance.metadata.failure_count == 0
      assert instance.metadata.last_status == "reachable"
      refute instance.metadata.backoff_until
    end

    test "does not rewrite an already healthy delivery endpoint" do
      inbox = "https://delivery.example/users/alice/inbox"

      assert {:ok, first} = Instance.record_delivery_success(inbox, source: "test")
      assert {:ok, second} = Instance.record_delivery_success(inbox, source: "test")

      assert second.updated_at == first.updated_at
      assert second.metadata.last_success_at == first.metadata.last_success_at
      assert second.metadata.delivery_endpoints == first.metadata.delivery_endpoints
    end

    test "records a successful transition after a delivery failure" do
      inbox = "https://recovered-delivery.example/users/alice/inbox"

      assert {:ok, failed} = Instance.record_delivery_failure(inbox, :timeout, source: "test")
      assert failed.unreachable_since

      assert {:ok, recovered} = Instance.record_delivery_success(inbox, source: "test")

      refute recovered.unreachable_since
      assert recovered.metadata.failure_count == 0

      assert [%{"failure_count" => 0, "last_status" => "success", "url" => ^inbox}] =
               recovered.metadata.delivery_endpoints
    end

    test "an HTTP delivery failure does not mark the responding host unreachable" do
      inbox = "https://responding-error.example/users/alice/inbox"

      assert {:ok, instance} =
               Instance.record_delivery_failure(inbox, {:http, 500},
                 source: "test",
                 status: 500
               )

      refute instance.unreachable_since
      assert [%{"failure_count" => 1, "url" => ^inbox}] = instance.metadata.delivery_endpoints
    end

    test "success clears database failures despite a stale healthy cache entry" do
      inbox = "https://stale-healthy-cache.example/users/alice/inbox"
      assert {:ok, healthy} = Instance.record_delivery_success(inbox, source: "test")
      assert {:ok, _failed} = Instance.record_delivery_failure(inbox, :timeout, source: "test")

      Pleroma.Instances.Cache.sync(healthy)

      assert {:ok, recovered} = Instance.record_delivery_success(inbox, source: "test")
      stored = Repo.get!(Instance, recovered.id)
      refute stored.unreachable_since
      assert stored.metadata.failure_count == 0
      assert [%{"failure_count" => 0, "url" => ^inbox}] = stored.metadata.delivery_endpoints
    end

    test "concurrent database connections preserve every delivery failure" do
      host = "concurrent-health-#{System.unique_integer([:positive])}.example"

      # Separate sandbox connections are essential: sharing the ordinary
      # test transaction would serialize the calls before our host lock.
      on_exit(fn ->
        Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
          Repo.delete_all(Ecto.Query.from(instance in Instance, where: instance.host == ^host))
        end)

        Pleroma.Instances.Cache.sync(host, nil)
      end)

      1..12
      |> Task.async_stream(
        fn index ->
          Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
            inbox = "https://#{host}/inbox/#{rem(index, 2)}"
            Instance.record_delivery_failure(inbox, :timeout, source: "test")
          end)
        end,
        max_concurrency: 4,
        timeout: 10_000
      )
      |> Enum.each(fn result -> assert {:ok, {:ok, %Instance{}}} = result end)

      instance = Repo.get_by!(Instance, host: host)
      assert instance.metadata.failure_count == 12
      assert length(instance.metadata.delivery_endpoints) == 2

      Enum.each(instance.metadata.delivery_endpoints, fn endpoint ->
        assert endpoint["failure_count"] == 6
      end)
    end
  end

  describe "get_or_update_favicon/1" do
    test "Scrapes favicon URLs" do
      Tesla.Mock.mock(fn %{url: "https://favicon.example.org/"} = request ->
        assert request.opts[:public_only] == true

        %Tesla.Env{
          status: 200,
          body: ~s[<html><head><link rel="icon" href="/favicon.png"></head></html>]
        }
      end)

      assert "https://favicon.example.org/favicon.png" ==
               Instance.get_or_update_favicon(URI.parse("https://favicon.example.org/"))
    end

    test "Returns nil on too long favicon URLs" do
      long_favicon_url =
        "https://Lorem.ipsum.dolor.sit.amet/consecteturadipiscingelit/Praesentpharetrapurusutaliquamtempus/Mauriseulaoreetarcu/atfacilisisorci/Nullamporttitor/nequesedfeugiatmollis/dolormagnaefficiturlorem/nonpretiumsapienorcieurisus/Nullamveleratsem/Maecenassedaccumsanexnam/favicon.png"

      Tesla.Mock.mock(fn %{url: "https://long-favicon.example.org/"} ->
        %Tesla.Env{
          status: 200,
          body:
            ~s[<html><head><link rel="icon" href="] <> long_favicon_url <> ~s["></head></html>]
        }
      end)

      assert capture_log(fn ->
               assert nil ==
                        Instance.get_or_update_favicon(
                          URI.parse("https://long-favicon.example.org/")
                        )
             end) =~
               "Instance.get_or_update_favicon(\"long-favicon.example.org\") error: %Postgrex.Error{"
    end

    test "Handles not getting a favicon URL properly" do
      Tesla.Mock.mock(fn %{url: "https://no-favicon.example.org/"} ->
        %Tesla.Env{
          status: 200,
          body: ~s[<html><head><h1>I wil look down and whisper "GNO.."</h1></head></html>]
        }
      end)

      refute capture_log(fn ->
               assert nil ==
                        Instance.get_or_update_favicon(
                          URI.parse("https://no-favicon.example.org/")
                        )
             end) =~ "Instance.scrape_favicon(\"https://no-favicon.example.org/\") error: "
    end

    test "Doesn't scrapes unreachable instances" do
      instance = insert(:instance, unreachable_since: Instances.reachability_datetime_threshold())
      url = "https://" <> instance.host

      assert capture_log(fn -> assert nil == Instance.get_or_update_favicon(URI.parse(url)) end) =~
               "Instance.scrape_favicon(\"#{url}\") ignored unreachable host"
    end
  end

  test "ignores oversized favicon HTML" do
    Tesla.Mock.mock(fn %{url: "https://oversized-favicon.example.org/"} ->
      %Tesla.Env{
        status: 200,
        body:
          ~s[<html><head><link rel="icon" href="/favicon.png"></head></html>] <>
            String.duplicate("a", 1_048_576)
      }
    end)

    assert is_nil(
             Instance.get_or_update_favicon(URI.parse("https://oversized-favicon.example.org/"))
           )
  end

  describe "get_or_update_metadata/1" do
    test "a successful probe preserves delivery failures recorded during the request" do
      host = "metadata-delivery-race.example.org"
      inbox = "https://#{host}/inbox"
      assert {:ok, _healthy} = Instance.record_delivery_success(inbox, source: "test")

      discovery_url = "https://#{host}/.well-known/nodeinfo"
      nodeinfo_url = "https://#{host}/nodeinfo/2.0"

      Tesla.Mock.mock(fn
        %{url: ^discovery_url} ->
          assert {:ok, _failed} =
                   Instance.record_delivery_failure(inbox, :timeout, source: "test")

          %Tesla.Env{
            status: 200,
            body:
              Jason.encode!(%{
                "links" => [
                  %{
                    "rel" => "http://nodeinfo.diaspora.software/ns/schema/2.0",
                    "href" => "https://#{host}/nodeinfo/2.0"
                  }
                ]
              })
          }

        %{url: ^nodeinfo_url} ->
          %Tesla.Env{status: 200, body: ~s({"software":{"name":"mastodon","version":"4.1.0"}})}
      end)

      assert %{software_name: "mastodon"} =
               Instance.get_or_update_metadata(URI.parse("https://#{host}/"))

      instance = Repo.get_by!(Instance, host: host)
      assert instance.unreachable_since
      assert instance.metadata.failure_count == 1
      assert instance.metadata.backoff_until
      assert [%{"failure_count" => 1, "url" => ^inbox}] = instance.metadata.delivery_endpoints
      assert instance.metadata.software_name == "mastodon"
    end

    test "a failed probe does not restore health from before a successful delivery" do
      host = "metadata-recovery-race.example.org"
      inbox = "https://#{host}/inbox"
      assert {:ok, _failed} = Instance.record_delivery_failure(inbox, :timeout, source: "test")

      discovery_url = "https://#{host}/.well-known/nodeinfo"

      Tesla.Mock.mock(fn %{url: ^discovery_url} ->
        assert {:ok, _recovered} = Instance.record_delivery_success(inbox, source: "test")
        {:error, :timeout}
      end)

      Instance.get_or_update_metadata(URI.parse("https://#{host}/"))

      instance = Repo.get_by!(Instance, host: host)
      refute instance.unreachable_since
      assert instance.metadata.failure_count == 0
      refute instance.metadata.backoff_until
      assert [%{"failure_count" => 0, "url" => ^inbox}] = instance.metadata.delivery_endpoints
      assert instance.metadata_updated_at
    end

    test "does not fetch a private NodeInfo URL advertised by a remote server" do
      Tesla.Mock.mock(fn
        %{url: "https://unsafe-nodeinfo.example.org/.well-known/nodeinfo"} ->
          %Tesla.Env{
            status: 200,
            body:
              Jason.encode!(%{
                "links" => [
                  %{
                    "rel" => "http://nodeinfo.diaspora.software/ns/schema/2.1",
                    "href" => "http://127.0.0.1/nodeinfo/2.1"
                  }
                ]
              })
          }

        %{url: "http://127.0.0.1/nodeinfo/2.1"} ->
          send(self(), :private_nodeinfo_requested)
          %Tesla.Env{status: 200, body: ~s({"software":{"name":"unsafe"}})}
      end)

      assert nil ==
               Instance.get_or_update_metadata(URI.parse("https://unsafe-nodeinfo.example.org/"))

      refute_received :private_nodeinfo_requested
    end

    test "does not follow a NodeInfo discovery redirect to a private address" do
      Tesla.Mock.mock(fn
        %{url: "https://redirect-nodeinfo.example.org/.well-known/nodeinfo"} ->
          %Tesla.Env{
            status: 302,
            headers: [{"location", "http://127.0.0.1/nodeinfo"}],
            body: ""
          }

        %{url: "http://127.0.0.1/nodeinfo"} ->
          send(self(), :private_nodeinfo_redirect_requested)
          %Tesla.Env{status: 200, body: ~s({"links":[]})}
      end)

      assert nil ==
               Instance.get_or_update_metadata(
                 URI.parse("https://redirect-nodeinfo.example.org/")
               )

      refute_received :private_nodeinfo_redirect_requested
    end

    test "rejects a NodeInfo redirect loop that differs only by fragment" do
      host = "loop-nodeinfo.example.org"
      discovery_url = "https://#{host}/.well-known/nodeinfo"
      nodeinfo_url = "https://#{host}/nodeinfo/2.0"
      requests = :counters.new(1, [])

      Tesla.Mock.mock(fn
        %{url: ^discovery_url} ->
          :counters.add(requests, 1, 1)

          %Tesla.Env{
            status: 200,
            body:
              Jason.encode!(%{
                "links" => [
                  %{
                    "rel" => "http://nodeinfo.diaspora.software/ns/schema/2.0",
                    "href" => nodeinfo_url
                  }
                ]
              })
          }

        %{url: ^nodeinfo_url} ->
          :counters.add(requests, 1, 1)

          %Tesla.Env{
            status: 302,
            headers: [{"location", discovery_url <> "#again"}],
            body: ""
          }
      end)

      assert nil == Instance.get_or_update_metadata(URI.parse("https://#{host}/"))
      assert 2 == :counters.get(requests, 1)
    end

    test "Scrapes Wildebeest NodeInfo" do
      Tesla.Mock.mock(fn
        %{url: "https://wildebeest.example.org/.well-known/nodeinfo"} ->
          %Tesla.Env{
            status: 200,
            body: File.read!("test/fixtures/wildebeest-well-known-nodeinfo.json")
          }

        %{url: "https://wildebeest.example.org/nodeinfo/2.1"} ->
          %Tesla.Env{
            status: 200,
            body: File.read!("test/fixtures/wildebeest-nodeinfo21.json")
          }
      end)

      expected = %{
        software_name: "wildebeest",
        software_repository: "https://github.com/cloudflare/wildebeest",
        software_version: "0.0.1"
      }

      assert expected ==
               Instance.get_or_update_metadata(URI.parse("https://wildebeest.example.org/"))

      expected = %Pleroma.Instances.Instance.Pleroma.Instances.Metadata{
        software_name: "wildebeest",
        software_repository: "https://github.com/cloudflare/wildebeest",
        software_version: "0.0.1"
      }

      assert expected ==
               Repo.get_by(Pleroma.Instances.Instance, %{host: "wildebeest.example.org"}).metadata
    end

    test "Scrapes Mastodon NodeInfo" do
      Tesla.Mock.mock(fn
        %{url: "https://mastodon.example.org/.well-known/nodeinfo"} ->
          %Tesla.Env{
            status: 200,
            body: File.read!("test/fixtures/mastodon-well-known-nodeinfo.json")
          }

        %{url: "https://mastodon.example.org/nodeinfo/2.0"} ->
          %Tesla.Env{
            status: 200,
            body: File.read!("test/fixtures/mastodon-nodeinfo20.json")
          }
      end)

      expected = %{
        software_name: "mastodon",
        software_version: "4.1.0"
      }

      assert expected ==
               Instance.get_or_update_metadata(URI.parse("https://mastodon.example.org/"))
    end

    test "Scrapes NodeInfo links with nonstandard rel values" do
      Tesla.Mock.mock(fn
        %{url: "https://funkwhale.example.org/.well-known/nodeinfo"} ->
          %Tesla.Env{
            status: 200,
            body:
              Jason.encode!(%{
                "links" => [
                  %{
                    "rel" => "https://docs.funkwhale.audio/swagger/schema.yml",
                    "href" => "https://funkwhale.example.org/api/v2/instance/nodeinfo/2.1"
                  }
                ]
              })
          }

        %{url: "https://funkwhale.example.org/api/v2/instance/nodeinfo/2.1"} ->
          %Tesla.Env{
            status: 200,
            body:
              Jason.encode!(%{
                "software" => %{
                  "name" => "funkwhale",
                  "version" => "1.4.0"
                }
              })
          }
      end)

      expected = %{
        software_name: "funkwhale",
        software_version: "1.4.0"
      }

      assert expected ==
               Instance.get_or_update_metadata(URI.parse("https://funkwhale.example.org/"))
    end
  end

  test "delete_users_and_activities/1 deletes remote instance users and activities" do
    [mario, luigi, _peach, wario] =
      users = [
        insert(:user, nickname: "mario@mushroom.kingdom", name: "Mario"),
        insert(:user, nickname: "luigi@mushroom.kingdom", name: "Luigi"),
        insert(:user, nickname: "peach@mushroom.kingdom", name: "Peach"),
        insert(:user, nickname: "wario@greedville.biz", name: "Wario")
      ]

    {:ok, post1} = CommonAPI.post(mario, %{status: "letsa go!"})
    {:ok, post2} = CommonAPI.post(luigi, %{status: "itsa me... luigi"})
    {:ok, post3} = CommonAPI.post(wario, %{status: "WHA-HA-HA!"})
    Instances.set_consistently_unreachable("mushroom.kingdom")

    {:ok, reachability_job} =
      Pleroma.Workers.ReachabilityWorker.new(%{"domain" => "mushroom.kingdom"})
      |> Oban.insert()

    {:ok, job} = Instance.delete_users_and_activities("mushroom.kingdom")
    :ok = ObanHelpers.perform(job)

    [mario, luigi, peach, wario] = Repo.reload(users)

    refute mario.is_active
    refute luigi.is_active
    refute peach.is_active
    refute peach.name == "Peach"

    assert wario.is_active
    assert wario.name == "Wario"

    assert [nil, nil, %{}] = Repo.reload([post1, post2, post3])
    refute Repo.get_by(Instance, host: "mushroom.kingdom")
    assert %{state: "cancelled"} = Repo.get(Oban.Job, reachability_job.id)
  end
end

# end of test/pleroma/instances/instance_test.exs
