# Project: Unfathomably ActivityPub processing
# File: delete_cached_target_test.exs
# Purpose: Protect Delete effects against stale object caches on HA nodes.
# Responsibilities: Preserve the surviving post count after a duplicate Delete.
# This isolated database test does not publish production activities.

defmodule Pleroma.Web.ActivityPub.DeleteCachedTargetTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Utils

  test "a stale live-object cache cannot repeat a completed Delete decrement" do
    user = insert(:user, note_count: 2)
    deleted = insert(:note, user: user)
    surviving = insert(:note, user: user)
    assert {:ok, _tombstone} = Object.swap_object_with_tombstone(deleted)
    assert {:ok, %{note_count: 1}} = User.decrease_note_count(user)
    assert {:ok, _} = Object.set_cache(deleted)

    # Model an envelope already validated before the other HA node won the
    # mutation lock. Authorization remains the pipeline's responsibility.
    activity =
      %Activity{
        actor: user.ap_id,
        local: true,
        recipients: deleted.data["to"],
        data: %{
          "id" => Utils.generate_activity_id(),
          "type" => "Delete",
          "actor" => user.ap_id,
          "object" => deleted.data["id"]
        }
      }
      |> Repo.insert!()

    assert {:ok, ^activity, _meta} = SideEffects.handle(activity, local: true)
    assert Repo.get!(User, user.id).note_count == 1
    assert Object.get_by_ap_id(surviving.data["id"]).data["type"] == "Note"
    assert Object.get_cached_by_ap_id(deleted.data["id"]).data["type"] == "Tombstone"
  end
end

# end of delete_cached_target_test.exs
