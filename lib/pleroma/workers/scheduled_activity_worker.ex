# Pleroma: A lightweight social networking server
# Copyright 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: scheduled_activity_worker.ex
# Purpose: Publish one current, user-owned scheduled draft atomically.
# Responsibilities: Claim locking, current owner checks and bounded retry results.
# Does not authorize HTTP requests, invent atoms, or discard failed draft data.

defmodule Pleroma.Workers.ScheduledActivityWorker do
  @moduledoc """
  Publishes scheduled drafts after claiming their current database row.
  """

  # A transient database or publication failure must retain a retriable job.
  # Five attempts bound that recovery without permanently retrying a bad draft.
  use Pleroma.Workers.WorkerHelper, queue: "scheduled_activities", max_attempts: 5

  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI

  import Ecto.Query

  require Logger

  defguardp valid_job_id(id) when (is_binary(id) and byte_size(id) > 0) or is_integer(id)

  @impl Oban.Worker
  def perform(%Job{args: %{"activity_id" => activity_id} = args})
      when valid_job_id(activity_id) do
    # Both HA workers and rescheduling requests serialize on this draft. A
    # successful inner post is not an owning commit: failure to remove the
    # schedule must roll back its SQL writes and deferred live effects too.
    result =
      Repo.transaction(
        fn ->
          with %ScheduledActivity{} = scheduled_activity <-
                 ScheduledActivity.get_for_publication(activity_id),
               :ok <- current_schedule(scheduled_activity, args),
               :ok <- due_now(scheduled_activity),
               {:ok, user} <- current_user(scheduled_activity.user_id),
               {:ok, params} <- post_params(scheduled_activity.params),
               {:ok, activity} <- CommonAPI.post(user, params),
               {:ok, _} <- ScheduledActivity.delete(scheduled_activity) do
            activity
          else
            nil -> Repo.rollback({:cancel, :scheduled_activity_not_found})
            {:cancel, _} = cancel -> Repo.rollback(cancel)
            {:snooze, _} = snooze -> Repo.rollback(snooze)
            {:error, reason} -> Repo.rollback(reason)
          end
        end,
        Pleroma.Utils.query_timeout()
      )

    publication_result(result, activity_id)
  end

  def perform(%Job{}), do: :discard

  @impl Oban.Worker
  # Allow the bounded SQL publication to complete before Oban kills the worker.
  def timeout(_job), do: :timer.seconds(30)

  defp publication_result({:error, {:cancel, :scheduled_activity_not_found}}, id) do
    Logger.error("#{__MODULE__} Couldn't find scheduled activity: #{id}")
    {:cancel, :scheduled_activity_not_found}
  end

  defp publication_result({:error, {:cancel, :user_not_found}}, id) do
    Logger.error("#{__MODULE__} Couldn't find user for scheduled activity: #{id}")
    {:cancel, :user_not_found}
  end

  defp publication_result({:error, {:cancel, _} = cancel}, _id), do: cancel
  defp publication_result({:error, {:snooze, _} = snooze}, _id), do: snooze
  defp publication_result(result, _id), do: result

  defp current_schedule(%ScheduledActivity{scheduled_at: %NaiveDateTime{} = at}, args) do
    case Map.fetch(args, "scheduled_at") do
      :error ->
        :ok

      {:ok, expected} ->
        if expected == NaiveDateTime.to_iso8601(at),
          do: :ok,
          else: {:cancel, :scheduled_activity_superseded}
    end
  end

  defp current_schedule(_activity, _args), do: {:cancel, :invalid_scheduled_at}

  defp due_now(%ScheduledActivity{scheduled_at: at}) do
    now = NaiveDateTime.utc_now()

    if NaiveDateTime.compare(at, now) == :gt do
      # Oban snoozes use whole seconds. Round up so legacy jobs cannot publish
      # a rescheduled draft before its current database deadline.
      milliseconds = NaiveDateTime.diff(at, now, :millisecond)
      {:snooze, max(div(milliseconds + 999, 1_000), 1)}
    else
      :ok
    end
  end

  defp current_user(id) do
    # Cached activation state is not publication authority. Lock the persisted
    # owner until the draft's publication commits or rolls back.
    case Repo.one(from(u in User, where: u.id == ^id, lock: "FOR UPDATE")) do
      %User{local: true, is_active: true} = user -> {:ok, user}
      %User{local: false} -> {:cancel, :scheduled_user_not_local}
      %User{} -> {:cancel, :scheduled_user_inactive}
      nil -> {:cancel, :user_not_found}
    end
  end

  defp post_params(params) when is_map(params) do
    params = atomize_keys(params)

    if is_binary(params[:status]),
      do: {:ok, params},
      else: {:cancel, :invalid_scheduled_parameters}
  rescue
    # Reject unknown persisted parameter keys without creating new atoms.
    # Database failures are deliberately not caught by this input boundary.
    ArgumentError -> {:cancel, :invalid_scheduled_parameters}
  end

  defp post_params(_params), do: {:cancel, :invalid_scheduled_parameters}

  defp atomize_keys(map) do
    Map.new(map, fn {key, value} ->
      atom = if is_atom(key), do: key, else: String.to_existing_atom(key)
      value = if is_map(value), do: atomize_keys(value), else: value
      {atom, value}
    end)
  end
end

# end of scheduled_activity_worker.ex
