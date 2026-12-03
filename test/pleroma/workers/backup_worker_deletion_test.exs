# Unfathomably account backup deletion scheduling
#
# File: backup_worker_deletion_test.exs
# Purpose: Prove urgent cleanup reuses delayed deletion without reviving work.
# Responsibilities: Cover pending lifetime, repeated requests and worker ownership.
# This file intentionally does NOT export user data or delete production media.

defmodule Pleroma.Workers.BackupWorkerDeletionTest do
  use Pleroma.DataCase

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.User.Backup
  alias Pleroma.Workers.BackupWorker

  import Pleroma.Factory

  setup do
    clear_config([Backup, :purge_after_days], 30)
    %{backup: insert(:user) |> Backup.new() |> Repo.insert!()}
  end

  test "urgent deletion activates the existing retention job", %{backup: backup} do
    assert {:ok, scheduled} = BackupWorker.schedule_deletion(backup)
    assert scheduled.state == "scheduled"
    assert DateTime.compare(scheduled.scheduled_at, DateTime.utc_now()) == :gt

    assert {:ok, urgent} = BackupWorker.delete(backup)
    assert urgent.id == scheduled.id
    assert urgent.state == "available"
    assert DateTime.compare(urgent.scheduled_at, DateTime.utc_now()) in [:lt, :eq]
    assert Repo.aggregate(Job, :count) == 1
  end

  test "an old pending deletion stays unique beyond one day", %{backup: backup} do
    assert {:ok, scheduled} = BackupWorker.schedule_deletion(backup)

    scheduled
    |> Ecto.Changeset.change(inserted_at: DateTime.add(DateTime.utc_now(), -172_800, :second))
    |> Repo.update!()

    assert {:ok, urgent} = BackupWorker.delete(backup)
    assert urgent.id == scheduled.id
    assert urgent.state == "available"
    assert Repo.aggregate(Job, :count) == 1
  end

  test "repeated urgent requests do not create additional jobs", %{backup: backup} do
    assert {:ok, first} = BackupWorker.delete(backup)
    assert {:ok, second} = BackupWorker.delete(backup)
    assert first.id == second.id
    assert Repo.aggregate(Job, :count) == 1
  end

  test "retention scheduling cannot postpone an urgent deletion", %{backup: backup} do
    assert {:ok, urgent} = BackupWorker.delete(backup)
    urgent_deadline = Repo.get!(Job, urgent.id).scheduled_at
    assert {:ok, scheduled} = BackupWorker.schedule_deletion(backup)
    assert scheduled.id == urgent.id
    assert scheduled.state == "available"
    assert scheduled.scheduled_at == urgent_deadline
  end

  test "an executing deletion keeps its existing ownership", %{backup: backup} do
    assert {:ok, pending} = BackupWorker.schedule_deletion(backup)

    executing =
      pending
      |> Ecto.Changeset.change(state: "executing", attempted_at: DateTime.utc_now(), attempt: 1)
      |> Repo.update!()

    assert {:ok, result} = BackupWorker.delete(backup)
    assert result.id == executing.id
    assert Repo.get!(Job, executing.id).state == "executing"
    assert Repo.aggregate(Job, :count) == 1
  end

  test "a suspended deletion is not resumed by cleanup", %{backup: backup} do
    assert {:ok, pending} = BackupWorker.schedule_deletion(backup)

    suspended = pending |> Ecto.Changeset.change(state: "suspended") |> Repo.update!()

    assert {:ok, result} = BackupWorker.delete(backup)
    assert result.id == suspended.id
    assert Repo.get!(Job, suspended.id).state == "suspended"
    assert Repo.aggregate(Job, :count) == 1
  end

  test "a completed job is not resurrected", %{backup: backup} do
    assert {:ok, pending} = BackupWorker.schedule_deletion(backup)

    completed =
      pending
      |> Ecto.Changeset.change(state: "completed", completed_at: DateTime.utc_now())
      |> Repo.update!()

    assert {:ok, result} = BackupWorker.delete(backup)
    assert result.id != completed.id
    assert result.state == "available"
    assert Repo.get!(Job, completed.id).state == "completed"
  end
end

# end of backup_worker_deletion_test.exs
