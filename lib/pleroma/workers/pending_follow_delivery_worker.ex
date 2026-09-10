# Unfathomably pending Follow delivery recovery
#
# File: pending_follow_delivery_worker.ex
#
# Purpose:
#   Re-deliver a local ActivityPub Follow once when an asynchronous peer
#   acknowledged the first inbox request but left the relationship pending.
#
# Responsibilities:
#   - schedule one bounded check after a local-to-remote Follow
#   - verify that the exact relationship is still pending
#   - create one distinct outbound delivery generation for the stored Follow
#
# This file intentionally does not approve relationships, poll remote APIs, or
# retry accepted, rejected, removed, incoming, or non-ActivityPub follows.

defmodule Pleroma.Workers.PendingFollowDeliveryWorker do
  use Oban.Worker,
    queue: :background,
    max_attempts: 1,
    unique: [period: :infinity, states: :incomplete, keys: [:activity_id]]

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.User
  alias Pleroma.Web.Federator

  require Logger

  # Worker-driven peers commonly purge an undone relationship on a 30-second
  # stator cycle. Waiting for two such intervals avoids racing the stale row.
  @retry_delay_seconds 60

  def maybe_enqueue(%Activity{
        id: activity_id,
        local: true,
        data: %{"actor" => actor_id, "object" => followed_id, "type" => "Follow"}
      })
      when is_binary(activity_id) and is_binary(actor_id) and is_binary(followed_id) do
    with %User{local: true} = follower <- User.get_cached_by_ap_id(actor_id),
         %User{local: false} = followed <- User.get_cached_by_ap_id(followed_id),
         %FollowingRelationship{state: :follow_pending} <-
           FollowingRelationship.get(follower, followed) do
      %{"activity_id" => activity_id}
      |> new(schedule_in: @retry_delay_seconds)
      |> Oban.insert()
      |> case do
        {:ok, _job} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "Could not schedule pending Follow delivery recovery: #{inspect(reason)}"
          )

          :ok
      end
    else
      _ -> :ok
    end
  end

  def maybe_enqueue(_activity), do: :ok

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"activity_id" => activity_id}}) when is_binary(activity_id) do
    with %Activity{
           local: true,
           data: %{
             "actor" => actor_id,
             "id" => follow_id,
             "object" => followed_id,
             "type" => "Follow"
           }
         } = activity <- Activity.get_by_id(activity_id),
         %User{local: true} = follower <- User.get_cached_by_ap_id(actor_id),
         %User{local: false} = followed <- User.get_cached_by_ap_id(followed_id),
         %FollowingRelationship{state: :follow_pending} <-
           FollowingRelationship.get(follower, followed),
         {:ok, _job_or_disabled} <-
           Federator.redeliver(activity, "pending-follow:" <> follow_id) do
      :ok
    else
      nil -> :ok
      %FollowingRelationship{} -> :ok
      %User{} -> :ok
      {:error, reason} -> {:error, reason}
      _ -> :ok
    end
  end

  def perform(%Oban.Job{}), do: {:cancel, :bad_request}
end

# end of pending_follow_delivery_worker.ex
