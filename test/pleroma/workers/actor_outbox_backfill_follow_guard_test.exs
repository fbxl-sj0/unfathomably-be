# Unfathomably BE
# ----------------
#
# File: actor_outbox_backfill_follow_guard_test.exs
#
# Purpose:
#   Protect private outbox backfills from running without an accepted follow.
#
# Responsibilities:
#   - prove an absent follow relationship cancels backfill before network IO
#
# This file intentionally does NOT exercise a remote HTTP endpoint.

defmodule Pleroma.Workers.ActorOutboxBackfillFollowGuardTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Workers.ActorOutboxBackfillWorker

  test "does not fetch a remote outbox when the local follower is not following" do
    follower = insert(:user)

    remote_actor =
      insert(:user,
        local: false,
        ap_id: "https://social.example/users/remote",
        outbox_address: "https://social.example/users/remote/outbox"
      )

    assert {:cancel, :disabled_or_not_following} =
             ActorOutboxBackfillWorker.perform(%Oban.Job{
               args: %{
                 "follower" => follower.ap_id,
                 "actor" => remote_actor.ap_id,
                 "outbox" => remote_actor.outbox_address
               }
             })
  end

  test "does not fetch a remote outbox for a pending subscription" do
    follower = insert(:user)

    remote_actor =
      insert(:user,
        local: false,
        ap_id: "https://social.example/users/pending",
        outbox_address: "https://social.example/users/pending/outbox"
      )

    assert {:ok, _, _} = FollowingRelationship.follow(follower, remote_actor, :follow_pending)

    assert {:cancel, :disabled_or_not_following} =
             ActorOutboxBackfillWorker.perform(%Oban.Job{
               args: %{
                 "follower" => follower.ap_id,
                 "actor" => remote_actor.ap_id,
                 "outbox" => remote_actor.outbox_address
               }
             })
  end
end

# end of actor_outbox_backfill_follow_guard_test.exs
