# Project: Unfathomably BE
# File: event_reminder_worker.ex
# Purpose: Schedule and deliver upcoming-event reminders.
# The worker uses stored Event state. It does not edit events or contact peers.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.EventReminderWorker do
  @moduledoc """
  Generates notifications for upcoming events.
  """
  use Pleroma.Workers.WorkerHelper, queue: "event_reminders"

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Notification
  alias Pleroma.Object

  defguardp valid_job_id(id) when (is_binary(id) and byte_size(id) > 0) or is_integer(id)

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "event_reminder", "activity_id" => activity_id}})
      when valid_job_id(activity_id) do
    with %Activity{} = activity <- find_event_activity(activity_id) do
      if reminder_suppressed?(activity.object) do
        {:cancel, :event_not_scheduled}
      else
        activity
        |> Notification.create_event_notifications()
        |> handle_notification_result()
      end
    else
      {:error, :event_activity_not_found} -> {:cancel, :event_activity_not_found}
    end
  end

  def perform(%Job{}), do: :discard

  defp find_event_activity(activity_id) do
    # A queued job may outlive an edit or cancellation. Read the current
    # object from PostgreSQL instead of relying on the original job payload.
    with nil <-
           Activity.get_by_id(activity_id, filter: [:restrict_deactivated], preload: [:object]) do
      {:error, :event_activity_not_found}
    end
  rescue
    _ -> {:error, :event_activity_not_found}
  end

  def schedule_event_reminder(%Activity{data: %{"type" => "Create"}, id: activity_id} = activity) do
    with %Object{data: %{"type" => "Event", "startTime" => start_time}} = event <-
           Object.normalize(activity),
         false <- reminder_suppressed?(event),
         {:ok, start_time, _} <- DateTime.from_iso8601(start_time),
         :gt <-
           DateTime.compare(
             start_time |> DateTime.add(60 * 60 * -2, :second),
             DateTime.utc_now()
           ) do
      %{
        op: "event_reminder",
        activity_id: activity_id
      }
      |> new(scheduled_at: start_time |> DateTime.add(60 * 60 * -2, :second))
      |> Oban.insert()
    else
      _ -> {:error, activity}
    end
  end

  def schedule_event_reminder(
        %Activity{data: %{"type" => "Update", "object" => %{"id" => ap_id}}} = activity
      ) do
    with %Activity{id: activity_id} = create_activity <-
           Activity.get_create_by_object_ap_id(ap_id),
         {:ok, _} <- remove_event_reminders(activity_id) do
      schedule_event_reminder(create_activity)
    else
      _ -> {:error, activity}
    end
  end

  def schedule_event_reminder(activity) do
    {:error, activity}
  end

  defp reminder_suppressed?(%Object{data: %{"type" => "Event"} = data}) do
    Pleroma.EventStatus.from_object(data) in ["cancelled", "postponed"]
  end

  defp reminder_suppressed?(_object), do: false

  defp handle_notification_result({:ok, _result}), do: :ok
  defp handle_notification_result({:error, reason}), do: {:error, reason}
  defp handle_notification_result(_result), do: :ok

  defp remove_event_reminders(activity_id) do
    from(j in Oban.Job,
      where: j.state == "scheduled",
      where: j.queue == "event_reminders",
      where: fragment("?->>'activity_id' = ?", j.args, ^activity_id)
    )
    |> Oban.cancel_all_jobs()
  end
end

# end of event_reminder_worker.ex
