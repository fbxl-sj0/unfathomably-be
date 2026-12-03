# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.Transmogrifier.AcceptHandlingTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  test "it works for incoming accepts which were pre-accepted" do
    follower = insert(:user)
    followed = insert(:user)

    {:ok, follower, followed} = User.follow(follower, followed)
    assert User.following?(follower, followed) == true

    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, followed)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", followed.ap_id)

    object =
      accept_data["object"]
      |> Map.put("actor", follower.ap_id)
      |> Map.put("id", follow_activity.data["id"])

    accept_data = Map.put(accept_data, "object", object)

    {:ok, activity} = Transmogrifier.handle_incoming(accept_data)
    refute activity.local

    assert activity.data["object"] == follow_activity.data["id"]

    assert activity.data["id"] == accept_data["id"]

    follower = User.get_cached_by_id(follower.id)

    assert User.following?(follower, followed) == true
  end

  test "it works for incoming accepts which are referenced by IRI only" do
    follower = insert(:user)
    followed = insert(:user, is_locked: true)

    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, followed)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", followed.ap_id)
      |> Map.put("object", follow_activity.data["id"])

    {:ok, activity} = Transmogrifier.handle_incoming(accept_data)
    assert activity.data["object"] == follow_activity.data["id"]

    follower = User.get_cached_by_id(follower.id)

    assert User.following?(follower, followed) == true

    follower = User.get_by_id(follower.id)
    assert follower.following_count == 1

    followed = User.get_by_id(followed.id)
    assert followed.follower_count == 1
  end

  @tag :xwiki_embedded_accept
  test "it accepts XWiki's embedded Follow for an outstanding remote follow" do
    follower = insert(:user)

    followed_ap_id =
      "http://xwiki-ref.test:80/xwiki/activitypub/Person/xwiki%253AXWiki.Alice"

    followed =
      insert(:user,
        local: false,
        is_locked: true,
        nickname: "Alice@xwiki-ref.test",
        ap_id: followed_ap_id
      )

    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, followed)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.merge(%{
        "id" => followed_ap_id <> "/Accept/test-accept",
        "actor" => followed_ap_id,
        "nickname" => "alice",
        "to" => [follower.ap_id],
        "object" => %{
          "@context" => ["https://www.w3.org/ns/activitystreams", "https://w3id.org/security/v1"],
          "actor" => follower.ap_id,
          "cc" => [],
          "id" => follow_activity.data["id"],
          "object" => followed_ap_id,
          "to" => [followed_ap_id],
          "type" => "Follow"
        }
      })

    assert {:ok, %Activity{data: %{"object" => accepted_follow_id}}} =
             Transmogrifier.handle_incoming(accept_data)

    assert accepted_follow_id == follow_activity.data["id"]

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, followed)
  end

  test "it correlates an Accept with an unknown reconstructed Follow IRI" do
    follower = insert(:user)
    followed = insert(:user, local: false, is_locked: true)

    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, followed)

    reconstructed_follow_id = followed.ap_id <> "/activities/reconstructed-follow"

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("id", followed.ap_id <> "/activities/reconstructed-accept")
      |> Map.put("actor", followed.ap_id)
      |> Map.put("object", %{
        "id" => reconstructed_follow_id,
        "type" => "Follow",
        "actor" => follower.ap_id,
        "object" => followed.ap_id
      })

    assert {:ok, %Activity{data: %{"object" => accepted_follow_id}}} =
             Transmogrifier.handle_incoming(accept_data)

    assert accepted_follow_id == follow_activity.data["id"]

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, followed)
  end

  test "it does not correlate a reconstructed Follow for a different signer" do
    follower = insert(:user)
    followed = insert(:user, local: false, is_locked: true)
    stranger = insert(:user, local: false)

    {:ok, _, _, _follow_activity} = CommonAPI.follow(follower, followed)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("id", followed.ap_id <> "/activities/forged-reconstructed-accept")
      |> Map.put("actor", stranger.ap_id)
      |> Map.put("object", %{
        "id" => followed.ap_id <> "/activities/reconstructed-follow",
        "type" => "Follow",
        "actor" => follower.ap_id,
        "object" => followed.ap_id
      })

    assert {:error, _} = Transmogrifier.handle_incoming(accept_data)

    assert %FollowingRelationship{state: :follow_pending} =
             FollowingRelationship.get(follower, followed)
  end

  test "it fails for incoming accepts which cannot be correlated" do
    follower = insert(:user)
    followed = insert(:user, is_locked: true)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", followed.ap_id)

    accept_data =
      Map.put(accept_data, "object", Map.put(accept_data["object"], "actor", follower.ap_id))

    {:error, _} = Transmogrifier.handle_incoming(accept_data)

    follower = User.get_cached_by_id(follower.id)

    refute User.following?(follower, followed) == true
  end

  test "it accepts an actor document only for an outstanding local Follow to its signer" do
    follower = insert(:user)
    followed = insert(:user, local: false, is_locked: true)
    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, followed)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", followed.ap_id)
      |> Map.put("object", %{"id" => follower.ap_id, "type" => "Person"})

    assert {:ok, %Activity{data: %{"object" => follow_id}}} =
             Transmogrifier.handle_incoming(accept_data)

    assert follow_id == follow_activity.data["id"]

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, followed)
  end

  test "it rejects an actor-document Accept from someone the local actor did not follow" do
    follower = insert(:user)
    followed = insert(:user, local: false, is_locked: true)
    stranger = insert(:user, local: false)
    {:ok, _, _, _follow_activity} = CommonAPI.follow(follower, followed)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", stranger.ap_id)
      |> Map.put("object", %{"id" => follower.ap_id, "type" => "Person"})

    assert {:error, _} = Transmogrifier.handle_incoming(accept_data)
    refute FollowingRelationship.get(follower, stranger)

    assert %FollowingRelationship{state: :follow_pending} =
             FollowingRelationship.get(follower, followed)
  end

  test "a library owner's Accept activates the Library follow, not an owner follow" do
    follower = insert(:user)
    owner = insert(:user, local: false)

    library =
      insert(:user,
        local: false,
        is_locked: true,
        actor_type: "Library",
        attributed_to_address: owner.ap_id
      )

    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, library)

    accept_data =
      File.read!("test/fixtures/mastodon-accept-activity.json")
      |> Jason.decode!()
      |> Map.put("id", owner.ap_id <> "/accepts/library-follow")
      |> Map.put("actor", owner.ap_id)
      |> Map.put("object", follow_activity.data["id"])

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(accept_data)

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, library)

    refute FollowingRelationship.get(follower, owner)
  end

  test "it works for incoming Mobilizon join accepts" do
    event_author = insert(:user)
    participant = insert(:user)

    event = insert(:event, %{user: event_author, data: %{"joinMode" => "restricted"}})
    event_activity = insert(:event_activity, event: event)

    {:ok, join_activity} = CommonAPI.join(participant, event_activity.id)

    accept_data =
      File.read!("test/fixtures/tesla_mock/mobilizon-event-join-accept.json")
      |> Jason.decode!()
      |> Map.put("actor", event_author.ap_id)
      |> Map.put("object", join_activity.data["id"])

    {:ok, %Activity{local: false}} = Transmogrifier.handle_incoming(accept_data)

    event = Object.get_by_id(event.id)

    assert event.data["participations"] == [participant.ap_id]

    join_activity = Repo.get(Activity, join_activity.id)
    assert join_activity.data["state"] == "accept"
  end
end

# end of test/pleroma/web/activity_pub/transmogrifier/accept_handling_test.exs
