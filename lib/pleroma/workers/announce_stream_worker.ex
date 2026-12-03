# Unfathomably BE
# File: workers/announce_stream_worker.ex
# Purpose: Deliver boosts only after their enclosing database transaction commits.
# Responsibilities: Reload committed targets and publish through normal stream filters.
# This file does not fetch remote objects, create activities, or bypass visibility rules.

defmodule Pleroma.Workers.AnnounceStreamWorker do
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub

  use Oban.Worker,
    queue: :background,
    max_attempts: 3,
    unique: [
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable, :suspended],
      keys: [:activity_id]
    ]

  def enqueue(%Activity{id: id}) do
    %{activity_id: id}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"activity_id" => id}}) do
    case Activity.get_by_id_with_object(id) do
      %Activity{data: %{"type" => "Announce"}, object: %Object{data: %{"type" => type}}} =
          activity
      when type != "Tombstone" ->
        ActivityPub.stream_out(activity)
        :ok

      _removed_target ->
        {:cancel, :announce_no_longer_available}
    end
  end

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(30)
end

# end of workers/announce_stream_worker.ex
