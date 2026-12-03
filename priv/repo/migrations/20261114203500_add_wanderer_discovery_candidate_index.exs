# Project: Unfathomably BE native discovery
# File: 20261114203500_add_wanderer_discovery_candidate_index.exs
# Purpose: Index locally received Wanderer trails and lists by object reference.
# Responsibilities: Build concurrently and verify the index on every retry.
# The query still decides which audience can see each indexed object.

defmodule Pleroma.Repo.Migrations.AddWandererDiscoveryCandidateIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true
  @index "objects_wanderer_discovery_candidate_index"
  @definition """
  CREATE INDEX CONCURRENTLY #{@index}
  ON public.objects ((data->>'id'))
  WHERE data->>'type' = 'Note'
    AND (data->'indexable') IS DISTINCT FROM 'false'::jsonb
    AND (data->'discoverable') IS DISTINCT FROM 'false'::jsonb
    AND (
      data->>'id' ~ '/api/v1/list/[^/]+$' OR (
        data->>'id' ~ '/api/v1/trail/[^/]+$' AND (
          position('application/xml+gpx' in coalesce((data->'attachment')::text, '')) > 0 OR
          position('application/gpx+xml' in coalesce((data->'attachment')::text, '')) > 0 OR
          data->'location'->>'type' = 'Place' OR
          position('"name": "distance"' in coalesce((data->'tag')::text, '')) > 0
        )
      )
    )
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
        raise Ecto.MigrationError, "Wanderer discovery index did not become usable"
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
          raise Ecto.MigrationError, "Unexpected definition for Wanderer discovery index"
        end

        if usable, do: :valid, else: :invalid
    end
  end

  defp normalize_definition(definition) do
    ~r/('(?:''|[^'])*')/
    |> Regex.split(definition, include_captures: true)
    |> Enum.map_join(fn part ->
      if String.starts_with?(part, "'") do
        part
      else
        part
        |> String.replace(" CONCURRENTLY ", " ")
        |> String.replace(" USING btree ", " ")
        |> String.replace("::text", "")
        |> String.downcase()
        |> String.replace(~r/[\s()]/u, "")
      end
    end)
  end

  defp drop_index do
    # Concurrent index cleanup may wait for readers of an interrupted build.
    repo().query!("DROP INDEX CONCURRENTLY public.#{@index}", [], timeout: :infinity)
  end
end

# end of 20261114203500_add_wanderer_discovery_candidate_index.exs
