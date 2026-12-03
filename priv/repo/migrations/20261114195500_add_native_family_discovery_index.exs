# Project: Unfathomably BE native discovery
# File: 20261114195500_add_native_family_discovery_index.exs
# Purpose: Index discoverable objects by typed family and recency.
# Responsibilities: Build concurrently and verify the index on every retry.
# This file leaves feed eligibility, visibility, and object data intact.

defmodule Pleroma.Repo.Migrations.AddNativeFamilyDiscoveryIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true
  @index "objects_native_discoverable_family_recent_index"
  @definition """
  CREATE INDEX CONCURRENTLY #{@index}
  ON public.objects (unfathomably_native_family_v2(data), id DESC)
  WHERE unfathomably_native_discoverable_v2(data)
  """

  def up do
    execute(fn ->
      case index_state() do
        :invalid -> drop_index()
        _ -> :ok
      end
    end)

    # Ecto executes concurrent DDL without its normal 15-second query limit.
    # This build scans the existing objects table even when few rows qualify.
    execute(
      String.replace(@definition, "INDEX CONCURRENTLY ", "INDEX CONCURRENTLY IF NOT EXISTS ")
    )

    execute(fn ->
      unless index_state() == :valid do
        raise Ecto.MigrationError, "Native discovery family index did not become usable"
      end
    end)
  end

  def down do
    execute(fn ->
      if index_state() != :missing, do: drop_index()
    end)
  end

  defp index_state do
    result =
      repo().query!(
        """
        SELECT indisvalid AND indisready AND indislive, pg_get_indexdef(indexrelid)
        FROM pg_index WHERE indexrelid = to_regclass($1)
        """,
        ["public.#{@index}"]
      )

    case result.rows do
      [] ->
        :missing

      [[usable, existing]] ->
        if normalize_definition(existing) != normalize_definition(@definition) do
          raise Ecto.MigrationError, "Unexpected definition for native discovery family index"
        end

        if usable, do: :valid, else: :invalid
    end
  end

  defp normalize_definition(definition) do
    definition
    |> String.replace(" CONCURRENTLY ", " ")
    |> String.replace(" USING btree ", " ")
    |> String.replace(~r/[\s()]/u, "")
  end

  defp drop_index do
    # Concurrent index cleanup may wait for readers of an interrupted build.
    repo().query!("DROP INDEX CONCURRENTLY public.#{@index}", [], timeout: :infinity)
  end
end

# end of 20261114195500_add_native_family_discovery_index.exs
