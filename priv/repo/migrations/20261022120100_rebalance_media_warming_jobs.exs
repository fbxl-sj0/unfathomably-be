# Unfathomably BE
# File: 20261022120100_rebalance_media_warming_jobs.exs
# Purpose: Move pending optional previews out of the shared background queue.
# Responsibilities: Reassign bounded batches and retire previews over a day old.
# Does not delete jobs, modify media, or interrupt executing workers.

defmodule Pleroma.Repo.Migrations.RebalanceMediaWarmingJobs do
  use Ecto.Migration

  @disable_ddl_transaction true
  @worker "Pleroma.Workers.MediaProxyWarmingWorker"
  @batch_size 1_000

  def up do
    move_jobs("background", "media_warming", true)
  end

  def down do
    # Expired optional downloads stay cancelled; they can be recreated on
    # demand. Pending useful work returns to the queue understood by old code.
    move_jobs("media_warming", "background", false)
  end

  defp move_jobs(source, destination, expire?) do
    %{num_rows: count} =
      repo().query!(
        """
        WITH batch AS (
          SELECT id FROM oban_jobs
          WHERE worker = $1 AND queue = $2
            AND state IN ('available', 'scheduled', 'retryable', 'suspended')
          ORDER BY id LIMIT $4 FOR UPDATE SKIP LOCKED
        )
        UPDATE oban_jobs AS job
        SET queue = $3,
            state = CASE WHEN $5 AND job.inserted_at < now() - interval '1 day'
                         THEN 'cancelled' ELSE job.state END,
            cancelled_at = CASE WHEN $5 AND job.inserted_at < now() - interval '1 day'
                                THEN now() ELSE job.cancelled_at END
        FROM batch WHERE job.id = batch.id
        """,
        [@worker, source, destination, @batch_size, expire?],
        timeout: 15_000
      )

    if count > 0 do
      Process.sleep(25)
      move_jobs(source, destination, expire?)
    end
  end
end

# end of 20261022120100_rebalance_media_warming_jobs.exs
