# Unfathomably remote-profile retention
# File: 20261005190000_add_object_authority_reference_index.exs
# Purpose: Keep actor/resource retention checks off full JSON payload scans.
# Responsibilities: Index four authority fields of live objects concurrently.
# This migration does not index media bytes or alter object visibility.

defmodule Pleroma.Repo.Migrations.AddObjectAuthorityReferenceIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS objects_authority_reference_index
    ON objects USING gin ((
      '[]'::jsonb
      || COALESCE(data->'actor', '[]'::jsonb)
      || COALESCE(data->'attributedTo', '[]'::jsonb)
      || COALESCE(data->'owner', '[]'::jsonb)
      || COALESCE(data->'audience', '[]'::jsonb)
    ) jsonb_path_ops)
    WHERE (data->>'type') IS DISTINCT FROM 'Tombstone'
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS objects_authority_reference_index")
  end
end

# end of 20261005190000_add_object_authority_reference_index.exs
