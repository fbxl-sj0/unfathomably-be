# Unfathomably BE
# ----------------
#
# File: bridge_follow_notification_test.exs
#
# Purpose:
#   Protect internal notification records for follows learned through bridges.
#
# Responsibilities:
#   - prove bridged notifications remain non-federated
#   - prove retries do not duplicate activities or notifications
#
# This file intentionally does NOT exercise remote APIs or relay connections.

defmodule Pleroma.BridgeFollowNotificationTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.BridgeFollowNotification
  alias Pleroma.FollowingRelationship
  alias Pleroma.Nostr.Entity
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Workers.BridgeFollowNotificationWorker

  test "creates one internal notification for repeated bridge observations" do
    follower = insert(:user, local: false)
    target = insert(:user)

    assert {:ok, _follower, _target} =
             FollowingRelationship.follow(follower, target, :follow_accept)

    assert {:ok, %Notification{} = first} =
             BridgeFollowNotification.ensure(:nostr, follower, target, "remote-pubkey")

    assert first.seen == false

    assert {:ok, nil} =
             BridgeFollowNotification.ensure(:nostr, follower, target, "remote-pubkey")

    assert Repo.aggregate(Notification, :count, :id) == 1

    assert %Activity{local: false, federated: false} =
             activity =
             Activity.get_by_id(first.activity_id)

    assert activity.data["actor"] == follower.ap_id
    assert activity.data["object"] == target.ap_id
    assert activity.data["unfathomably:bridgeOnly"] == true
    assert activity.data["unfathomably:bridgeProtocol"] == "nostr"
  end

  test "repair worker fills a missing Nostr follower notification" do
    follower = insert(:user, local: false)
    target = insert(:user)

    %Entity{}
    |> Entity.changeset(%{
      user_id: follower.id,
      kind: "mirror_profile",
      pubkey: String.duplicate("a", 64)
    })
    |> Repo.insert!()

    %Entity{}
    |> Entity.changeset(%{
      user_id: target.id,
      kind: "local_actor",
      pubkey: String.duplicate("b", 64)
    })
    |> Repo.insert!()

    assert {:ok, _follower, _target} =
             FollowingRelationship.follow(follower, target, :follow_accept)

    assert :ok = BridgeFollowNotificationWorker.perform(%Oban.Job{args: %{}})

    assert [%Notification{type: "follow", user_id: target_id}] = Notification.for_user(target)
    assert target_id == target.id
  end
end

# end of test/pleroma/bridge_follow_notification_test.exs
