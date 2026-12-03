# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: delete_cleanup_integrity_test.exs
# Purpose: Keep account deletion failures visible to the retrying worker.
# Responsibilities: Exercise authoritative user lookup and bounded cleanup failures.
# This file does not test remote ownership grants or production social actions.

defmodule Pleroma.Workers.DeleteCleanupIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Workers.DeleteWorker

  setup do
    clear_config([:external_user_sync], false)
    :ok
  end

  test "resolves an existing inactive user even when the actor cache misses" do
    user = insert(:user, local: false, is_active: false)

    with_mock User, [:passthrough], get_cached_by_id: fn _id -> nil end do
      assert {:ok, %User{id: id, is_active: false}} = DeleteWorker.perform(delete_job(user))
      assert id == user.id
    end
  end

  test "does not cancel deletion when the database lookup fails" do
    user = insert(:user, local: false)
    failure = fn -> raise DBConnection.ConnectionError, message: "private lookup failure" end

    with_mocks [
      {User, [:passthrough], [get_cached_by_id: fn _id -> failure.() end]},
      {Repo, [:passthrough], [get: fn User, _id -> failure.() end]}
    ] do
      assert_raise DBConnection.ConnectionError, "private lookup failure", fn ->
        DeleteWorker.perform(delete_job(user))
      end
    end
  end

  test "returns an activity cleanup failure rather than reporting account deletion success" do
    user = insert(:user)
    note = insert(:note, user: user)
    activity = insert(:note_activity, user: user, note: note) |> Activity.normalize()

    with_mock Pipeline, [:passthrough],
      common_pipeline: fn _payload, _meta -> {:error, :private_cleanup_refusal} end do
      assert {:error, {:user_activity_delete, id, :private_cleanup_refusal}} =
               User.perform(:delete, user)

      assert id == activity.id
      assert %Object{data: %{"type" => "Note"}} = Object.get_by_ap_id(note.data["id"])
    end
  end

  test "does not enqueue deletion when the immediate purge fails" do
    user = insert(:user)

    changeset =
      user
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.add_error(:is_active, "private purge refusal")

    with_mock Repo, [:passthrough], update: fn _changeset, _opts -> {:error, changeset} end do
      assert {:error, ^changeset} = User.delete(user)
    end

    refute Repo.exists?(
             from(job in Oban.Job,
               where:
                 job.worker == "Pleroma.Workers.DeleteWorker" and
                   fragment("?->>'user_id' = ?", job.args, ^user.id)
             )
           )

    assert Repo.get!(User, user.id).is_active
  end

  defp delete_job(user) do
    %Oban.Job{args: %{"op" => "delete_user", "user_id" => user.id}}
  end
end

# end of delete_cleanup_integrity_test.exs
