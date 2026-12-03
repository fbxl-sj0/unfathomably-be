# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: delete_worker.ex
# Purpose: Run slow account and instance deletion outside request handling.
# Responsibilities: Resolve current users and preserve retryable cleanup failures.
# This file does not decide ActivityPub ownership or grant deletion permissions.

defmodule Pleroma.Workers.DeleteWorker do
  @moduledoc """
  Runs slow user and instance deletion work away from the normal background queue.
  """

  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.User

  use Pleroma.Workers.WorkerHelper,
    queue: "slow",
    # Cleanup commits bounded progress, so transient failures can retry safely.
    # The ordinary slow-queue retry setting still overrides this default.
    max_attempts: 5,
    unique: [period: :infinity, states: :incomplete]

  defguardp valid_job_id(id) when (is_binary(id) and byte_size(id) > 0) or is_integer(id)

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "delete_user", "user_id" => user_id} = args})
      when valid_job_id(user_id) do
    with %User{} = user <- get_user(user_id),
         {:ok, _deleted_count} <- ScheduledActivity.delete_all_for_user(user) do
      User.perform(:delete, user)
    else
      nil -> cleanup_missing_user(args)
      {:error, _changeset} = error -> error
    end
  end

  def perform(%Job{args: %{"op" => "delete_instance", "host" => host}})
      when is_binary(host) and byte_size(host) > 0 do
    Instance.perform(:delete_instance, host)
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(900)

  defp cleanup_missing_user(%{"actor_id" => actor_id}) when is_binary(actor_id) do
    # A previous attempt may have committed the FK cascade before cache cleanup
    # failed. The durable actor URI lets that cache-only step retry without
    # deleting another account or recreating moderation relationships.
    case User.invalidate_relationship_target_cache(actor_id) do
      :ok -> {:cancel, :user_not_found}
      {:error, _reason} = error -> error
    end
  end

  defp cleanup_missing_user(_args), do: {:cancel, :user_not_found}

  defp get_user(user_id) do
    # Actor cache misses are not authoritative during destructive cleanup.
    # Database outages must reach Oban instead of becoming permanent cancellation.
    Repo.get(User, user_id)
  rescue
    Ecto.Query.CastError -> nil
  end
end

# end of delete_worker.ex
