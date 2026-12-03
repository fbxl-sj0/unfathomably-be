# Unfathomably database maintenance
# File: 20261010120000_remove_redundant_data_migration_failed_id_index.exs
# Purpose: Remove the historical unique index duplicated by the composite primary key.
# Responsibilities: Verify catalog equivalence and preserve primary-key/data ownership.
# Does not prune failed records, rewrite historical migrations or remove custom indexes.

defmodule Pleroma.Repo.Migrations.RemoveRedundantDataMigrationFailedIdIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  @index :data_migration_failed_ids_data_migration_id_record_id_index

  # Compare the complete index metadata, not just column names. JSON catalog
  # rows also include newer PostgreSQL fields without requiring those fields
  # on the PostgreSQL 11 baseline. The primary-key bit and object identity are
  # deliberately different; indcheckxmin is transient rather than semantics.
  @duplicate_check """
  SELECT
    to_regclass('public.data_migration_failed_ids_data_migration_id_record_id_index')
      IS NOT NULL,
    EXISTS (
      SELECT 1
      FROM pg_index AS duplicate
      JOIN pg_index AS keeper ON keeper.indrelid = duplicate.indrelid
      JOIN pg_class AS duplicate_class ON duplicate_class.oid = duplicate.indexrelid
      JOIN pg_class AS keeper_class ON keeper_class.oid = keeper.indexrelid
      WHERE duplicate.indexrelid =
        to_regclass('public.data_migration_failed_ids_data_migration_id_record_id_index')
        AND duplicate.indrelid = to_regclass('public.data_migration_failed_ids')
        AND duplicate.indisunique AND duplicate.indisvalid AND duplicate.indisready
        AND NOT duplicate.indisprimary AND NOT duplicate.indisreplident
        AND keeper.indisprimary AND keeper.indisunique
        AND keeper.indisvalid AND keeper.indisready
        AND duplicate_class.relam = keeper_class.relam
        AND duplicate_class.reltablespace = keeper_class.reltablespace
        AND duplicate_class.reloptions IS NOT DISTINCT FROM keeper_class.reloptions
        AND NOT EXISTS (
          SELECT 1 FROM pg_constraint
          WHERE conindid = duplicate.indexrelid
        )
        AND (to_jsonb(duplicate) - 'indexrelid' - 'indisprimary' - 'indcheckxmin') =
            (to_jsonb(keeper) - 'indexrelid' - 'indisprimary' - 'indcheckxmin')
    )
  """

  def up do
    # Concurrent DDL must run outside Ecto's migration transaction. Rolling
    # deployments serialize migrations, and checkout pins the catalog check
    # and DDL to one connection without changing pooled session settings.
    execute(fn ->
      repo().checkout(fn ->
        case repo().query!(@duplicate_check, [], timeout: 5_000).rows do
          [[false, _]] ->
            :ok

          [[true, true]] ->
            repo().query!(
              "DROP INDEX CONCURRENTLY IF EXISTS public." <> Atom.to_string(@index),
              [],
              timeout: 120_000
            )

          [[true, false]] ->
            raise Ecto.MigrationError,
                  "Refusing to remove a customized or constraint-owned failed-record index"
        end
      end)
    end)
  end

  def down do
    create_if_not_exists(
      unique_index(:data_migration_failed_ids, [:data_migration_id, :record_id],
        name: @index,
        prefix: "public",
        concurrently: true
      )
    )
  end
end

# end of 20261010120000_remove_redundant_data_migration_failed_id_index.exs
