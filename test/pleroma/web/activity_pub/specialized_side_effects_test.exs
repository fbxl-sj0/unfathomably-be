# Project: Unfathomably ActivityPub
# File: specialized_side_effects_test.exs
# Purpose: Verify guarded remote actor restoration after Undo(Delete).
# Responsibilities: Assert origin refresh enqueueing and reject ordinary post Deletes.
# Does not contain: ActivityPub validation or actor-fetch implementation.

defmodule Pleroma.Web.ActivityPub.SpecializedSideEffectsTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.SpecializedSideEffects
  alias Pleroma.Workers.UserRefreshWorker

  test "Undo of a remote actor's stored Delete queues an origin refresh" do
    actor = insert(:user, local: false, is_active: false)
    delete = stored_delete(actor, actor.ap_id)
    undo = undo_activity(actor, delete)

    assert SpecializedSideEffects.specialized?(undo)
    assert {:ok, ^undo, %{}} = SpecializedSideEffects.handle(undo, %{})

    assert_enqueued(
      worker: UserRefreshWorker,
      args: %{"op" => "refresh", "ap_id" => actor.ap_id}
    )

    assert %User{is_active: false} = User.get_by_id(actor.id)
  end

  test "Undo of a Delete for an ordinary remote post does not queue an actor refresh" do
    actor = insert(:user, local: false, is_active: false)
    delete = stored_delete(actor, "https://remote.example/objects/post-1")
    undo = undo_activity(actor, delete)

    refute SpecializedSideEffects.specialized?(undo)
    assert {:ok, ^undo, %{}} = SpecializedSideEffects.handle(undo, %{})
    refute_enqueued(worker: UserRefreshWorker)
  end

  test "Undo of a remote actor Delete does not queue a refresh for an active actor" do
    actor = insert(:user, local: false)
    delete = stored_delete(actor, actor.ap_id)
    undo = undo_activity(actor, delete)

    refute SpecializedSideEffects.specialized?(undo)
    refute_enqueued(worker: UserRefreshWorker)
  end

  defp stored_delete(actor, target) do
    insert(:note_activity,
      user: actor,
      data_attrs: %{
        "id" => "#{actor.ap_id}/activities/delete-#{System.unique_integer([:positive])}",
        "actor" => actor.ap_id,
        "type" => "Delete",
        "object" => %{"id" => target, "type" => "Tombstone"}
      }
    )
  end

  defp undo_activity(actor, delete) do
    %Activity{
      data: %{
        "id" => "#{actor.ap_id}/activities/undo-#{System.unique_integer([:positive])}",
        "actor" => actor.ap_id,
        "type" => "Undo",
        "object" => delete.data["id"]
      }
    }
  end
end

# end of specialized_side_effects_test.exs
