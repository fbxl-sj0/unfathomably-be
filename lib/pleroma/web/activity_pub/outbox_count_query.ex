# Unfathomably ActivityPub
# File: outbox_count_query.ex
# Purpose: Cancel optional outbox SQL metadata before its connection expires.
# Responsibilities: Statement budget, savepoint recovery and caller restoration.
# Does not choose audiences, cache totals, render collections or change global settings.

defmodule Pleroma.Web.ActivityPub.OutboxCountQuery do
  import Ecto.Query, only: [exclude: 2, select: 3]

  alias Pleroma.Repo
  alias Postgrex.Result

  @statement_timeout_ms 5_000
  # PostgreSQL must have time to report cancellation and restore the connection
  # before DBConnection's client deadline tears down the socket.
  @connection_buffer_ms 5_000
  # Object lookups can be cold at any point in the cursor, so limit every
  # advance to the size already used during startup and near the deadline.
  @batch_rows 1_024
  # Keep the cheap aggregate for ordinary outboxes. The local note counter
  # selects a plan for large collections and never determines their totals.
  @minimum_batched_notes 8_192
  @batch_statement_ms 2_000
  @startup_second_statement_ms @batch_statement_ms + 1_000
  # A final short statement can prove exhaustion inside the existing budget.
  @tail_statement_ms div(@batch_statement_ms, 2)
  # Reserve time to change the statement timeout before issuing a late MOVE.
  @tail_setup_ms 100
  # Avoid starting a normal batch with a token timeout that cannot do useful
  # work. An explicitly shorter caller limit still takes precedence.
  @minimum_tail_statement_ms 250
  @batch_deadline_ms 8_000
  # Leave time to roll back the cursor scope before the client deadline.
  @batch_cleanup_ms 400
  @batch_options [prepare: :unnamed, timeout: @statement_timeout_ms + @connection_buffer_ms]

  def run_for_actor(
        %Ecto.Query{distinct: nil, limit: nil, offset: nil, group_bys: [], combinations: []} =
          query,
        %{local: true, note_count: notes},
        nil
      )
      when is_integer(notes) and notes >= @minimum_batched_notes do
    query
    |> exclude(:preload)
    |> exclude(:select)
    |> exclude(:order_by)
    |> select([activity], activity.id)
    |> then(&Repo.to_sql(:all, &1))
    |> run_batched()
  end

  def run_for_actor(query, _actor, _reader), do: run(query)

  def run(query, timeout_ms \\ @statement_timeout_ms)
      when is_integer(timeout_ms) and timeout_ms > 0 and timeout_ms <= @statement_timeout_ms do
    connection_timeout_ms = timeout_ms + @connection_buffer_ms

    result =
      Repo.transaction(
        fn ->
          %{rows: [[previous_timeout_ms]]} =
            Repo.query!(
              "SELECT setting::bigint FROM pg_settings WHERE name = 'statement_timeout'"
            )

          # A caller may already require a shorter statement deadline. Do not
          # relax it while acquiring optional federation metadata.
          statement_timeout_ms =
            if previous_timeout_ms > 0,
              do: min(timeout_ms, previous_timeout_ms),
              else: timeout_ms

          set_timeout(statement_timeout_ms)

          count_result =
            try do
              {:ok,
               Repo.aggregate(query, :count, :id,
                 prepare: :unnamed,
                 mode: :savepoint,
                 timeout: connection_timeout_ms
               )}
            rescue
              exception -> {:error, exception, __STACKTRACE__}
            end

          # Query-level savepoint mode rolls back cancellation before it is
          # raised. Catch it inside the callback so a nested Repo transaction
          # does not mark the caller's transaction failed.
          set_timeout(previous_timeout_ms)
          count_result
        end,
        timeout: connection_timeout_ms
      )

    case result do
      {:ok, {:ok, total}} ->
        total

      {:ok, {:error, exception, stacktrace}} ->
        reraise exception, stacktrace

      {:error, _reason} ->
        raise DBConnection.ConnectionError, "Outbox count transaction unavailable"
    end
  end

  defp run_batched({sql, params}) do
    result =
      Repo.transaction(
        fn ->
          started_at = System.monotonic_time(:millisecond)
          deadline = started_at + @batch_deadline_ms
          Repo.query!("SAVEPOINT outbox_count_scope", [], @batch_options)

          try do
            %{rows: [[caller_timeout_ms]]} =
              Repo.query!(
                "SELECT setting::bigint FROM pg_settings WHERE name = 'statement_timeout'",
                [],
                @batch_options
              )

            ceiling =
              if caller_timeout_ms > 0,
                do: min(caller_timeout_ms, @statement_timeout_ms),
                else: @statement_timeout_ms

            budget = %{
              deadline: deadline,
              aggregate_deadline: started_at + @statement_timeout_ms,
              statement_ceiling: ceiling
            }

            with :ok <- reserve_batch_window(deadline, ceiling),
                 :ok <- set_batch_timeout(ceiling, caller_timeout_ms),
                 {:ok, _} <-
                   Repo.query(
                     "DECLARE outbox_count_cursor NO SCROLL CURSOR FOR " <> sql,
                     params,
                     @batch_options
                   ) do
              count_batches(budget, ceiling, 0)
            end
          after
            # Both the transaction-local timeout and cursor belong to this
            # scope. Roll it back before returning to a caller's transaction.
            Repo.query!("ROLLBACK TO SAVEPOINT outbox_count_scope", [], @batch_options)
            Repo.query!("RELEASE SAVEPOINT outbox_count_scope", [], @batch_options)
          end
        end,
        timeout: @statement_timeout_ms + @connection_buffer_ms
      )

    case result do
      {:ok, {:ok, total}} ->
        total

      {:ok, {:error, :budget_exhausted}} ->
        raise DBConnection.ConnectionError, "Outbox count exceeded its total time budget"

      {:ok, {:error, exception}} ->
        raise exception

      {:error, _reason} ->
        raise DBConnection.ConnectionError, "Outbox count transaction unavailable"
    end
  end

  defp count_batches(budget, current_limit, total) do
    # MOVE reports how many rows it advanced past without sending those
    # rows over the connection. A short advance proves cursor exhaustion.
    # An early advance may have to build a join before producing a row.
    # Preserve the remaining aggregate budget until ordinary batch limits
    # can finish the same work. Every advance still respects the caller.
    remaining_aggregate_ms = budget.aggregate_deadline - System.monotonic_time(:millisecond)

    preferred_limit =
      min(budget.statement_ceiling, max(@batch_statement_ms, remaining_aggregate_ms))

    preferred_limit = startup_statement_limit(budget, total, preferred_limit)

    with {:ok, limit} <- batch_window(budget.deadline, preferred_limit),
         :ok <- set_batch_timeout(limit, current_limit),
         :ok <- reserve_batch_window(budget.deadline, limit),
         {:ok, %Result{command: :move, num_rows: rows}} <-
           Repo.query("MOVE FORWARD #{@batch_rows} FROM outbox_count_cursor", [], @batch_options) do
      case rows do
        @batch_rows -> count_batches(budget, limit, total + rows)
        rows when is_integer(rows) and rows >= 0 and rows < @batch_rows -> {:ok, total + rows}
      end
    end
  end

  defp startup_statement_limit(budget, @batch_rows, preferred_limit) do
    # The second half can use time left in the transaction even when the
    # first half used the original aggregate window. Keep the caller's
    # ceiling and admit the extension only when it leaves cleanup time.
    limit = min(budget.statement_ceiling, @startup_second_statement_ms)

    if limit > preferred_limit and reserve_batch_window(budget.deadline, limit) == :ok,
      do: limit,
      else: preferred_limit
  end

  defp startup_statement_limit(_budget, _total, preferred_limit), do: preferred_limit

  defp batch_window(deadline, preferred_limit) do
    case reserve_batch_window(deadline, preferred_limit) do
      :ok ->
        {:ok, preferred_limit}

      {:error, :budget_exhausted} ->
        remaining_ms = deadline - System.monotonic_time(:millisecond)
        available_ms = remaining_ms - @batch_cleanup_ms - @tail_setup_ms
        limit = min(available_ms, min(preferred_limit, @tail_statement_ms))
        floor = min(preferred_limit, @minimum_tail_statement_ms)

        if limit >= floor, do: {:ok, limit}, else: {:error, :budget_exhausted}
    end
  end

  defp set_batch_timeout(limit, limit), do: :ok

  defp set_batch_timeout(limit, _current) do
    case Repo.query(
           "SELECT set_config('statement_timeout', $1, true)",
           [Integer.to_string(limit)],
           @batch_options
         ) do
      {:ok, _} -> :ok
      {:error, _} = error -> error
    end
  end

  defp reserve_batch_window(deadline, limit) do
    # Admit an advance only if its complete SQL budget and cleanup fit.
    # When the window is shorter, batch_window/2 selects a shorter timeout.
    if deadline - System.monotonic_time(:millisecond) >= limit + @batch_cleanup_ms,
      do: :ok,
      else: {:error, :budget_exhausted}
  end

  defp set_timeout(timeout_ms) do
    Repo.query!("SELECT set_config('statement_timeout', $1, true)", [
      Integer.to_string(timeout_ms)
    ])
  end
end

# end of outbox_count_query.ex
