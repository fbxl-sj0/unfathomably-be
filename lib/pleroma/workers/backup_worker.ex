# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: backup_worker.ex
# Purpose: Process account exports and schedule their eventual deletion.
# Responsibilities: Keep deletion work unique and advance urgent cleanup safely.
# This file intentionally does NOT choose retention policy or implement archive storage.

defmodule Pleroma.Workers.BackupWorker do
  use Oban.Worker, queue: :backup, max_attempts: 1

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.User.Backup

  import Ecto.Query, only: [from: 2]

  @delete_unique [
    period: :infinity,
    fields: [:worker, :args],
    states: [:available, :scheduled, :executing, :retryable, :suspended]
  ]

  defguardp valid_job_id(id) when (is_binary(id) and byte_size(id) > 0) or is_integer(id)

  def process(backup, admin_user_id \\ nil) do
    %{"op" => "process", "backup_id" => backup.id, "admin_user_id" => admin_user_id}
    |> new()
    |> Oban.insert()
  end

  def schedule_deletion(backup) do
    days = Pleroma.Config.get([Backup, :purge_after_days])
    time = 60 * 60 * 24 * days
    scheduled_at = Calendar.NaiveDateTime.add!(backup.inserted_at, time)

    %{"op" => "delete", "backup_id" => backup.id}
    |> new(scheduled_at: scheduled_at, unique: @delete_unique)
    |> Oban.insert()
  end

  def delete(backup) do
    %{"op" => "delete", "backup_id" => backup.id}
    |> new(unique: @delete_unique)
    |> Oban.insert()
    |> activate_scheduled_deletion()
  end

  defp activate_scheduled_deletion(
         {:ok, %Job{id: job_id, conflict?: true, state: "scheduled"} = job}
       ) do
    # Retention already queued this delete, but an obsolete export must not
    # wait for that future deadline. The state predicate is checked atomically
    # by Oban, so a concurrent execution or completion cannot be resurrected.
    query =
      from(candidate in Job, where: candidate.id == ^job_id and candidate.state == "scheduled")

    with {:ok, _count} <- Oban.retry_all_jobs(query) do
      current = Repo.get(Job, job_id) || job
      {:ok, %{current | conflict?: true}}
    end
  end

  defp activate_scheduled_deletion(result), do: result

  @impl Oban.Worker
  def perform(%Job{
        args: %{"op" => "process", "backup_id" => backup_id, "admin_user_id" => admin_user_id}
      })
      when valid_job_id(backup_id) do
    with %Backup{} = source_backup <- get_backup(backup_id),
         {:ok, %Backup{} = backup} <- Backup.process(source_backup),
         {:ok, _job} <- schedule_deletion(backup),
         :ok <- Backup.remove_outdated(backup),
         :ok <- maybe_deliver_email(backup, admin_user_id) do
      {:ok, backup}
    else
      nil -> {:cancel, :backup_not_found}
      {:error, reason} -> {:cancel, reason}
    end
  end

  def perform(%Job{args: %{"op" => "delete", "backup_id" => backup_id}})
      when valid_job_id(backup_id) do
    case get_backup(backup_id) do
      %Backup{} = backup -> Backup.delete(backup)
      nil -> :ok
    end
  end

  def perform(%Job{}), do: :discard

  @impl Oban.Worker
  def timeout(_job), do: Pleroma.Config.get([Backup, :timeout], :timer.minutes(30))

  defp get_backup(backup_id) do
    Backup.get(backup_id)
  rescue
    _ -> nil
  end

  defp has_email?(user) do
    not is_nil(user.email) and user.email != ""
  end

  defp maybe_deliver_email(backup, admin_user_id) do
    has_mailer = Pleroma.Config.get([Pleroma.Emails.Mailer, :enabled])
    backup = backup |> Pleroma.Repo.preload(:user)

    if has_email?(backup.user) and has_mailer do
      backup
      |> Pleroma.Emails.UserEmail.backup_is_ready_email(admin_user_id)
      |> Pleroma.Emails.Mailer.deliver()

      :ok
    else
      :ok
    end
  end
end

# end of backup_worker.ex
