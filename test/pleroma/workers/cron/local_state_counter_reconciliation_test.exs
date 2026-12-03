# Unfathomably local-state counter reconciliation tests
#
# File: local_state_counter_reconciliation_test.exs
#
# Purpose:
#
#   Prove that the daily local-state janitor repairs derived counters from
#   authoritative database rows.
#
# This file intentionally does NOT exercise remote HTTP reconciliation or
# destructive remote-interaction cleanup.

defmodule Pleroma.Workers.Cron.LocalStateCounterReconciliationTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.Cron.LocalStateCleanupWorker

  test "repairs local account counters from authoritative records" do
    user =
      insert(:user,
        local: true,
        note_count: 99,
        follower_count: 99,
        following_count: 99
      )

    # An object without its public Create is not an account status. Exercise
    # the same authoritative records that the real composer creates.
    assert {:ok, _post} = CommonAPI.post(user, %{status: "janitor counter fixture"})

    assert LocalStateCleanupWorker.reconcile_local_account_counters() >= 1

    repaired = User.get_by_id(user.id)
    assert repaired.note_count == 1
    assert repaired.follower_count == 0
    assert repaired.following_count == 0
  end

  test "repairs local reply counts while excluding Tombstones" do
    parent_id = "#{Pleroma.Web.Endpoint.url()}/objects/janitor-reply-parent"

    parent =
      Repo.insert!(%Object{
        data: %{
          "id" => parent_id,
          "actor" => "#{Pleroma.Web.Endpoint.url()}/users/janitor",
          "type" => "Note",
          "repliesCount" => 99
        }
      })

    Repo.insert!(%Object{
      data: %{
        "id" => "https://remote.example/objects/live-reply",
        "actor" => "https://remote.example/users/replier",
        "inReplyTo" => parent_id,
        "type" => "Note"
      }
    })

    Repo.insert!(%Object{
      data: %{
        "id" => "https://remote.example/objects/deleted-reply",
        "inReplyTo" => parent_id,
        "type" => "Tombstone"
      }
    })

    assert LocalStateCleanupWorker.reconcile_local_reply_counters() == 1
    assert Repo.get!(Object, parent.id).data["repliesCount"] == 1
  end
end

# end of local_state_counter_reconciliation_test.exs
