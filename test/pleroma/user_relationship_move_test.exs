# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably BE: account-move reblog-mute regression coverage.
# Exercises local preference copying, not federation delivery or follow moves.

defmodule Pleroma.UserRelationshipMoveTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.UserRelationship
  alias Pleroma.UserRelationshipMove

  test "copies a nonfollower's active reblog mute and can be retried" do
    origin = insert(:user)
    target = insert(:user)
    viewer = insert(:user)
    expires_at = DateTime.utc_now() |> DateTime.add(3600, :second) |> DateTime.truncate(:second)

    assert {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, expires_at)
    refute UserRelationship.reblog_mute_exists?(viewer, target)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert UserRelationship.reblog_mute_exists?(viewer, target)
    assert UserRelationship.get_reblog_mute_expire_date(viewer, target) == expires_at

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert UserRelationship.get_reblog_mute_expire_date(viewer, target) == expires_at
  end

  test "does not copy an expired reblog mute" do
    origin = insert(:user)
    target = insert(:user)
    viewer = insert(:user)
    expires_at = DateTime.utc_now() |> DateTime.add(-3600, :second)

    assert {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, expires_at)
    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    refute UserRelationship.reblog_mute_exists?(viewer, target)
  end
end

# end of user_relationship_move_test.exs
