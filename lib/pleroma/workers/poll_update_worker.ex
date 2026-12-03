# Project: Unfathomably ActivityPub workers
# File: poll_update_worker.ex
# Purpose: Publish coalesced poll-count Updates after accepted votes.
# Responsibilities: Reload local Questions and federate their latest counts.
# This file intentionally does not process votes or modify poll records.

defmodule Pleroma.Workers.PollUpdateWorker do
  use Oban.Worker,
    queue: :federator_outgoing,
    max_attempts: 5,
    unique: [
      period: :infinity,
      keys: [:poll_id],
      states: [:available, :scheduled, :retryable]
    ]

  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Utils

  @update_delay_seconds 120

  def enqueue(poll_id) when is_binary(poll_id) do
    %{poll_id: poll_id}
    |> new(schedule_in: @update_delay_seconds)
    |> Oban.insert!()
  end

  def enqueue(_poll_id), do: :noop

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"poll_id" => poll_id}}) when is_binary(poll_id) do
    with %Object{data: %{"type" => "Question", "actor" => actor} = data} <-
           Object.get_by_ap_id(poll_id),
         %User{local: true} = user <- User.get_cached_by_ap_id(actor),
         updated_question <- Map.put(data, "updated", Utils.make_date()),
         {:ok, update_data, _meta} <- Builder.update(user, updated_question),
         {:ok, _activity, _meta} <- Pipeline.common_pipeline(update_data, local: true) do
      :ok
    else
      {:error, reason} -> {:error, reason}
      _ -> :cancel
    end
  end

  def perform(_job), do: :cancel
end

# end of poll_update_worker.ex
