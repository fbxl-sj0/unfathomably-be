# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably ActivityPub federation
# File: federator_test.exs
# Purpose: Exercise the job boundary for incoming and outgoing activities.
# HTTP stubs replace peer delivery, and jobs run against the test database.

defmodule Pleroma.Web.FederatorTest do
  alias Pleroma.Instances
  alias Pleroma.Object
  alias Pleroma.Tests.ObanHelpers
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory
  import Mock

  setup_all do
    Tesla.Mock.mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)

    :ok
  end

  setup_all do: clear_config([:instance, :federating], true)
  setup do: clear_config([:instance, :allow_relay])
  setup do: clear_config([:mrf, :policies])
  setup do: clear_config([:mrf_keyword])

  test "rejects nested NUL before queuing incoming and signature retry jobs" do
    params = %{
      "type" => "Create",
      "actor" => "https://remote.example/users/alice",
      "object" => %{"content" => ["before", "after" <> <<0>>]}
    }

    assert {:error, :invalid_json_value} = Federator.incoming_ap_doc(params)

    assert {:error, :invalid_json_value} =
             Federator.incoming_ap_doc(%{params: params, req_headers: []})

    assert {:error, :invalid_json_value} =
             Federator.incoming_failed_signature_ap_doc(%{
               method: "POST",
               params: params,
               req_headers: [],
               request_path: "/inbox",
               query_string: ""
             })
  end

  describe "Publish an activity" do
    setup do
      user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "HI"})

      relay_mock = {
        Pleroma.Web.ActivityPub.Relay,
        [],
        [publish: fn _activity -> send(self(), :relay_publish) end]
      }

      %{activity: activity, relay_mock: relay_mock}
    end

    test "with relays active, it publishes to the relay", %{
      activity: activity,
      relay_mock: relay_mock
    } do
      with_mocks([relay_mock]) do
        Federator.publish(activity)
        ObanHelpers.perform(all_enqueued(worker: PublisherWorker))
      end

      assert_received :relay_publish
    end

    test "with relays deactivated, it does not publish to the relay", %{
      activity: activity,
      relay_mock: relay_mock
    } do
      clear_config([:instance, :allow_relay], false)

      with_mocks([relay_mock]) do
        Federator.publish(activity)
        ObanHelpers.perform(all_enqueued(worker: PublisherWorker))
      end

      refute_received :relay_publish
    end

    test "does not select local actors for remote inbox delivery" do
      owner = insert(:user)
      local_recipient = insert(:user)

      remote_recipient =
        insert(:user, %{
          local: false,
          nickname: "remote@remote.example",
          ap_id: "https://remote.example/users/remote",
          inbox: "https://remote.example/inbox"
        })

      activity = %{
        data: %{
          "to" => [local_recipient.ap_id, remote_recipient.ap_id],
          "cc" => [local_recipient.ap_id],
          "bcc" => [local_recipient.ap_id]
        }
      }

      remote_users = Pleroma.Web.Federator.Publisher.remote_users(owner, activity)

      assert Enum.map(remote_users, & &1.ap_id) == [remote_recipient.ap_id]
    end
  end

  describe "Targets reachability filtering in `publish`" do
    test "it federates only to reachable instances via AP" do
      user = insert(:user)

      {inbox1, inbox2} =
        {"https://domain.com/users/nick1/inbox", "https://domain2.com/users/nick2/inbox"}

      insert(:user, %{
        local: false,
        nickname: "nick1@domain.com",
        ap_id: "https://domain.com/users/nick1",
        inbox: inbox1
      })

      insert(:user, %{
        local: false,
        nickname: "nick2@domain2.com",
        ap_id: "https://domain2.com/users/nick2",
        inbox: inbox2
      })

      dt = NaiveDateTime.utc_now()
      Instances.set_unreachable(inbox1, dt)

      Instances.set_consistently_unreachable(URI.parse(inbox2).host)

      {:ok, _activity} =
        CommonAPI.post(user, %{status: "HI @nick1@domain.com, @nick2@domain2.com!"})

      expected_dt = NaiveDateTime.to_iso8601(dt)

      ObanHelpers.perform(all_enqueued(worker: PublisherWorker))

      assert ObanHelpers.member?(
               %{
                 "op" => "publish_one",
                 "params" => %{"inbox" => inbox1, "unreachable_since" => expected_dt}
               },
               all_enqueued(worker: PublisherWorker)
             )
    end
  end

  describe "Receive an activity" do
    test "does not persist request credentials after inbox authentication" do
      params = %{
        "actor" => "https://remote.example/users/alice",
        "id" => "https://remote.example/activities/verified-1",
        "type" => "Create"
      }

      assert {:ok, job} =
               Federator.incoming_ap_doc(%{
                 params: params,
                 req_headers: [
                   {"authorization", "Bearer private-token"},
                   {"cookie", "session=private"}
                 ]
               })

      refute Map.has_key?(job.args, "req_headers")
    end

    test "retains signature material but not credentials in retry jobs" do
      headers = [
        {"host", "remote.example"},
        {"digest", "SHA-256=example"},
        {"Authorization", "Signature keyId=remote-key"},
        {"authorization", "Bearer private-token"},
        {"cookie", "session=private"},
        {"proxy-authorization", "Basic private-proxy"},
        {"x-api-key", "private-api-key"}
      ]

      assert {:ok, job} =
               Federator.incoming_failed_signature_ap_doc(%{
                 method: "POST",
                 params: %{"actor" => "https://remote.example/users/alice", "type" => "Create"},
                 req_headers: headers,
                 request_path: "/inbox",
                 query_string: ""
               })

      stored_headers =
        Map.new(job.args["req_headers"], fn
          [name, value] -> {name, value}
          {name, value} -> {name, value}
        end)

      assert stored_headers["host"] == "remote.example"
      assert stored_headers["digest"] == "SHA-256=example"
      assert stored_headers["Authorization"] == "Signature keyId=remote-key"
      refute Map.has_key?(stored_headers, "authorization")
      refute Map.has_key?(stored_headers, "cookie")
      refute Map.has_key?(stored_headers, "proxy-authorization")
      refute Map.has_key?(stored_headers, "x-api-key")
    end

    test "successfully processes incoming AP docs with correct origin" do
      params = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => "http://mastodon.example.org/users/admin",
        "type" => "Create",
        "id" => "http://mastodon.example.org/users/admin/activities/1",
        "object" => %{
          "type" => "Note",
          "content" => "hi world!",
          "id" => "http://mastodon.example.org/users/admin/objects/1",
          "attributedTo" => "http://mastodon.example.org/users/admin",
          "to" => ["https://www.w3.org/ns/activitystreams#Public"]
        },
        "to" => ["https://www.w3.org/ns/activitystreams#Public"]
      }

      assert {:ok, job} =
               Federator.incoming_ap_doc(%{params: params, req_headers: []})

      refute Map.has_key?(job.args, "timeout")
      assert {:ok, _activity} = ObanHelpers.perform(job)

      assert {:ok, job} = Federator.incoming_ap_doc(params)
      assert {:ok, :already_present} = ObanHelpers.perform(job)
    end

    test "reprocesses a native Create that shares its fallback activity ID" do
      actor = "http://mastodon.example.org/users/admin"
      object_id = "http://mastodon.example.org/users/admin/reviews/1"

      fallback = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => actor,
        "type" => "Create",
        "id" => "http://mastodon.example.org/users/admin/activities/review-1",
        "object" => %{
          "type" => "Article",
          "content" => "A compatibility review",
          "id" => object_id,
          "attributedTo" => actor,
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "cc" => ["#{actor}/followers"]
        },
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "cc" => ["#{actor}/followers"]
      }

      assert {:ok, job} = Federator.incoming_ap_doc(fallback)
      assert {:ok, _activity} = ObanHelpers.perform(job)
      assert Object.get_by_ap_id(object_id).data["type"] == "Article"

      native =
        put_in(fallback, ["object"], %{
          "type" => "Review",
          "content" => "The native review",
          "id" => object_id,
          "attributedTo" => actor,
          "rating" => 4.5,
          "inReplyToBook" => "http://mastodon.example.org/books/1",
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "cc" => ["#{actor}/followers"]
        })

      stored = Object.get_by_ap_id(object_id)

      assert CustomObject.compatibility_upgrade?(stored.data, native["object"], actor),
             inspect(stored: stored.data, incoming: native["object"])

      assert {:ok, job} = Federator.incoming_ap_doc(native)
      assert {:ok, _activity} = ObanHelpers.perform(job)

      upgraded = Object.get_by_ap_id(object_id)
      assert upgraded.data["type"] == "Review"
      assert upgraded.data["rating"] == 4.5
    end

    test "queues BookWyrm native and compatibility Creates separately" do
      activity_id = "http://mastodon.example.org/users/admin/reviews/queued/activity"
      object_id = "http://mastodon.example.org/users/admin/reviews/queued"

      fallback = %{
        "actor" => "http://mastodon.example.org/users/admin",
        "id" => activity_id,
        "type" => "Create",
        "object" => %{"id" => object_id, "type" => "Article"}
      }

      native = put_in(fallback, ["object", "type"], "Review")

      assert {:ok, fallback_job} = Federator.incoming_ap_doc(fallback)
      assert {:ok, native_job} = Federator.incoming_ap_doc(native)
      assert {:ok, duplicate_job} = Federator.incoming_ap_doc(fallback)

      refute native_job.id == fallback_job.id
      assert duplicate_job.id == fallback_job.id
      assert fallback_job.args["activity_key"] == "Create:#{activity_id}:Article"
      assert native_job.args["activity_key"] == "Create:#{activity_id}:Review"
    end

    test "processes a BookWyrm Delete that reuses its Create activity ID" do
      actor = "http://mastodon.example.org/users/admin"
      activity_id = "http://mastodon.example.org/users/admin/comments/1/activity"
      object_id = "http://mastodon.example.org/users/admin/comments/1"

      create = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => actor,
        "type" => "Create",
        "id" => activity_id,
        "object" => %{
          "type" => "Comment",
          "content" => "A native BookWyrm comment",
          "id" => object_id,
          "attributedTo" => actor,
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "cc" => ["#{actor}/followers"]
        },
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "cc" => ["#{actor}/followers"]
      }

      assert {:ok, job} = Federator.incoming_ap_doc(create)
      assert {:ok, _activity} = ObanHelpers.perform(job)
      assert Object.get_by_ap_id(object_id).data["type"] == "Comment"

      delete = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => actor,
        "type" => "Delete",
        "id" => activity_id,
        "object" => %{"type" => "Tombstone", "id" => object_id},
        "to" => ["#{actor}/followers"],
        "cc" => ["https://www.w3.org/ns/activitystreams#Public"]
      }

      assert {:ok, job} = Federator.incoming_ap_doc(delete)
      assert {:ok, delete_activity} = ObanHelpers.perform(job)

      assert delete_activity.data["id"] == activity_id <> "#unfathomably-delete"
      assert delete_activity.data["type"] == "Delete"

      tombstone = Object.get_by_ap_id(object_id)
      assert tombstone.data["type"] == "Tombstone"
      assert tombstone.data["formerType"] == "Comment"
    end

    test "rejects incoming AP docs with incorrect origin" do
      params = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => "https://niu.moe/users/rye",
        "type" => "Create",
        "id" => "http://mastodon.example.org/users/admin/activities/1",
        "object" => %{
          "type" => "Note",
          "content" => "hi world!",
          "id" => "http://mastodon.example.org/users/admin/objects/1",
          "attributedTo" => "http://mastodon.example.org/users/admin",
          "to" => ["https://www.w3.org/ns/activitystreams#Public"]
        },
        "to" => ["https://www.w3.org/ns/activitystreams#Public"]
      }

      assert {:ok, job} = Federator.incoming_ap_doc(params)
      assert {:cancel, :origin_containment_failed} = ObanHelpers.perform(job)
    end

    test "receiving an existing local activity ends at the author boundary" do
      actor = insert(:user)
      assert {:ok, activity} = CommonAPI.post(actor, %{status: "Locally published"})

      assert {:ok, job} = Federator.incoming_ap_doc(activity.data)
      assert {:cancel, :origin_containment_failed} = ObanHelpers.perform(job)
    end

    test "it does not crash if MRF rejects the post" do
      clear_config([:mrf_keyword, :reject], ["lain"])

      clear_config(
        [:mrf, :policies],
        Pleroma.Web.ActivityPub.MRF.KeywordPolicy
      )

      params =
        File.read!("test/fixtures/mastodon-post-activity.json")
        |> Jason.decode!()

      assert {:ok, job} = Federator.incoming_ap_doc(params)
      assert {:cancel, _} = ObanHelpers.perform(job)
    end
  end
end

# end of federator_test.exs
