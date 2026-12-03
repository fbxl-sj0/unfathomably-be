# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.ReachabilityWorkerTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Instances
  alias Pleroma.Workers.ReachabilityWorker

  setup do
    clear_config([:instance, :federation_reachability_timeout_days], 1)
  end

  test "leaves failed probe scheduling to the persistent instance backoff" do
    job = ReachabilityWorker.new(%{"domain" => "backoff.example"})

    assert Ecto.Changeset.get_field(job, :max_attempts) == 1
  end

  test "marks instances reachable when NodeInfo answers" do
    Instances.set_unreachable("nodeinfo.example", Instances.reachability_datetime_threshold())

    Tesla.Mock.mock(fn %{url: "https://nodeinfo.example/.well-known/nodeinfo"} ->
      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "links" => [
              %{
                "rel" => "http://nodeinfo.diaspora.software/ns/schema/2.0",
                "href" => "https://nodeinfo.example/nodeinfo/2.0"
              }
            ]
          })
      }
    end)

    assert {:ok, _} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => "nodeinfo.example"}})

    assert Instances.reachable?("nodeinfo.example")
  end

  test "marks instances reachable when a known actor answers WebFinger" do
    insert(:user,
      local: false,
      nickname: "alice@webfinger.example",
      ap_id: "https://webfinger.example/users/alice"
    )

    Instances.set_unreachable("webfinger.example", Instances.reachability_datetime_threshold())

    Tesla.Mock.mock(fn
      %{url: "https://webfinger.example/.well-known/nodeinfo"} ->
        %Tesla.Env{status: 404, body: ""}

      %{url: "https://webfinger.example/.well-known/webfinger?resource=" <> _} ->
        %Tesla.Env{
          status: 200,
          body:
            Jason.encode!(%{
              "subject" => "acct:alice@webfinger.example",
              "links" => [
                %{
                  "rel" => "self",
                  "type" => "application/activity+json",
                  "href" => "https://webfinger.example/users/alice"
                }
              ]
            })
        }
    end)

    assert {:ok, _} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => "webfinger.example"}})

    assert Instances.reachable?("webfinger.example")
  end

  test "does not repeat a NodeInfo transport failure as a WebFinger probe" do
    insert(:user,
      local: false,
      nickname: "alice@offline.example",
      ap_id: "https://offline.example/users/alice"
    )

    Instances.set_unreachable("offline.example", Instances.reachability_datetime_threshold())

    Tesla.Mock.mock(fn
      %{url: "https://offline.example/.well-known/nodeinfo"} ->
        {:error, :timeout}

      %{url: "https://offline.example/.well-known/webfinger?resource=" <> _} ->
        flunk("transport failures should enter backoff without a second probe")
    end)

    assert {:error, :unreachable} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => "offline.example"}})

    refute Instances.reachable?("offline.example")
  end

  test "does not mark parked-domain HTML as reachable" do
    insert(:user,
      local: false,
      nickname: "alice@parked.example",
      ap_id: "https://parked.example/users/alice"
    )

    Instances.set_unreachable("parked.example", Instances.reachability_datetime_threshold())

    Tesla.Mock.mock(fn
      %{url: "https://parked.example/.well-known/nodeinfo"} ->
        %Tesla.Env{
          status: 200,
          headers: [{"content-type", "text/html"}],
          body: "<!DOCTYPE html><script>window.location = '/lander'</script>"
        }

      %{url: "https://parked.example/.well-known/webfinger?resource=" <> _} ->
        %Tesla.Env{
          status: 200,
          headers: [{"content-type", "text/html"}],
          body: "<!DOCTYPE html><script>window.location = '/lander'</script>"
        }
    end)

    assert {:error, :unreachable} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => "parked.example"}})

    refute Instances.reachable?("parked.example")
  end

  test "a late successful probe cannot erase a newer delivery failure" do
    domain = "late-success.example"
    Instances.set_unreachable(domain, Instances.reachability_datetime_threshold())

    Tesla.Mock.mock(fn %{url: "https://late-success.example/.well-known/nodeinfo"} ->
      assert {:ok, _} =
               Instances.record_failure(domain, :new_delivery_failure, source: "publisher")

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{"links" => [%{"href" => "https://late-success.example/nodeinfo/2.0"}]})
      }
    end)

    assert {:cancel, :stale_probe} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => domain}})

    instance = Repo.get_by!(Pleroma.Instances.Instance, host: domain)
    assert instance.metadata.failure_count == 1
    assert instance.metadata.last_failure_reason == "publisher:new_delivery_failure"
    refute Instances.reachable?(domain)
  end

  test "a late failed probe cannot undo a newer recovery" do
    domain = "late-failure.example"
    Instances.set_unreachable(domain, Instances.reachability_datetime_threshold())

    Tesla.Mock.mock(fn %{url: "https://late-failure.example/.well-known/nodeinfo"} ->
      assert {:ok, _} = Instances.record_success(domain, source: "publisher")
      {:error, :timeout}
    end)

    assert {:cancel, :stale_probe} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => domain}})

    instance = Repo.get_by!(Pleroma.Instances.Instance, host: domain)
    assert instance.metadata.failure_count == 0
    assert instance.metadata.last_status == "reachable"
    assert Instances.reachable?(domain)
  end

  test "a probe of an absent host cannot replace newly recorded health" do
    domain = "new-health.example"
    refute Repo.get_by(Pleroma.Instances.Instance, host: domain)

    Tesla.Mock.mock(fn %{url: "https://new-health.example/.well-known/nodeinfo"} ->
      assert {:ok, _} =
               Instances.record_failure(domain, :new_delivery_failure, source: "publisher")

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{"links" => [%{"href" => "https://new-health.example/nodeinfo/2.0"}]})
      }
    end)

    assert {:cancel, :stale_probe} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => domain}})

    instance = Repo.get_by!(Pleroma.Instances.Instance, host: domain)
    assert instance.metadata.failure_count == 1
    assert %NaiveDateTime{} = instance.unreachable_since
  end

  test "probe comparison preserves SQL NULL and JSON null distinctions" do
    domain = "raw-null-health.example"
    Instances.set_unreachable(domain, Instances.reachability_datetime_threshold())
    Repo.query!("UPDATE instances SET metadata = NULL WHERE host = $1", [domain])

    Tesla.Mock.mock(fn %{url: "https://raw-null-health.example/.well-known/nodeinfo"} ->
      Repo.query!("UPDATE instances SET metadata = 'null'::jsonb WHERE host = $1", [domain])

      {:ok,
       %Tesla.Env{
         status: 200,
         body:
           Jason.encode!(%{"links" => [%{"href" => "https://raw-null-health.example/nodeinfo"}]})
       }}
    end)

    assert {:cancel, :stale_probe} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => domain}})

    assert [["null"]] =
             Repo.query!("SELECT metadata::text FROM instances WHERE host = $1", [domain]).rows
  end

  test "probe comparison does not fill in absent stored health fields" do
    domain = "raw-default-health.example"
    Instances.set_unreachable(domain, Instances.reachability_datetime_threshold())
    Repo.query!("UPDATE instances SET metadata = '{}'::jsonb WHERE host = $1", [domain])

    Tesla.Mock.mock(fn %{url: "https://raw-default-health.example/.well-known/nodeinfo"} ->
      Repo.query!(
        "UPDATE instances SET metadata = jsonb_build_object('failure_count', 0) WHERE host = $1",
        [domain]
      )

      {:ok,
       %Tesla.Env{
         status: 200,
         body:
           Jason.encode!(%{
             "links" => [%{"href" => "https://raw-default-health.example/nodeinfo"}]
           })
       }}
    end)

    assert {:cancel, :stale_probe} =
             ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => domain}})

    assert [[%{"failure_count" => 0}]] =
             Repo.query!("SELECT metadata FROM instances WHERE host = $1", [domain]).rows
  end

  test "discards malformed reachability jobs without probing" do
    Tesla.Mock.mock(fn _ ->
      flunk("malformed reachability jobs should not issue network probes")
    end)

    assert :discard = ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => ""}})

    assert :discard =
             ReachabilityWorker.perform(%Oban.Job{
               args: %{"domain" => "bad host.example"}
             })

    assert :discard = ReachabilityWorker.perform(%Oban.Job{args: %{"domain" => nil}})
  end
end
