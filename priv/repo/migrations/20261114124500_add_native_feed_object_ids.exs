# Project: Unfathomably native discovery
# File: 20261114124500_add_native_feed_object_ids.exs
# Purpose: Keep a compact, current lookup of eligible native object IDs.
# Responsibilities: Maintain the lookup in the object transaction and seed it
# from the existing partial native-family index.
# Does not change activity audiences, feed ordering, or stored object bodies.

defmodule Pleroma.Repo.Migrations.AddNativeFeedObjectIds do
  use Ecto.Migration

  # The trigger must be visible on its own before seeding. Keeping the
  # backfill in that DDL transaction would hold a write-blocking table lock.
  @disable_ddl_transaction true
  @batch_size 512

  def up do
    execute("""
    CREATE TABLE IF NOT EXISTS native_feed_object_ids (
      object_id bigint PRIMARY KEY REFERENCES objects(id) ON DELETE CASCADE ON UPDATE CASCADE,
      family text NOT NULL,
      ap_id text NOT NULL
    )
    """)

    execute("""
    CREATE INDEX IF NOT EXISTS native_feed_object_ids_family_index
      ON native_feed_object_ids (family)
    """)

    execute("""
    CREATE OR REPLACE FUNCTION sync_native_feed_object_id()
    RETURNS trigger AS $function$
    DECLARE
      native_family text;
      object_ap_id text;
    BEGIN
      IF TG_OP = 'UPDATE' THEN
        IF NEW.data IS NOT DISTINCT FROM OLD.data THEN
          RETURN NEW;
        END IF;
      END IF;

      IF unfathomably_native_discoverable_v2(NEW.data)
         AND unfathomably_native_feed_eligible_v2(NEW.data) THEN
        native_family := unfathomably_native_family_v2(NEW.data);
        object_ap_id := NEW.data->>'id';
      END IF;

      IF native_family IS NOT NULL AND object_ap_id IS NOT NULL THEN
        INSERT INTO native_feed_object_ids (object_id, family, ap_id)
        VALUES (NEW.id, native_family, object_ap_id)
        ON CONFLICT (object_id) DO UPDATE
          SET family = EXCLUDED.family, ap_id = EXCLUDED.ap_id
          WHERE (native_feed_object_ids.family, native_feed_object_ids.ap_id)
            IS DISTINCT FROM (EXCLUDED.family, EXCLUDED.ap_id);
      ELSIF TG_OP = 'UPDATE' THEN
        DELETE FROM native_feed_object_ids WHERE object_id = NEW.id;
      END IF;

      RETURN NEW;
    END;
    $function$ LANGUAGE plpgsql
    """)

    execute("""
    CREATE OR REPLACE TRIGGER sync_native_feed_object_id
    AFTER INSERT OR UPDATE OF data ON objects
    FOR EACH ROW EXECUTE FUNCTION sync_native_feed_object_id()
    """)

    flush()
    backfill()
  end

  def down do
    execute("DROP TRIGGER IF EXISTS sync_native_feed_object_id ON objects")
    execute("DROP FUNCTION IF EXISTS sync_native_feed_object_id()")
    execute("DROP TABLE IF EXISTS native_feed_object_ids")
  end

  defp backfill do
    %{rows: rows} =
      repo().query!(
        """
        SELECT id
        FROM objects
        WHERE unfathomably_native_discoverable_v2(data)
          AND unfathomably_native_feed_eligible_v2(data)
        ORDER BY id DESC
        """,
        [],
        timeout: 120_000
      )

    rows
    |> Stream.map(fn [id] -> id end)
    |> Stream.chunk_every(@batch_size)
    |> Enum.each(&backfill_batch/1)
  end

  defp backfill_batch(ids) do
    # Lock each batch in ascending ID order and derive values after locking.
    # A concurrent edit or delete either wins before this read or runs its
    # trigger after the batch commits. Repeating the migration is harmless.
    repo().query!(
      """
      WITH current_objects AS MATERIALIZED (
        SELECT id, data
        FROM objects
        WHERE id = ANY($1::bigint[])
          AND unfathomably_native_discoverable_v2(data)
          AND unfathomably_native_feed_eligible_v2(data)
        ORDER BY id
        FOR UPDATE
      ), native_ids AS MATERIALIZED (
        SELECT id, unfathomably_native_family_v2(data) AS family, data->>'id' AS ap_id
        FROM current_objects
      )
      INSERT INTO native_feed_object_ids (object_id, family, ap_id)
      SELECT id, family, ap_id FROM native_ids
      WHERE family IS NOT NULL AND ap_id IS NOT NULL
      ON CONFLICT (object_id) DO NOTHING
      """,
      [ids],
      timeout: 30_000
    )
  end
end

# end of 20261114124500_add_native_feed_object_ids.exs
