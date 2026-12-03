# Project: Unfathomably BE ActivityPub timelines
# File: 20261114213000_add_remote_create_timeline_index.exs
# Purpose: Index remote Create activities by actor host and page cursor.
# Responsibilities: Build concurrently and verify the index before using it.
# Timeline visibility and viewer filters remain in the activity query.

defmodule Pleroma.Repo.Migrations.AddRemoteCreateTimelineIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true
  @index "activities_actor_host_create_page_index"
  @definition """
  CREATE INDEX CONCURRENTLY #{@index}
  ON public.activities (ap_id_host(actor), id DESC NULLS LAST)
  WHERE data->>'type' = 'Create'
  """

  def up do
    execute(fn ->
      case index_state() do
        :invalid -> drop_index()
        _ -> :ok
      end
    end)

    # Ecto executes concurrent DDL without its normal 15-second query limit.
    # This build scans the existing activities table while traffic continues.
    execute(
      String.replace(@definition, "INDEX CONCURRENTLY ", "INDEX CONCURRENTLY IF NOT EXISTS ")
    )

    execute(fn ->
      unless index_state() == :valid do
        raise Ecto.MigrationError, "Remote Create timeline index did not become usable"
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
          raise Ecto.MigrationError, "Unexpected definition for Remote Create timeline index"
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

# end of 20261114213000_add_remote_create_timeline_index.exs
