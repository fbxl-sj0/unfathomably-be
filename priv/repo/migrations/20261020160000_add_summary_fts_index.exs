# Project: Unfathomably backend search
# File: 20261020160000_add_summary_fts_index.exs
# Purpose: Add an index for summary text in the default English search path.
# Responsibilities:
#   - index non-empty object summaries without blocking normal table writes
# This file intentionally does not contain:
#   - changes to stored ActivityPub objects or other search indexes

defmodule Pleroma.Repo.Migrations.AddSummaryFtsIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS objects_summary_fts
    ON objects
    USING GIN (to_tsvector('english', data->>'summary'))
    WHERE COALESCE(data->>'summary', '') <> ''
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS objects_summary_fts")
  end
end

# end of 20261020160000_add_summary_fts_index.exs
