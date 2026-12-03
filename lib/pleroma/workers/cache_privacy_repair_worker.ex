# Project: Unfathomably committed privacy repair
# File: cache_privacy_repair_worker.ex
# Purpose: Retry committed privacy-cache repair independently of its writer.
# Responsibilities: Dedicated queue isolation, recovery and bounded retry pacing.
# This worker does not grant access, retain content or contact federation peers.

defmodule Pleroma.Workers.CachePrivacyRepairWorker do
  use Pleroma.Workers.WorkerHelper, queue: "cache_repair", max_attempts: 20

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "recover"}}) do
    case Pleroma.CachePrivacyRepair.recover_cluster() do
      :ok -> :ok
      {:error, _reason} -> {:snooze, 30}
    end
  end

  def perform(_job), do: {:cancel, :invalid_cache_privacy_repair}

  @impl Oban.Worker
  def timeout(_job), do: :timer.minutes(2)
end

# end of cache_privacy_repair_worker.ex
