# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: fetcher_test.exs, Unfathomably remote-object regression coverage.
# Exercises fetch identity, containment, signing and local object lifecycle.
# Does not contact production peers or substitute mocks for wire qualification.

defmodule Pleroma.Object.FetcherTest do
  use Pleroma.DataCase

  @moduletag capture_log: true

  alias Pleroma.Activity
  alias Pleroma.Constants
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.RemoteDocument, as: HTTP
  alias Pleroma.Instances
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.CommonAPI

  require Pleroma.Constants

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory
  import Tesla.Mock

  setup_all do: clear_config([:instance, :federating], true)

  setup do
    mock(fn
      %{method: :get, url: "https://mastodon.example.org/users/userisgone"} ->
        %Tesla.Env{status: 410}

      %{method: :get, url: "https://mastodon.example.org/users/userisgone404"} ->
        %Tesla.Env{status: 404}

      %{
        method: :get,
        url:
          "https://patch.cx/media/03ca3c8b4ac3ddd08bf0f84be7885f2f88de0f709112131a22d83650819e36c2.json"
      } ->
        %Tesla.Env{
          status: 200,
          headers: [{"content-type", "application/json"}],
          body: File.read!("test/fixtures/spoofed-object.json")
        }

      env ->
        HttpRequestMock.request(env)
    end)

    :ok
  end

  describe "error cases" do
    setup do
      mock(fn
        %{method: :get, url: "https://social.sakamoto.gq/notice/9wTkLEnuq47B25EehM"} ->
          %Tesla.Env{
            status: 200,
            body:
              "test/fixtures/fetch_mocks/9wTkLEnuq47B25EehM.json"
              |> File.read!()
              |> Jason.decode!()
              |> Map.put("url", "https://social.sakamoto.gq/notice/9wTkLEnuq47B25EehM")
              |> Jason.encode!(),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        %{method: :get, url: "https://social.sakamoto.gq/users/eal"} ->
          %Tesla.Env{
            status: 200,
            body: File.read!("test/fixtures/fetch_mocks/eal.json"),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        %{method: :get, url: "https://busshi.moe/users/tuxcrafting/statuses/104410921027210069"} ->
          %Tesla.Env{
            status: 200,
            body: File.read!("test/fixtures/fetch_mocks/104410921027210069.json"),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        %{method: :get, url: "https://busshi.moe/users/tuxcrafting"} ->
          %Tesla.Env{
            status: 200,
            body:
              "test/fixtures/fetch_mocks/tuxcrafting.json"
              |> File.read!()
              |> Jason.decode!()
              |> Map.delete("featured")
              |> Jason.encode!(),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        %{
          method: :get,
          url: "https://stereophonic.space/objects/02997b83-3ea7-4b63-94af-ef3aa2d4ed17"
        } ->
          %Tesla.Env{
            status: 404
          }
      end)

      :ok
    end

    @tag capture_log: true
    test "it works when fetching the OP actor errors out" do
      # Here we simulate a case where the author of the OP can't be read
      assert {:ok, _} =
               Fetcher.fetch_object_from_id(
                 "https://social.sakamoto.gq/notice/9wTkLEnuq47B25EehM"
               )
    end
  end

  describe "max thread distance restriction" do
    @ap_id "http://mastodon.example.org/@admin/99541947525187367"
    setup do: clear_config([:instance, :federation_incoming_replies_max_depth])

    test "it returns thread depth exceeded error if thread depth is exceeded" do
      clear_config([:instance, :federation_incoming_replies_max_depth], 0)

      assert {:error, :allowed_depth} =
               Fetcher.fetch_object_from_id(@ap_id, depth: 1)
    end

    test "it fetches object if max thread depth is restricted to 0 and depth is not specified" do
      clear_config([:instance, :federation_incoming_replies_max_depth], 0)

      assert {:ok, _} = Fetcher.fetch_object_from_id(@ap_id)
    end

    test "it fetches object if requested depth does not exceed max thread depth" do
      clear_config([:instance, :federation_incoming_replies_max_depth], 10)

      assert {:ok, _} = Fetcher.fetch_object_from_id(@ap_id, depth: 10)
    end
  end

  describe "actor origin containment" do
    test "it rejects objects with a bogus origin" do
      {:error, _} = Fetcher.fetch_object_from_id("https://info.pleroma.site/activity.json")
    end

    test "it rejects objects when attributedTo is wrong (variant 1)" do
      {:error, _} = Fetcher.fetch_object_from_id("https://info.pleroma.site/activity2.json")
    end

    test "it rejects objects when attributedTo is wrong (variant 2)" do
      {:error, _} = Fetcher.fetch_object_from_id("https://info.pleroma.site/activity3.json")
    end
  end

  describe "fetching an object" do
    test "does not follow HTML canonical links containing URL credentials" do
      clear_config([:instance, :federating], true)

      alias_url = "https://frontend.example/comment/1"

      mock(fn
        %{method: :get, url: ^alias_url} ->
          %Tesla.Env{
            status: 200,
            url: alias_url,
            headers: [{"content-type", "text/html; charset=utf-8"}],
            body:
              ~s(<html><head><link rel="canonical" href="https://user:secret@source.example/post/1"></head></html>)
          }

        %{method: :get, url: "https://user:secret@source.example/post/1"} ->
          flunk("credential-bearing canonical URL was fetched")
      end)

      assert {:error, {:content_type, "text/html; charset=utf-8"}} =
               Fetcher.resolve_object_reference(alias_url)
    end

    test "does not fetch objects or collections from dormant hosts" do
      clear_config([:instance, :dormant_instance_timeout_days], 1)

      Instances.set_unreachable("dormant-fetch.example", Instances.dormant_datetime_threshold())

      assert {:error, :unreachable_host} =
               Fetcher.fetch_and_contain_remote_object_from_id(
                 "https://dormant-fetch.example/objects/1"
               )

      assert {:error, :unreachable_host} =
               Fetcher.fetch_and_contain_remote_collection_from_id(
                 "https://dormant-fetch.example/users/alice/outbox"
               )
    end

    test "records transient object fetch failures for instance health" do
      id = "https://fetch-health.example/objects/1"

      mock(fn
        %{method: :get, url: ^id} -> {:error, :econnrefused}
        env -> HttpRequestMock.request(env)
      end)

      with_mock Instances, [:passthrough],
        record_failure: fn ^id, :econnrefused, [source: "object_fetch"] -> {:ok, :recorded} end do
        assert {:error, :econnrefused} = Fetcher.fetch_and_contain_remote_object_from_id(id)
        assert called(Instances.record_failure(id, :econnrefused, source: "object_fetch"))
      end
    end

    test "does not mark a host unreachable for remote object HTTP 5xx responses" do
      id = "https://fetch-health.example/objects/gateway-error"

      mock(fn
        %{method: :get, url: ^id} -> %Tesla.Env{status: 502}
        env -> HttpRequestMock.request(env)
      end)

      with_mock Instances, [:passthrough],
        record_failure: fn ^id, {:http, 502}, [source: "object_fetch"] ->
          {:ok, :recorded}
        end do
        assert {:error, {:http, 502}} = Fetcher.fetch_and_contain_remote_object_from_id(id)
        refute called(Instances.record_failure(id, {:http, 502}, source: "object_fetch"))
      end
    end

    test "logs transient object fetch failures below warning level" do
      id = "https://fetch-health.example/objects/2"

      mock(fn
        %{method: :get, url: ^id} -> {:error, :recv_response_timeout}
        env -> HttpRequestMock.request(env)
      end)

      log =
        capture_log([level: :debug], fn ->
          assert {:error, :recv_response_timeout} = Fetcher.fetch_object_from_id(id)
        end)

      assert log =~ "Transient error while fetching #{id}: :recv_response_timeout"
      refute log =~ "[warning]"
      refute log =~ "Error while fetching #{id}"
    end

    test "short-caches remote server failures instead of repeating the fetch" do
      id = "https://fetch-health.example/objects/server-error"
      cache_key = {:remote_object_fetch, id, []}
      {:ok, counter} = Agent.start_link(fn -> 0 end)

      on_exit(fn -> Cachex.del(:object_cache, cache_key) end)

      mock(fn
        %{method: :get, url: ^id} ->
          Agent.update(counter, &(&1 + 1))
          %Tesla.Env{status: 500}

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:error, {:http, 500}} = Fetcher.fetch_object_from_id(id)
      assert {:error, {:http, 500}} = Fetcher.fetch_object_from_id(id)
      assert Agent.get(counter, & &1) == 1
    end

    test "caches deterministic containment failures instead of probing repeatedly" do
      id = "https://fetch-health.example/objects/wrong-origin"
      cache_key = {:remote_object_fetch, id, []}
      {:ok, counter} = Agent.start_link(fn -> 0 end)

      on_exit(fn -> Cachex.del(:object_cache, cache_key) end)

      mock(fn
        %{method: :get, url: ^id} ->
          Agent.update(counter, &(&1 + 1))

          %Tesla.Env{
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body:
              Jason.encode!(%{
                "id" => id,
                "type" => "Note",
                "actor" => "https://wrong-origin.example/users/alice",
                "attributedTo" => "https://wrong-origin.example/users/alice",
                "content" => "wrong origin"
              })
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:error, "Object containment failed."} = Fetcher.fetch_object_from_id(id)
      assert {:error, "Object containment failed."} = Fetcher.fetch_object_from_id(id)
      assert Agent.get(counter, & &1) == 1
    end

    test "it fetches remote activity URLs without wrapping them in Create" do
      user = insert(:user)
      actor = insert(:user, ap_id: "https://lemmy.example/u/admin", local: false)
      {:ok, activity} = CommonAPI.post(user, %{status: "hello from a local group"})
      object = Object.normalize(activity, fetch: false)
      like_id = "https://lemmy.example/activities/like/1"

      mock(fn
        %{method: :get, url: ^like_id} ->
          %Tesla.Env{
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body:
              Jason.encode!(%{
                "@context" => [
                  "https://join-lemmy.org/context.json",
                  "https://www.w3.org/ns/activitystreams"
                ],
                "actor" => actor.ap_id,
                "object" => object.data["id"],
                "type" => "Like",
                "id" => like_id,
                "audience" => "https://lemmy.example/c/general"
              })
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:ok, fetched_object} = Fetcher.fetch_object_from_id(like_id)
      assert fetched_object.id == object.id
      assert %Activity{data: %{"type" => "Like"}} = Activity.get_by_ap_id(like_id)

      object = Object.get_by_ap_id(object.data["id"])

      assert object.data["likes"] == [actor.ap_id]
      assert object.data["like_count"] == 1
    end

    test "it creates a local activity identity for a directly fetched custom status" do
      actor = insert(:user, ap_id: "https://bonfire.example/pub/person/alice", local: false)
      id = "https://bonfire.example/pub/objects/economic-event"

      event = %{
        "@context" => [
          "https://www.w3.org/ns/activitystreams",
          %{"ValueFlows" => "https://w3id.org/valueflows#"}
        ],
        "id" => id,
        "type" => "ValueFlows:EconomicEvent",
        "actor" => actor.ap_id,
        "attributedTo" => actor.ap_id,
        "action" => "produce",
        "summary" => "A native economic event"
      }

      mock(fn
        %{method: :get, url: ^id} ->
          %Tesla.Env{
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body: Jason.encode!(event)
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:ok, %Object{} = stored} = Fetcher.fetch_object_from_id(id)
      assert stored.data["id"] == id
      assert stored.data["type"] == event["type"]

      assert %Activity{local: false, data: %{"id" => activity_id, "type" => "Create"}} =
               Activity.get_create_by_object_ap_id(id)

      assert String.starts_with?(activity_id, Pleroma.Web.Endpoint.url() <> "/activities/")
      refute Pleroma.Web.ActivityPub.Visibility.is_public?(stored)
      assert {:ok, ^stored} = Fetcher.fetch_object_from_id(id)
    end

    test "it fetches an object" do
      {:ok, object} =
        Fetcher.fetch_object_from_id("http://mastodon.example.org/@admin/99541947525187367")

      assert _activity = Activity.get_create_by_object_ap_id(object.data["id"])

      {:ok, object_again} =
        Fetcher.fetch_object_from_id("http://mastodon.example.org/@admin/99541947525187367")

      assert [attachment] = object.data["attachment"]
      assert is_list(attachment["url"])

      assert object == object_again
    end

    test "Return MRF reason when fetched status is rejected by one" do
      clear_config([:mrf_keyword, :reject], ["yeah"])
      clear_config([:mrf, :policies], [Pleroma.Web.ActivityPub.MRF.KeywordPolicy])

      assert {:reject, "[KeywordPolicy] Matches with rejected keyword"} ==
               Fetcher.fetch_object_from_id(
                 "http://mastodon.example.org/@admin/99541947525187367"
               )
    end

    test "it does not fetch a spoofed object uploaded on an instance as an attachment" do
      assert {:error, _} =
               Fetcher.fetch_object_from_id(
                 "https://patch.cx/media/03ca3c8b4ac3ddd08bf0f84be7885f2f88de0f709112131a22d83650819e36c2.json"
               )
    end

    test "it rejects a redirected response that impersonates the requested origin" do
      id = "https://trusted-fetch.example/objects/1"
      final_url = "https://redirect-attacker.example/objects/1"

      with_mock HTTP, [:passthrough],
        get: fn ^id, _headers, opts ->
          assert opts[:public_only]
          assert :ok = DocumentBudget.follow(opts[:document_budget], final_url)

          {:ok,
           %Tesla.Env{
             url: final_url,
             status: 200,
             headers: HttpRequestMock.activitypub_object_headers(),
             body:
               Jason.encode!(%{
                 "id" => id,
                 "type" => "Note",
                 "attributedTo" => "https://trusted-fetch.example/users/alice",
                 "content" => "not authoritative"
               })
           }}
        end do
        assert {:error, :final_response_origin_mismatch} =
                 Fetcher.fetch_and_contain_remote_object_from_id(id)
      end
    end

    test "it accepts a same-origin redirect to the canonical object URL" do
      requested_id = "https://canonical-fetch.example/@alice/posts/1"
      canonical_id = "https://canonical-fetch.example/objects/1"

      with_mock HTTP, [:passthrough],
        get: fn ^requested_id, _headers, opts ->
          assert opts[:public_only]
          assert :ok = DocumentBudget.follow(opts[:document_budget], canonical_id)

          {:ok,
           %Tesla.Env{
             url: canonical_id,
             status: 200,
             headers: HttpRequestMock.activitypub_object_headers(),
             body:
               Jason.encode!(%{
                 "id" => canonical_id,
                 "type" => "Note",
                 "attributedTo" => "https://canonical-fetch.example/users/alice",
                 "content" => "authoritative redirect"
               })
           }}
        end do
        assert {:ok, %{"id" => ^canonical_id}} =
                 Fetcher.fetch_and_contain_remote_object_from_id(requested_id)
      end
    end

    test "it accepts Unicode and punycode spellings of the same redirect host" do
      requested_id = "https://bücher.example/@alice/posts/1"
      canonical_id = "https://xn--bcher-kva.example/objects/1"

      with_mock HTTP, [:passthrough],
        get: fn ^requested_id, _headers, opts ->
          assert opts[:public_only]
          assert :ok = DocumentBudget.follow(opts[:document_budget], canonical_id)

          {:ok,
           %Tesla.Env{
             status: 200,
             headers: HttpRequestMock.activitypub_object_headers(),
             body:
               Jason.encode!(%{
                 "id" => canonical_id,
                 "type" => "Note",
                 "attributedTo" => "https://xn--bcher-kva.example/users/alice",
                 "content" => "IDNA-equivalent redirect"
               })
           }}
        end do
        assert {:ok, %{"id" => ^canonical_id}} =
                 Fetcher.fetch_and_contain_remote_object_from_id(requested_id)
      end
    end

    test "it rejects an unadvertised canonical identifier without a redirect" do
      requested_id = "https://canonical-fetch.example/@alice/posts/1"
      canonical_id = "https://canonical-fetch.example/objects/1"

      mock(fn
        %{method: :get, url: ^requested_id} ->
          %Tesla.Env{
            url: requested_id,
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body:
              Jason.encode!(%{
                "id" => canonical_id,
                "type" => "Note",
                "attributedTo" => "https://canonical-fetch.example/users/alice",
                "content" => "unadvertised alias"
              })
          }
      end)

      assert {:error, _reason} =
               Fetcher.fetch_and_contain_remote_object_from_id(requested_id)
    end

    test "it accepts an actor identifier that differs by one trailing slash" do
      requested_id = "https://bookwyrm-fetch.example/user/reader/"
      canonical_id = "https://bookwyrm-fetch.example/user/reader"

      mock(fn
        %{method: :get, url: ^requested_id} ->
          %Tesla.Env{
            url: requested_id,
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body:
              Jason.encode!(%{
                "id" => canonical_id,
                "type" => "Person",
                "inbox" => canonical_id <> "/inbox"
              })
          }
      end)

      assert {:ok, %{"id" => ^canonical_id}} =
               Fetcher.fetch_and_contain_remote_object_from_id(requested_id)
    end

    test "it rejects a trailing-slash alias when its query changes" do
      requested_id = "https://bookwyrm-fetch.example/user/reader/?view=public"
      canonical_id = "https://bookwyrm-fetch.example/user/reader?view=private"

      mock(fn
        %{method: :get, url: ^requested_id} ->
          %Tesla.Env{
            url: requested_id,
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body:
              Jason.encode!(%{
                "id" => canonical_id,
                "type" => "Person",
                "inbox" => "https://bookwyrm-fetch.example/user/reader/inbox"
              })
          }
      end)

      assert {:error, :object_identifier_mismatch} =
               Fetcher.fetch_and_contain_remote_object_from_id(requested_id)
    end

    test "it accepts a canonical object that advertises the requested permalink" do
      requested_id = "https://canonical-fetch.example/@alice/posts/1"
      canonical_id = "https://canonical-fetch.example/objects/1"

      mock(fn
        %{method: :get, url: ^requested_id} ->
          %Tesla.Env{
            url: requested_id,
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body:
              Jason.encode!(%{
                "id" => canonical_id,
                "url" => requested_id,
                "type" => "Note",
                "attributedTo" => "https://canonical-fetch.example/users/alice",
                "content" => "advertised alias"
              })
          }
      end)

      assert {:ok, %{"id" => ^canonical_id}} =
               Fetcher.fetch_and_contain_remote_object_from_id(requested_id)
    end

    test "it resets instance reachability on successful fetch" do
      id = "http://mastodon.example.org/@admin/99541947525187367"
      Instances.set_consistently_unreachable(id)
      refute Instances.reachable?(id)

      {:ok, _object} =
        Fetcher.fetch_object_from_id("http://mastodon.example.org/@admin/99541947525187367")

      assert Instances.reachable?(id)
    end
  end

  describe "remote object surfacing" do
    test "does not notify for an old status discovered by object fetch" do
      local_user = insert(:user)

      remote_user =
        insert(:user,
          local: false,
          nickname: "alice@remote.example",
          ap_id: "https://remote.example/users/alice",
          follower_address: "https://remote.example/users/alice/followers"
        )

      object_id = "https://remote.example/users/alice/statuses/old"

      object = %{
        "id" => object_id,
        "type" => "Note",
        "actor" => remote_user.ap_id,
        "attributedTo" => remote_user.ap_id,
        "context" => "https://remote.example/contexts/old",
        "published" => DateTime.utc_now() |> DateTime.add(-26, :hour) |> DateTime.to_iso8601(),
        "content" => "An old post discovered while loading a thread.",
        "summary" => "",
        "to" => [local_user.ap_id],
        "cc" => [Constants.as_public()],
        "tag" => [
          %{
            "type" => "Mention",
            "href" => local_user.ap_id,
            "name" => "@#{local_user.nickname}"
          }
        ]
      }

      mock(fn
        %{method: :get, url: ^object_id} ->
          %Tesla.Env{
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body: Jason.encode!(object)
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:ok, %Object{}} = Fetcher.fetch_object_from_id(object_id)
      refute Pleroma.Repo.get_by(Pleroma.Notification, user_id: local_user.id)
    end
  end

  describe "implementation quirks" do
    test "it can fetch plume articles" do
      {:ok, object} =
        Fetcher.fetch_object_from_id(
          "https://baptiste.gelez.xyz/~/PlumeDevelopment/this-month-in-plume-june-2018/"
        )

      assert object
    end

    test "it can fetch peertube videos" do
      {:ok, object} =
        Fetcher.fetch_object_from_id(
          "https://peertube.moe/videos/watch/df5f464b-be8d-46fb-ad81-2d4c2d1630e3"
        )

      assert object

      assert object.data["actor"] ==
               "https://peertube.moe/video-channels/5224869f-aa63-4c83-ab3a-87c3a5ac440e"

      assert object.data["attributedTo"] ==
               "https://peertube.moe/video-channels/5224869f-aa63-4c83-ab3a-87c3a5ac440e"
    end

    test "it can fetch Mobilizon events" do
      {:ok, object} =
        Fetcher.fetch_object_from_id(
          "https://mobilizon.org/events/252d5816-00a3-4a89-a66f-15bf65c33e39"
        )

      assert object
    end

    test "it can fetch wedistribute articles" do
      {:ok, object} =
        Fetcher.fetch_object_from_id("https://wedistribute.org/wp-json/pterotype/v1/object/85810")

      assert object
    end

    test "all objects with fake directions are rejected by the object fetcher" do
      assert {:error, _} =
               Fetcher.fetch_and_contain_remote_object_from_id(
                 "https://info.pleroma.site/activity4.json"
               )
    end

    test "handle HTTP 410 Gone response" do
      assert {:error, :not_found} ==
               Fetcher.fetch_and_contain_remote_object_from_id(
                 "https://mastodon.example.org/users/userisgone"
               )
    end

    test "handle HTTP 404 response" do
      assert {:error, :not_found} ==
               Fetcher.fetch_and_contain_remote_object_from_id(
                 "https://mastodon.example.org/users/userisgone404"
               )
    end

    test "it can fetch pleroma polls with attachments" do
      {:ok, object} =
        Fetcher.fetch_object_from_id("https://patch.cx/objects/tesla_mock/poll_attachment")

      assert object
    end
  end

  describe "pruning" do
    test "it can refetch pruned objects" do
      object_id = "http://mastodon.example.org/@admin/99541947525187367"

      {:ok, object} = Fetcher.fetch_object_from_id(object_id)

      assert object

      {:ok, _object} = Object.prune(object)

      refute Object.get_by_ap_id(object_id)

      {:ok, %Object{} = object_two} = Fetcher.fetch_object_from_id(object_id)

      assert object.data["id"] == object_two.data["id"]
      assert object.id != object_two.id
    end
  end

  describe "signed fetches" do
    setup do: clear_config([:activitypub, :sign_object_fetches])

    test_with_mock "it signs fetches when configured to do so",
                   Pleroma.Signature,
                   [:passthrough],
                   [] do
      clear_config([:activitypub, :sign_object_fetches], true)

      Fetcher.fetch_object_from_id("http://mastodon.example.org/@admin/99541947525187367")

      assert called(Pleroma.Signature.sign(:_, :_))
    end

    test "it includes query strings and non-default ports in signed fetches" do
      clear_config([:activitypub, :sign_object_fetches], true)
      test_pid = self()

      with_mock Pleroma.Signature, [:passthrough],
        sign: fn _user, headers ->
          send(test_pid, {:signed_fetch_headers, headers})
          "signature"
        end do
        mock(fn
          %{method: :get, url: "https://mastodon.example.org:8443/objects/123?x=1"} ->
            %Tesla.Env{status: 404}
        end)

        Fetcher.fetch_and_contain_remote_object_from_id(
          "https://mastodon.example.org:8443/objects/123?x=1"
        )

        assert_receive {:signed_fetch_headers,
                        %{
                          "(request-target)": "get /objects/123?x=1",
                          host: "mastodon.example.org:8443"
                        }}
      end
    end

    test "it preserves an explicitly empty query in signed fetches" do
      clear_config([:activitypub, :sign_object_fetches], true)
      test_pid = self()

      with_mock Pleroma.Signature, [:passthrough],
        sign: fn _user, headers ->
          send(test_pid, {:signed_fetch_headers, headers})
          "signature"
        end do
        mock(fn %{method: :get, url: "https://mastodon.example.org/objects/123?"} ->
          %Tesla.Env{status: 404}
        end)

        Fetcher.fetch_and_contain_remote_object_from_id(
          "https://mastodon.example.org/objects/123?"
        )

        assert_receive {:signed_fetch_headers, %{"(request-target)": "get /objects/123?"}}
      end
    end

    test_with_mock "it doesn't sign fetches when not configured to do so",
                   Pleroma.Signature,
                   [:passthrough],
                   [] do
      clear_config([:activitypub, :sign_object_fetches], false)

      Fetcher.fetch_object_from_id("http://mastodon.example.org/@admin/99541947525187367")

      refute called(Pleroma.Signature.sign(:_, :_))
    end
  end

  describe "refetching" do
    setup do
      insert(:user, ap_id: "https://mastodon.social/users/emelie")

      object1 = %{
        "id" => "https://mastodon.social/1",
        "actor" => "https://mastodon.social/users/emelie",
        "attributedTo" => "https://mastodon.social/users/emelie",
        "type" => "Note",
        "content" => "test 1",
        "bcc" => [],
        "bto" => [],
        "cc" => [],
        "to" => [Constants.as_public()],
        "summary" => "",
        "published" => "2023-05-08 23:43:20Z",
        "updated" => "2023-05-09 23:43:20Z"
      }

      {:ok, local_object1, _} = ObjectValidator.validate(object1, [])

      object2 = %{
        "id" => "https://mastodon.social/2",
        "actor" => "https://mastodon.social/users/emelie",
        "attributedTo" => "https://mastodon.social/users/emelie",
        "type" => "Note",
        "content" => "test 2",
        "bcc" => [],
        "bto" => [],
        "cc" => [],
        "to" => [Constants.as_public()],
        "summary" => "",
        "published" => "2023-05-08 23:43:20Z",
        "updated" => "2023-05-09 23:43:25Z",
        "formerRepresentations" => %{
          "type" => "OrderedCollection",
          "orderedItems" => [
            %{
              "type" => "Note",
              "content" => "orig 2",
              "actor" => "https://mastodon.social/users/emelie",
              "attributedTo" => "https://mastodon.social/users/emelie",
              "bcc" => [],
              "bto" => [],
              "cc" => [],
              "to" => [Constants.as_public()],
              "summary" => "",
              "published" => "2023-05-08 23:43:20Z",
              "updated" => "2023-05-09 23:43:21Z"
            }
          ],
          "totalItems" => 1
        }
      }

      {:ok, local_object2, _} = ObjectValidator.validate(object2, [])

      mock(fn
        %{
          method: :get,
          url: "https://mastodon.social/1"
        } ->
          %Tesla.Env{
            status: 200,
            headers: [{"content-type", "application/activity+json"}],
            body: Jason.encode!(object1 |> Map.put("updated", "2023-05-09 23:44:20Z"))
          }

        %{
          method: :get,
          url: "https://mastodon.social/2"
        } ->
          %Tesla.Env{
            status: 200,
            headers: [{"content-type", "application/activity+json"}],
            body: Jason.encode!(object2 |> Map.put("updated", "2023-05-09 23:44:20Z"))
          }

        %{
          method: :get,
          url: "https://mastodon.social/users/emelie/collections/featured"
        } ->
          %Tesla.Env{
            status: 200,
            headers: [{"content-type", "application/activity+json"}],
            body:
              Jason.encode!(%{
                "id" => "https://mastodon.social/users/emelie/collections/featured",
                "type" => "OrderedCollection",
                "actor" => "https://mastodon.social/users/emelie",
                "attributedTo" => "https://mastodon.social/users/emelie",
                "orderedItems" => [],
                "totalItems" => 0
              })
          }

        env ->
          HttpRequestMock.request(env)
      end)

      %{object1: local_object1, object2: local_object2}
    end

    test "refetch rejects an object response that changes its author", %{object1: object1} do
      object_id = object1["id"]
      replacement_actor = "https://mastodon.social/users/attacker"
      {:ok, stored_object} = Object.create(object1)

      remote_object =
        object1
        |> Map.put("actor", replacement_actor)
        |> Map.put("attributedTo", replacement_actor)

      mock(fn
        %{method: :get, url: ^object_id} ->
          %Tesla.Env{
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body: Jason.encode!(remote_object)
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:error, {:actor, false}} = Fetcher.refetch_object(stored_object)
      assert Object.get_by_ap_id(object_id).data == object1
    end

    test "refetch rejects an advertised alias that changes the stored object id",
         %{object1: object1} do
      object_id = object1["id"]
      {:ok, stored_object} = Object.create(object1)

      remote_object =
        object1
        |> Map.put("id", object_id <> "/canonical")
        |> Map.put("url", object_id)

      mock(fn
        %{method: :get, url: ^object_id} ->
          %Tesla.Env{
            status: 200,
            headers: HttpRequestMock.activitypub_object_headers(),
            body: Jason.encode!(remote_object)
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:error, {:id, false}} = Fetcher.refetch_object(stored_object)
      assert Object.get_by_ap_id(object_id).data == object1
    end

    test "it keeps formerRepresentations if remote does not have this attr", %{object1: object1} do
      full_object1 =
        object1
        |> Map.merge(%{
          "formerRepresentations" => %{
            "type" => "OrderedCollection",
            "orderedItems" => [
              %{
                "type" => "Note",
                "content" => "orig 2",
                "actor" => "https://mastodon.social/users/emelie",
                "attributedTo" => "https://mastodon.social/users/emelie",
                "bcc" => [],
                "bto" => [],
                "cc" => [],
                "to" => [Constants.as_public()],
                "summary" => "",
                "published" => "2023-05-08 23:43:20Z"
              }
            ],
            "totalItems" => 1
          }
        })

      {:ok, o} = Object.create(full_object1)

      assert {:ok, refetched} = Fetcher.refetch_object(o)

      assert %{"formerRepresentations" => %{"orderedItems" => [%{"content" => "orig 2"}]}} =
               refetched.data
    end

    test "it uses formerRepresentations from remote if possible", %{object2: object2} do
      {:ok, o} = Object.create(object2)

      assert {:ok, refetched} = Fetcher.refetch_object(o)

      assert %{"formerRepresentations" => %{"orderedItems" => [%{"content" => "orig 2"}]}} =
               refetched.data
    end

    test "it replaces formerRepresentations with the one from remote", %{object2: object2} do
      full_object2 =
        object2
        |> Map.merge(%{
          "content" => "mew mew #def",
          "formerRepresentations" => %{
            "type" => "OrderedCollection",
            "orderedItems" => [
              %{"type" => "Note", "content" => "mew mew 2"}
            ],
            "totalItems" => 1
          }
        })

      {:ok, o} = Object.create(full_object2)

      assert {:ok, refetched} = Fetcher.refetch_object(o)

      assert %{
               "content" => "test 2",
               "formerRepresentations" => %{"orderedItems" => [%{"content" => "orig 2"}]}
             } = refetched.data
    end

    test "it adds to formerRepresentations if the remote does not have one and the object has changed",
         %{object1: object1} do
      full_object1 =
        object1
        |> Map.merge(%{
          "content" => "mew mew #def",
          "formerRepresentations" => %{
            "type" => "OrderedCollection",
            "orderedItems" => [
              %{"type" => "Note", "content" => "mew mew 1"}
            ],
            "totalItems" => 1
          }
        })

      {:ok, o} = Object.create(full_object1)

      assert {:ok, refetched} = Fetcher.refetch_object(o)

      assert %{
               "content" => "test 1",
               "formerRepresentations" => %{
                 "orderedItems" => [
                   %{"content" => "mew mew #def"},
                   %{"content" => "mew mew 1"}
                 ],
                 "totalItems" => 2
               }
             } = refetched.data
    end

    test "it keeps the history intact if only updated time has changed",
         %{object1: object1} do
      full_object1 =
        object1
        |> Map.merge(%{
          "updated" => "2023-05-08 23:43:47Z",
          "formerRepresentations" => %{
            "type" => "OrderedCollection",
            "orderedItems" => [
              %{"type" => "Note", "content" => "mew mew 1"}
            ],
            "totalItems" => 1
          }
        })

      {:ok, o} = Object.create(full_object1)

      assert {:ok, refetched} = Fetcher.refetch_object(o)

      assert %{
               "content" => "test 1",
               "formerRepresentations" => %{
                 "orderedItems" => [
                   %{"content" => "mew mew 1"}
                 ],
                 "totalItems" => 1
               }
             } = refetched.data
    end

    test "it goes through ObjectValidator and MRF", %{object2: object2} do
      with_mock Pleroma.Web.ActivityPub.MRF, [:passthrough],
        filter: fn
          %{"type" => "Update", "object" => %{} = object} = update ->
            {:ok, Map.put(update, "object", Map.put(object, "content", "MRFd content"))}

          arg ->
            passthrough([arg])
        end do
        {:ok, o} = Object.create(object2)

        assert {:ok, refetched} = Fetcher.refetch_object(o)

        assert %{"content" => "MRFd content"} = refetched.data
      end
    end
  end

  describe "fetch with history" do
    setup do
      object2 = %{
        "id" => "https://mastodon.social/2",
        "actor" => "https://mastodon.social/users/emelie",
        "attributedTo" => "https://mastodon.social/users/emelie",
        "type" => "Note",
        "content" => "test 2",
        "bcc" => [],
        "bto" => [],
        "cc" => ["https://mastodon.social/users/emelie/followers"],
        "to" => [],
        "summary" => "",
        "formerRepresentations" => %{
          "type" => "OrderedCollection",
          "orderedItems" => [
            %{
              "type" => "Note",
              "content" => "orig 2",
              "actor" => "https://mastodon.social/users/emelie",
              "attributedTo" => "https://mastodon.social/users/emelie",
              "bcc" => [],
              "bto" => [],
              "cc" => ["https://mastodon.social/users/emelie/followers"],
              "to" => [],
              "summary" => ""
            }
          ],
          "totalItems" => 1
        }
      }

      mock(fn
        %{
          method: :get,
          url: "https://mastodon.social/2"
        } ->
          %Tesla.Env{
            status: 200,
            headers: [{"content-type", "application/activity+json"}],
            body: Jason.encode!(object2)
          }

        %{
          method: :get,
          url: "https://mastodon.social/users/emelie/collections/featured"
        } ->
          %Tesla.Env{
            status: 200,
            headers: [{"content-type", "application/activity+json"}],
            body:
              Jason.encode!(%{
                "id" => "https://mastodon.social/users/emelie/collections/featured",
                "type" => "OrderedCollection",
                "actor" => "https://mastodon.social/users/emelie",
                "attributedTo" => "https://mastodon.social/users/emelie",
                "orderedItems" => [],
                "totalItems" => 0
              })
          }

        env ->
          HttpRequestMock.request(env)
      end)

      %{object2: object2}
    end

    test "it gets history", %{object2: object2} do
      {:ok, object} = Fetcher.fetch_object_from_id(object2["id"])

      assert %{
               "formerRepresentations" => %{
                 "type" => "OrderedCollection",
                 "orderedItems" => [%{}]
               }
             } = object.data
    end
  end
end

# end of fetcher_test.exs
