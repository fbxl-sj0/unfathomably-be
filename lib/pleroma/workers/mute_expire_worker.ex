# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: mute_expire_worker.ex
# Purpose: Expire only the mute state owned by a due timer.
# Responsibilities: Deadline validation, generation checks and bounded retries.
# Does not create mutes, fetch remote actors or emit human moderation events.

defmodule Pleroma.Workers.MuteExpireWorker do
  use Pleroma.Workers.WorkerHelper, queue: "mute_expire", max_attempts: 5

  alias Pleroma.ThreadMute
  alias Pleroma.UserRelationship

  defguardp valid_job_id(id) when (is_binary(id) and byte_size(id) > 0) or is_integer(id)

  def expiration_at(0), do: {:ok, nil}

  def expiration_at(duration) when is_integer(duration) and duration > 0 do
    now = DateTime.utc_now()
    # Relationships store whole seconds. Round up rather than shortening the
    # requested interval when the caller arrives between second boundaries.
    rounding = if elem(now.microsecond, 0) == 0, do: 0, else: 1

    case DateTime.from_unix(DateTime.to_unix(now) + duration + rounding) do
      {:ok, deadline} -> {:ok, deadline}
      _ -> {:error, :invalid_duration}
    end
  end

  def expiration_at(_duration), do: {:error, :invalid_duration}

  def schedule_user(_muter_id, _mutee_id, nil), do: {:ok, nil}

  def schedule_user(muter_id, mutee_id, %DateTime{} = expires_at) do
    enqueue("unmute_user", %{"muter_id" => muter_id, "mutee_id" => mutee_id},
      scheduled_at: expires_at
    )
  end

  def schedule_conversation(_user_id, _activity_id, _mute_id, nil), do: {:ok, nil}

  def schedule_conversation(user_id, activity_id, mute_id, %DateTime{} = expires_at) do
    enqueue(
      "unmute_conversation",
      %{
        "user_id" => user_id,
        "activity_id" => activity_id,
        "thread_mute_id" => mute_id,
        "expires_at" => DateTime.to_iso8601(expires_at)
      },
      scheduled_at: expires_at
    )
  end

  @impl Oban.Worker
  def perform(%Job{
        args: %{"op" => "unmute_user", "muter_id" => muter_id, "mutee_id" => mutee_id}
      })
      when valid_job_id(muter_id) and valid_job_id(mutee_id) do
    UserRelationship.expire_mutes(muter_id, mutee_id)
  end

  def perform(%Job{
        args: %{
          "op" => "unmute_conversation",
          "user_id" => user_id,
          "activity_id" => activity_id,
          "thread_mute_id" => mute_id,
          "expires_at" => expires_at
        }
      })
      when valid_job_id(user_id) and valid_job_id(activity_id) and is_binary(expires_at) and
             byte_size(expires_at) <= 40 do
    with {:ok, user_id} <- UserRelationship.cast_mute_user_id(user_id),
         {:ok, mute_id} <- Ecto.Type.cast(:integer, mute_id),
         # Thread mute primary keys use PostgreSQL's signed bigint range.
         true <- is_integer(mute_id) and mute_id > 0 and mute_id <= 9_223_372_036_854_775_807,
         {:ok, deadline, 0} <- DateTime.from_iso8601(expires_at) do
      remaining = DateTime.diff(deadline, DateTime.utc_now(), :millisecond)

      if remaining > 0 do
        {:snooze, div(remaining + 999, 1_000)}
      else
        ThreadMute.remove_mute_instance(user_id, mute_id)
        :ok
      end
    else
      _ -> :discard
    end
  end

  def perform(%Job{
        args:
          %{"op" => "unmute_conversation", "user_id" => user_id, "activity_id" => activity_id} =
            args
      })
      when valid_job_id(user_id) and valid_job_id(activity_id) do
    # Old jobs contain neither a mute-row generation nor a deadline. The
    # referenced activity cannot distinguish the old mute from a later one.
    if Map.has_key?(args, "thread_mute_id") or Map.has_key?(args, "expires_at") do
      :discard
    else
      {:cancel, :unversioned_conversation_mute}
    end
  end

  def perform(%Job{}), do: :discard

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(5)
end

# end of mute_expire_worker.ex
