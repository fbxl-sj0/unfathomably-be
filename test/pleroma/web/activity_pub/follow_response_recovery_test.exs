# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.FollowResponseRecoveryTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.Federator

  test "reprocessing an incoming Follow reuses one stable Accept activity" do
    follower = insert(:user, local: false)
    followed = insert(:user, local: true, is_locked: false)

    {:ok, follow_data, _meta} = Builder.follow(follower, followed)

    follow_data =
      Map.put(
        follow_data,
        "id",
        "https://remote.example/activities/follow-retry"
      )

    {:ok, follow, _meta} = ActivityPub.persist(follow_data, local: false)
    {:ok, accept_data, _meta} = Builder.accept(followed, follow)

    assert {:ok, %Activity{}, _meta} = SideEffects.handle(follow)
    assert {:ok, %Activity{}, _meta} = SideEffects.handle(follow)

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, followed)

    response_count =
      from(activity in Activity,
        where: fragment("?->>'id' = ?", activity.data, ^accept_data["id"])
      )
      |> Repo.aggregate(:count)

    assert response_count == 1

    assert %Activity{data: %{"object" => object_id, "type" => "Accept"}} =
             Activity.get_by_ap_id(accept_data["id"])

    assert object_id == follow.data["id"]
  end

  test "an exact Follow URI can be reused after its matching Undo" do
    follower = insert(:user, local: false)
    followed = insert(:user, local: true, is_locked: false)

    {:ok, follow_data, _meta} = Builder.follow(follower, followed)

    follow_data =
      Map.put(
        follow_data,
        "id",
        follower.ap_id <> "/activities/reused-follow"
      )

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(follow_data)

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, followed)

    undo_data = %{
      "actor" => follower.ap_id,
      "id" => "https://remote.example/activities/reused-follow/undo",
      "object" => follow_data,
      "type" => "Undo"
    }

    assert {:ok, %Activity{data: %{"type" => "Undo"}}} =
             Transmogrifier.handle_incoming(undo_data)

    refute FollowingRelationship.get(follower, followed)

    assert {:ok, %Activity{data: %{"id" => follow_id}}} =
             Federator.perform(:incoming_ap_doc, follow_data)

    assert follow_id == follow_data["id"]

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(follower, followed)
  end

  test "rejects new incoming follows to a local account after it has moved" do
    follower = insert(:user, local: false)
    old_account = insert(:user, local: true)
    new_account = insert(:user, local: true, also_known_as: [old_account.ap_id])

    assert {:ok, %Activity{data: %{"type" => "Move"}}} =
             ActivityPub.move(old_account, new_account)

    {:ok, follow_data, _meta} = Builder.follow(follower, old_account)
    follow_data = Map.put(follow_data, "id", follower.ap_id <> "/activities/follow-after-move")
    {:ok, follow, _meta} = ActivityPub.persist(follow_data, local: false)

    assert {:ok, %Activity{}, _meta} = SideEffects.handle(follow)
    refute FollowingRelationship.get(follower, old_account)

    rejected_count =
      from(activity in Activity,
        where: activity.actor == ^old_account.ap_id,
        where: fragment("?->>'type' = ?", activity.data, "Reject"),
        where: fragment("?->>'object' = ?", activity.data, ^follow.data["id"])
      )
      |> Repo.aggregate(:count)

    assert rejected_count == 1
  end
end

# end of test/pleroma/web/activity_pub/follow_response_recovery_test.exs
