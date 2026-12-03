# Project: Unfathomably database maintenance
# File: 20261003173000_add_post_archive_approval_lookup_index.exs
# Purpose: Index archive approvers for bounded foreign-key account cleanup.
# Responsibilities: Concurrent index creation, guarded retry and session cleanup.
# This file does not change archive data, account permissions or retention.

defmodule Pleroma.Repo.Migrations.AddPostArchiveApprovalLookupIndex do
  use Ecto.Migration

  alias Ecto.Adapters.SQL

  @disable_ddl_transaction true
  @disable_migration_lock true
  @index "post_archive_imports_approved_by_id_index"
  @table "post_archive_imports"

  # Concurrent DDL can wait for old snapshots. Bound it to five minutes and
  # ordinary lock acquisition to five seconds without changing other sessions.
  @ddl_timeout 300_000
  @query_timeout @ddl_timeout + :timer.seconds(30)
  @checkout_timeout 2 * @ddl_timeout + :timer.minutes(1)

  def up do
    with_index_session(fn repo, schema ->
      case index_state(repo, schema) do
        nil ->
          create_index(repo, schema)

        %{usable: true, correct: true} ->
          :ok

        %{usable: false, correct: true} ->
          # A failed concurrent build can leave an invalid index behind.
          # IF NOT EXISTS alone would falsely mark that retry successful.
          drop_index(repo, schema)
          create_index(repo, schema)

        _ ->
          raise Ecto.MigrationError, "approval lookup index has an unexpected definition"
      end

      unless index_state(repo, schema) == %{usable: true, correct: true} do
        raise Ecto.MigrationError, "approval lookup index did not become usable"
      end
    end)
  end

  def down do
    with_index_session(fn repo, schema ->
      case index_state(repo, schema) do
        nil -> :ok
        %{correct: true} -> drop_index(repo, schema)
        _ -> raise Ecto.MigrationError, "refusing to remove an unrelated approval index"
      end
    end)
  end

  defp with_index_session(operation) do
    repo = repo()
    schema = prefix() || "public"
    lock_name = "pleroma:migration:" <> schema <> ":" <> @index

    # Checkout pins these settings and the session-level advisory lock to one
    # connection. No SQL transaction may surround CREATE INDEX CONCURRENTLY.
    # DBConnection starts its ownership deadline at checkout. A longer query
    # timeout cannot extend it. Allow both an interrupted-index drop and build,
    # while PostgreSQL still bounds each DDL statement independently.
    repo.checkout(
      fn ->
        %{rows: [[lock_timeout, statement_timeout]]} =
          query(
            repo,
            "SELECT current_setting('lock_timeout'), current_setting('statement_timeout')"
          )

        try do
          set_timeouts(repo, "5s", "5min")
          query(repo, "SELECT pg_advisory_lock(hashtextextended($1, 0))", [lock_name])

          try do
            operation.(repo, schema)
          after
            query(repo, "SELECT pg_advisory_unlock(hashtextextended($1, 0))", [lock_name])
          end
        after
          set_timeouts(repo, lock_timeout, statement_timeout)
        end
      end,
      timeout: @checkout_timeout
    )
  end

  defp set_timeouts(repo, lock_timeout, statement_timeout) do
    query(
      repo,
      "SELECT set_config('lock_timeout', $1, false), set_config('statement_timeout', $2, false)",
      [lock_timeout, statement_timeout]
    )
  end

  defp index_state(repo, schema) do
    result =
      query(
        repo,
        """
        SELECT idx.indisvalid AND idx.indisready AND idx.indislive,
               tab.relname = $3 AND tab_ns.nspname = $1
                 AND method.amname = 'btree' AND col.attname = 'approved_by_id'
                 AND idx.indnkeyatts = 1 AND idx.indnatts = 1
                 AND idx.indkey[0] = col.attnum AND idx.indoption[0] = 0
                 AND NOT idx.indisunique AND NOT idx.indisexclusion
                 AND idx.indpred IS NULL AND idx.indexprs IS NULL
        FROM pg_class AS name
        JOIN pg_namespace AS ns ON ns.oid = name.relnamespace
        JOIN pg_index AS idx ON idx.indexrelid = name.oid
        JOIN pg_class AS tab ON tab.oid = idx.indrelid
        JOIN pg_namespace AS tab_ns ON tab_ns.oid = tab.relnamespace
        JOIN pg_am AS method ON method.oid = name.relam
        LEFT JOIN pg_attribute AS col
          ON col.attrelid = tab.oid AND col.attname = 'approved_by_id'
            AND NOT col.attisdropped
        WHERE ns.nspname = $1 AND name.relname = $2
        """,
        [schema, @index, @table]
      )

    case result.rows do
      [] -> nil
      [[usable, correct]] -> %{usable: usable, correct: correct}
    end
  end

  defp create_index(repo, schema) do
    query(
      repo,
      "CREATE INDEX CONCURRENTLY #{identifier(@index)} " <>
        "ON #{identifier(schema)}.#{identifier(@table)} (approved_by_id)"
    )
  end

  defp drop_index(repo, schema) do
    query(repo, "DROP INDEX CONCURRENTLY #{identifier(schema)}.#{identifier(@index)}")
  end

  defp identifier(name), do: "\"" <> String.replace(name, "\"", "\"\"") <> "\""

  defp query(repo, statement, params \\ []) do
    SQL.query!(repo, statement, params, timeout: @query_timeout)
  end
end

# end of 20261003173000_add_post_archive_approval_lookup_index.exs
