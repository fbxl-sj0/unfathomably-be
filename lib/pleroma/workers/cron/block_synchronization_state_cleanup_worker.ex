# Project: Unfathomably block synchronization maintenance
# File: block_synchronization_state_cleanup_worker.ex
# Purpose: Bound the retention of concurrency markers left by remote block changes.
# Responsibilities: One indexed, finite cleanup batch per scheduled execution.
# This file does not expire actual blocks or alter relationship policy.
defmodule Pleroma.Workers.Cron.BlockSynchronizationStateCleanupWorker do
  use Oban.Worker,
    queue: :background,
    max_attempts: 3,
    unique: [period: 3_600, states: :incomplete]

  alias Pleroma.Web.ActivityPub.BlockSynchronization.State

  # Thirty days greatly exceeds a bounded fetch/reconciliation interval.
  # Hourly 5,000-row batches avoid a large transaction or an unbounded loop.
  @retention_seconds 30 * 24 * 60 * 60
  @batch_size 5_000

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    cutoff = NaiveDateTime.add(NaiveDateTime.utc_now(), -@retention_seconds, :second)
    with {:ok, _deleted} <- State.prune(cutoff, @batch_size), do: :ok
  end
end

# end of block_synchronization_state_cleanup_worker.ex
