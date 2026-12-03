# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.Transmogrifier.RejectHandlingTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  test "it fails for incoming rejects which cannot be correlated" do
    follower = insert(:user)
    followed = insert(:user, is_locked: true)

    accept_data =
      File.read!("test/fixtures/mastodon-reject-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", followed.ap_id)

    accept_data =
      Map.put(accept_data, "object", Map.put(accept_data["object"], "actor", follower.ap_id))

    {:error, _} = Transmogrifier.handle_incoming(accept_data)

    follower = User.get_cached_by_id(follower.id)

    refute User.following?(follower, followed) == true
  end

  test "it works for incoming rejects which are referenced by IRI only" do
    follower = insert(:user)
    followed = insert(:user, is_locked: true)

    {:ok, follower, followed} = User.follow(follower, followed)
    {:ok, _, _, follow_activity} = CommonAPI.follow(follower, followed)

    assert User.following?(follower, followed) == true

    reject_data =
      File.read!("test/fixtures/mastodon-reject-activity.json")
      |> Jason.decode!()
      |> Map.put("actor", followed.ap_id)
      |> Map.put("object", follow_activity.data["id"])

    {:ok, %Activity{data: _}} = Transmogrifier.handle_incoming(reject_data)

    follower = User.get_cached_by_id(follower.id)

    assert User.following?(follower, followed) == false
  end

  test "a library owner's Reject clears the Library request, not an owner follow" do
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

    reject_data =
      File.read!("test/fixtures/mastodon-reject-activity.json")
      |> Jason.decode!()
      |> Map.put("id", owner.ap_id <> "/rejects/library-follow")
      |> Map.put("actor", owner.ap_id)
      |> Map.put("object", follow_activity.data["id"])

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(reject_data)

    refute match?(
             %FollowingRelationship{state: :follow_pending},
             FollowingRelationship.get(follower, library)
           )

    refute FollowingRelationship.get(follower, owner)
  end

  test "a Reject for a correlated activity without local rejection state is acknowledged" do
    activity = insert(:note_activity)

    activity =
      activity
      |> Ecto.Changeset.change(data: Map.put(activity.data, "type", "Add"))
      |> Pleroma.Repo.update!()

    rejection = %Activity{
      data: %{
        "id" => "https://remote.example/activities/reject-add",
        "type" => "Reject",
        "actor" => "https://remote.example/groups/community",
        "object" => activity.data["id"]
      }
    }

    assert {:ok, ^rejection, []} = SideEffects.handle(rejection)
  end

  test "it rejects activities without a valid ID" do
    user = insert(:user)

    data =
      File.read!("test/fixtures/mastodon-follow-activity.json")
      |> Jason.decode!()
      |> Map.put("object", user.ap_id)
      |> Map.put("id", "")

    :error = Transmogrifier.handle_incoming(data)
  end
end
