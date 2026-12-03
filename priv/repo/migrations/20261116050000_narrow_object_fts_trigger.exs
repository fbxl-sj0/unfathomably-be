# Unfathomably BE
# File: 20261116050000_narrow_object_fts_trigger.exs
# Purpose: Avoid rebuilding RUM search vectors when maintenance updates timestamps.
# Responsibilities: Narrow the stock optional trigger while keeping its function.
# This migration does not rewrite objects or alter the search index.

defmodule Pleroma.Repo.Migrations.NarrowObjectFtsTrigger do
  use Ecto.Migration

  def up, do: change_trigger("INSERT OR UPDATE", "INSERT OR UPDATE OF data, fts_content")

  def down, do: change_trigger("INSERT OR UPDATE OF data, fts_content", "INSERT OR UPDATE")

  defp change_trigger(previous, replacement) do
    # Installations without RUM have no trigger to change. Leave custom,
    # disabled, and replication-only triggers with their existing owners.
    execute("""
    DO $migration$
    BEGIN
      IF EXISTS (
        SELECT 1
        FROM pg_trigger
        WHERE tgrelid = to_regclass('objects')
          AND tgname = 'tsvectorupdate'
          AND tgfoid = to_regprocedure('objects_fts_update()')
          AND tgenabled = 'O'
          AND NOT tgisinternal
          AND tgqual IS NULL
          AND tgnargs = 0
          AND strpos(pg_get_triggerdef(oid), ' BEFORE #{previous} ON ') > 0
      ) THEN
        DROP TRIGGER tsvectorupdate ON objects;
        CREATE TRIGGER tsvectorupdate BEFORE #{replacement} ON objects
          FOR EACH ROW EXECUTE FUNCTION objects_fts_update();
      END IF;
    END;
    $migration$;
    """)
  end
end

# end of 20261116050000_narrow_object_fts_trigger.exs
