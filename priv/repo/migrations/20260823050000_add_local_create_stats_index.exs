# Unfathomably BE
#
# File: 20260823050000_add_local_create_stats_index.exs
#
# Purpose:
#   Keep compatibility site statistics from reading every local activity heap
#   page when only local Create activities are relevant.
#
# Responsibilities:
#   Add a compact partial expression index for the activity values consumed by
#   the cached local post, comment, and active-author aggregate.
#
# This file intentionally does not change activity data or statistics values.

defmodule Pleroma.Repo.Migrations.AddLocalCreateStatsIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS activities_local_create_stats_index
    ON activities (
      (data->>'actor'),
      inserted_at,
      associated_object_id(data),
      (data #>> '{object,inReplyTo}')
    )
    WHERE local = true
      AND data->>'type' = 'Create'
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS activities_local_create_stats_index")
  end
end

# end of 20260823050000_add_local_create_stats_index.exs
