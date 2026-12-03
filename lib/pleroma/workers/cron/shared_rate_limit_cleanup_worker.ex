# Project: Unfathomably request protection
# File: shared_rate_limit_cleanup_worker.ex
# Purpose: Remove expired shared rate-limit counters in bounded batches.
# Responsibilities: Delete at most 500 unlocked expired rows per scheduled run.
# Does not contain: Rate-limit policy or request handling.
defmodule Pleroma.Workers.Cron.SharedRateLimitCleanupWorker do
  @moduledoc false
  use Oban.Worker, queue: :background, max_attempts: 3

  alias Pleroma.Repo

  @cleanup_sql """
  WITH expired AS (
    SELECT key_hash
    FROM shared_rate_limit_counters
    WHERE expires_at <= statement_timestamp()
    ORDER BY expires_at
    LIMIT 500
    FOR UPDATE SKIP LOCKED
  )
  DELETE FROM shared_rate_limit_counters AS counters
  USING expired
  WHERE counters.key_hash = expired.key_hash
  """

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    case Repo.query(@cleanup_sql) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end
end

# End of shared_rate_limit_cleanup_worker.ex
