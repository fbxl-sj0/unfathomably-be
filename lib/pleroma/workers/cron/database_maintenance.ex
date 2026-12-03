# Unfathomably backend database maintenance
#
# File: database_maintenance.ex
#
# Yield destructive janitor batches to external table rewrites. This module
# inspects PostgreSQL catalogs only; it never stops sessions, removes repack
# artifacts, changes retention eligibility, or starts maintenance.

defmodule Pleroma.Workers.Cron.DatabaseMaintenance do
  @moduledoc """
  Detects external repacking before database-heavy cleanup starts.

  An idle pg_repack connection can own a live rewrite while another connection
  builds its indexes. A leftover repack trigger also continues copying writes
  after its client has died. Neither condition is a safe time to add janitor
  churn. Operators must investigate abandoned triggers rather than having an
  application worker guess whether it can destroy another tool's work.
  """

  alias Pleroma.Repo

  require Logger

  # Catalog inspection must not itself occupy the pool for a cleanup timeout.
  @query_timeout 5_000
  @maintenance_query """
  SELECT reason, target FROM (
    SELECT 'session' AS reason, application_name AS target
    FROM pg_catalog.pg_stat_activity
    WHERE datname = current_database()
      AND application_name = 'pg_repack'
      AND pid <> pg_backend_pid()
    UNION ALL
    SELECT 'trigger' AS reason,
           quote_ident(n.nspname) || '.' || quote_ident(c.relname) AS target
    FROM pg_catalog.pg_trigger AS t
    JOIN pg_catalog.pg_proc AS p ON p.oid = t.tgfoid
    JOIN pg_catalog.pg_namespace AS pn ON pn.oid = p.pronamespace
    JOIN pg_catalog.pg_class AS c ON c.oid = t.tgrelid
    JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
    WHERE NOT t.tgisinternal AND t.tgenabled <> 'D'
      AND pn.nspname = 'repack' AND p.proname = 'repack_trigger'
  ) AS maintenance
  LIMIT 5
  """

  @spec ready?() :: boolean()
  def ready? do
    case Repo.query(@maintenance_query, [], timeout: @query_timeout) do
      {:ok, %{rows: []}} ->
        true

      {:ok, %{rows: rows}} ->
        Logger.warning(
          "Database cleanup deferred for pg_repack: #{inspect(rows, limit: 15, printable_limit: 512)}; " <>
            "check maintenance sessions and abandoned triggers"
        )

        false

      {:error, reason} ->
        unavailable(reason)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] -> unavailable(error)
  end

  defp unavailable(reason) do
    Logger.warning(
      "Database cleanup deferred: maintenance state unavailable: " <>
        inspect(reason, limit: 5, printable_limit: 256)
    )

    false
  end
end

# end of database_maintenance.ex
