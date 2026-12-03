# Unfathomably database maintenance regression
# File: redundant_data_migration_index_test.exs
# Purpose: Exercise real concurrent migration up/down against the private test database.
# Responsibilities: Preserve records/primary keys and reject customized index definitions.
# Does not use production configuration, prune records or send federation activities.

defmodule Pleroma.Repo.RedundantDataMigrationIndexTest do
  use ExUnit.Case, async: false

  alias Ecto.Migrator
  alias Pleroma.DataMigration
  alias Pleroma.Repo
  alias Pleroma.Repo.Migrations.RemoveRedundantDataMigrationFailedIdIndex, as: Migration

  defmodule MigrationRepo do
    use Ecto.Repo, otp_app: :pleroma, adapter: Ecto.Adapters.Postgres
  end

  @version 20_261_010_120_000
  @index "public.data_migration_failed_ids_data_migration_id_record_id_index"

  setup_all do
    assert Repo.config()[:pool] == Ecto.Adapters.SQL.Sandbox

    # The SQL sandbox wraps connections in transactions, which cannot execute
    # CREATE/DROP INDEX CONCURRENTLY. A separate two-connection test pool uses
    # the same already-isolated database, never a production connection.
    config =
      Repo.config()
      |> Keyword.put(:name, MigrationRepo)
      |> Keyword.put(:pool, DBConnection.ConnectionPool)
      |> Keyword.put(:pool_size, 2)

    start_supervised!({MigrationRepo, config})

    unless Code.ensure_loaded?(Migration) do
      Code.require_file(
        "priv/repo/migrations/20261010120000_remove_redundant_data_migration_failed_id_index.exs"
      )
    end

    :ok
  end

  setup do
    [[applied]] =
      MigrationRepo.query!(
        "SELECT EXISTS (SELECT 1 FROM schema_migrations WHERE version = $1)",
        [@version]
      ).rows

    duplicate_present = index_present?()
    Migrator.down(MigrationRepo, @version, Migration, log: false)

    on_exit(fn ->
      Migrator.down(MigrationRepo, @version, Migration, log: false)
      MigrationRepo.query!("DROP INDEX IF EXISTS " <> @index)

      if applied do
        Migrator.up(MigrationRepo, @version, Migration, log: false)
      end

      if duplicate_present do
        MigrationRepo.query!(
          "CREATE UNIQUE INDEX data_migration_failed_ids_data_migration_id_record_id_index " <>
            "ON public.data_migration_failed_ids (data_migration_id, record_id)"
        )
      end
    end)

    :ok
  end

  test "up and down preserve failed records and the primary-key constraint" do
    name = "redundant-index-test-" <> Integer.to_string(System.unique_integer([:positive]))

    migration =
      %DataMigration{}
      |> DataMigration.changeset(%{name: name})
      |> MigrationRepo.insert!()

    on_exit(fn ->
      MigrationRepo.query!(
        "DELETE FROM data_migration_failed_ids WHERE data_migration_id = $1",
        [migration.id]
      )

      MigrationRepo.delete!(migration)
    end)

    MigrationRepo.query!(
      "INSERT INTO data_migration_failed_ids (data_migration_id, record_id) VALUES ($1, $2)",
      [migration.id, -1]
    )

    primary = primary_key_identity()
    assert index_present?()
    assert :ok == Migrator.up(MigrationRepo, @version, Migration, log: false)
    refute index_present?()
    assert primary_key_identity() == primary

    assert [[-1]] ==
             MigrationRepo.query!(
               "SELECT record_id FROM data_migration_failed_ids WHERE data_migration_id = $1",
               [migration.id]
             ).rows

    assert {:error, %Postgrex.Error{postgres: %{code: :unique_violation}}} =
             MigrationRepo.query(
               "INSERT INTO data_migration_failed_ids (data_migration_id, record_id) " <>
                 "VALUES ($1, $2)",
               [migration.id, -1]
             )

    assert :ok == Migrator.down(MigrationRepo, @version, Migration, log: false)
    assert index_present?()
    assert primary_key_identity() == primary

    assert :ok == Migrator.up(MigrationRepo, @version, Migration, log: false)
    assert :already_up == Migrator.up(MigrationRepo, @version, Migration, log: false)
  end

  test "a customized index is retained and rejects the migration" do
    MigrationRepo.query!("DROP INDEX " <> @index)

    MigrationRepo.query!(
      "CREATE UNIQUE INDEX data_migration_failed_ids_data_migration_id_record_id_index " <>
        "ON public.data_migration_failed_ids (record_id, data_migration_id)"
    )

    definition = MigrationRepo.query!("SELECT pg_get_indexdef(to_regclass($1))", [@index]).rows
    primary = primary_key_identity()

    assert_raise Ecto.MigrationError, ~r/Refusing to remove a customized/, fn ->
      Migrator.up(MigrationRepo, @version, Migration, log: false)
    end

    assert MigrationRepo.query!("SELECT pg_get_indexdef(to_regclass($1))", [@index]).rows ==
             definition

    assert primary_key_identity() == primary
  end

  defp index_present? do
    [[present]] = MigrationRepo.query!("SELECT to_regclass($1) IS NOT NULL", [@index]).rows
    present
  end

  defp primary_key_identity do
    MigrationRepo.query!(
      "SELECT conindid, pg_get_constraintdef(oid) FROM pg_constraint " <>
        "WHERE conrelid = 'public.data_migration_failed_ids'::regclass AND contype = 'p'"
    ).rows
  end
end

# end of redundant_data_migration_index_test.exs
