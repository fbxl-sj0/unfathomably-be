# Unfathomably BE - retained_object_marker.ex
# Advances retention bookkeeping without waiting behind active object writers.
# Does not choose deletion candidates, remove objects, or change their content.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.RetainedObjectMarker do
  @moduledoc """
  Marks retained cleanup candidates without contending with federation writes.

  Protected old rows need a fresh scan timestamp so they do not pin every
  janitor pass to the same range. A busy row can safely wait for a later pass.
  Each batch selects and updates in one statement. Committing between batches
  releases row locks and preserves work when the following batch fails or the
  maintenance budget is reached. An enclosing transaction owns its own commit.
  """

  import Ecto.Query

  alias Pleroma.Object
  alias Pleroma.Repo

  require Logger

  @default_timeout_ms 5_000
  @max_timeout_ms 10_000
  # Leave PostgreSQL time to deliver cancellation before DBConnection expires.
  @checkout_buffer_ms 5_000
  # This size kept each write below the current statement budget in the
  # 20,000-candidate fixture. The page budget limits how long one scan can mark.
  @batch_size 512
  @page_budget_ms 30_000

  def touch(object_ids, opts \\ [])
  def touch([], _opts), do: {0, nil}

  def touch(object_ids, opts) when is_list(object_ids) do
    timeout_ms = timeout_ms(opts)
    timestamp = NaiveDateTime.utc_now()

    count =
      if Repo.in_transaction?() do
        case write_batch(object_ids, timestamp, timeout_ms, true) do
          {:ok, {count, nil}} -> count
          {:error, _reason} -> 0
        end
      else
        write_batches(object_ids, timestamp, timeout_ms)
      end

    {count, nil}
  end

  defp write_batches(object_ids, timestamp, timeout_ms) do
    deadline_ms = System.monotonic_time(:millisecond) + @page_budget_ms
    batch_budget_ms = timeout_ms + @checkout_buffer_ms

    object_ids
    |> Enum.sort()
    |> Enum.dedup()
    |> Enum.chunk_every(@batch_size)
    |> Enum.reduce_while(0, fn ids, count ->
      if System.monotonic_time(:millisecond) + batch_budget_ms <= deadline_ms do
        case write_batch(ids, timestamp, timeout_ms, false) do
          {:ok, {updated, nil}} -> {:cont, count + updated}
          {:error, _reason} -> {:halt, count}
        end
      else
        # Untouched rows keep their scan timestamps and remain eligible when
        # the cleanup cursor next reaches them.
        Logger.debug("Retained object marking reached its page budget after #{count} updates")
        {:halt, count}
      end
    end)
  end

  defp write_batch(object_ids, timestamp, timeout_ms, nested?) do
    # NO KEY UPDATE permits foreign-key readers. SKIP LOCKED avoids a batch
    # holding its earlier rows while waiting for one active federation writer.
    # Stable ordering also keeps overlapping maintenance batches consistent.
    available =
      Object
      |> where([object], object.id in ^object_ids)
      |> order_by([object], asc: object.id)
      |> select([object], object.id)
      |> lock("FOR NO KEY UPDATE SKIP LOCKED")

    # The locked IDs are evaluated once as an array. PostgreSQL can use the
    # primary-key index for the update instead of joining to a whole-table scan.
    query = Object |> where([object], fragment("? = ANY(ARRAY?)", object.id, subquery(available)))
    connection_timeout_ms = timeout_ms + @checkout_buffer_ms

    # SKIP LOCKED only bounds row-lock waits, not index/IO or trigger work.
    # SET LOCAL rolls back with this transaction and cannot change pool-wide
    # session defaults. Restore it explicitly when nested in a caller's work.
    write = fn ->
      %{rows: [[previous_timeout, previous_ms]]} =
        Repo.query!(
          "SELECT current_setting('statement_timeout'), setting::bigint " <>
            "FROM pg_settings WHERE name = 'statement_timeout'",
          [],
          timeout: connection_timeout_ms
        )

      allowed_ms = if previous_ms > 0, do: min(previous_ms, timeout_ms), else: timeout_ms

      set_statement_timeout(Integer.to_string(allowed_ms), connection_timeout_ms)

      if nested? do
        try do
          Repo.update_all(query, [set: [updated_at: timestamp]],
            timeout: connection_timeout_ms,
            mode: :savepoint
          )
        after
          set_statement_timeout(previous_timeout, connection_timeout_ms)
        end
      else
        Repo.update_all(query, [set: [updated_at: timestamp]], timeout: connection_timeout_ms)
      end
    end

    if nested?, do: {:ok, write.()}, else: Repo.transaction(write, timeout: connection_timeout_ms)
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      reason =
        case error do
          %Postgrex.Error{postgres: %{code: code}} -> code
          _ -> :connection_error
        end

      Logger.warning("Retained object scan marker deferred after database failure: #{reason}")
      {:error, reason}
  end

  defp set_statement_timeout(value, connection_timeout_ms) do
    Repo.query!("SELECT set_config('statement_timeout', $1, true)", [value],
      timeout: connection_timeout_ms
    )
  end

  defp timeout_ms(opts) do
    case Keyword.get(opts, :timeout, @default_timeout_ms) do
      timeout when is_integer(timeout) and timeout > 0 -> min(timeout, @max_timeout_ms)
      _ -> @default_timeout_ms
    end
  end
end

# end of retained_object_marker.ex
