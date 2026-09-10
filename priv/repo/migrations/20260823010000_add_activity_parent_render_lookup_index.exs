# Unfathomably BE
# ----------------
#
# File: 20260823010000_add_activity_parent_render_lookup_index.exs
#
# Purpose:
#   Bound parent-activity lookups while rendering Announce statuses.
#
# Responsibilities:
#   - index Create and Update activities by their referenced object
#   - keep the index limited to the two parent-render fallback types
#   - build without blocking live activity writes
#
# This migration intentionally does NOT replace the general activity-object
# reference index used by federation and moderation operations.

defmodule Pleroma.Repo.Migrations.AddActivityParentRenderLookupIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS activities_parent_render_lookup_index
    ON activities (associated_object_id(data), (data->>'type'), inserted_at DESC)
    WHERE associated_object_id(data) IS NOT NULL
      AND data->>'type' IN ('Create', 'Update')
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS activities_parent_render_lookup_index")
  end
end

# end of 20260823010000_add_activity_parent_render_lookup_index.exs
