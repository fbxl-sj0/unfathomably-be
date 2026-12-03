# Project: Unfathomably backend
# File: delete_legacy_id_sequences_test.exs
# Purpose: Verify removal and restoration of obsolete ID sequence names.
# Responsibilities: exercise migration up/down behavior and ID defaults.
# This test does not cover production migration scheduling or rollout.
defmodule Pleroma.Repo.Migrations.DeleteLegacyIdSequencesTest do
  use Pleroma.DataCase, async: false
  import Pleroma.Tests.Helpers

  alias Pleroma.Repo

  @migration_version 20_261_023_030_000
  @legacy_sequences ~w(activities_id_seq chats_id_seq users_id_seq)
  @legacy_tables ~w(activities chats users)

  setup_all do: require_migration("20261023030000_delete_legacy_id_sequences")

  describe "up/0" do
    test "drops legacy sequences and preserves ID defaults", %{migration: migration} do
      Enum.each(@legacy_sequences, fn sequence ->
        Repo.query!("CREATE SEQUENCE IF NOT EXISTS #{sequence}")
      end)

      defaults_before = id_defaults()

      run_migration(migration, :up)

      refute Enum.any?(@legacy_sequences, &sequence_exists?/1)
      assert id_defaults() == defaults_before
    end

    test "tolerates sequences that are already absent", %{migration: migration} do
      Enum.each(@legacy_sequences, fn sequence ->
        Repo.query!("DROP SEQUENCE IF EXISTS #{sequence}")
      end)

      run_migration(migration, :up)

      refute Enum.any?(@legacy_sequences, &sequence_exists?/1)
    end
  end

  describe "down/0" do
    test "recreates the legacy sequence names", %{migration: migration} do
      Enum.each(@legacy_sequences, fn sequence ->
        Repo.query!("DROP SEQUENCE IF EXISTS #{sequence}")
      end)

      run_migration(migration, :down)

      assert Enum.all?(@legacy_sequences, &sequence_exists?/1)
    end
  end

  defp sequence_exists?(sequence) do
    [[exists?]] = Repo.query!("SELECT to_regclass($1) IS NOT NULL", [sequence]).rows
    exists?
  end

  defp run_migration(migration, operation) do
    Ecto.Migration.Runner.run(
      Repo,
      Repo.config(),
      @migration_version,
      migration,
      :forward,
      operation,
      operation,
      log: false
    )
  end

  defp id_defaults do
    Repo.query!(
      """
      SELECT table_name, column_default
      FROM information_schema.columns
      WHERE table_schema = current_schema()
        AND table_name = ANY($1::text[])
        AND column_name = 'id'
      ORDER BY table_name
      """,
      [@legacy_tables]
    ).rows
  end
end

# end of delete_legacy_id_sequences_test.exs
