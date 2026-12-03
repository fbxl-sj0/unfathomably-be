# Project: Unfathomably BE
# File: concurrent_index_session_test.exs
# Purpose: Protect long concurrent migrations and interrupted-index recovery.
# Responsibilities: Exercise real migration callbacks against a bounded catalog double.
# This file does not issue production SQL, create posts or wait for long timeouts.

for file <- ~w[
  20261003173000_add_post_archive_approval_lookup_index.exs
  20261004010000_add_media_reference_uri_indexes.exs
  20261004020000_add_workflow_media_reference_indexes.exs
] do
  Code.require_file(Path.expand("../../../priv/repo/migrations/" <> file, __DIR__))
end

defmodule Pleroma.Repo.ConcurrentIndexSessionTest do
  use ExUnit.Case, async: false

  alias Ecto.Adapters.SQL
  alias Ecto.Migration.Runner
  alias Pleroma.Repo.Migrations.AddMediaReferenceUriIndexes
  alias Pleroma.Repo.Migrations.AddPostArchiveApprovalLookupIndex
  alias Pleroma.Repo.Migrations.AddWorkflowMediaReferenceIndexes

  import Mock

  # ---------------------------------------------------------------------------
  # Catalog double and connection deadline contract
  # ---------------------------------------------------------------------------

  defmodule Catalog do
    @key {__MODULE__, :state}
    @definitions %{
      "objects_media_reference_uris_v1_idx" =>
        {"gin", "unfathomably_media_reference_uris_v1(data)", nil},
      "users_media_reference_uris_v1_idx" =>
        {"gin", "unfathomably_profile_media_reference_uris_v1(avatar, banner, background)", nil},
      "scheduled_media_reference_uris_v1_idx" =>
        {"gin", "unfathomably_media_reference_uris_v1(params)", nil},
      "scheduled_upload_id_reference_idx" => {"gin", "params", nil},
      "book_shelf_media_reference_uris_v1_idx" =>
        {"gin", "unfathomably_media_reference_uris_v1(presentation)", nil},
      "book_shelf_media_uri_reference_idx" => {"btree", "book_uri", nil},
      "report_media_reference_uris_v1_idx" =>
        {"gin", "unfathomably_media_reference_uris_v1(data)",
         "((data ->> 'type'::text) = 'Flag'::text)"},
      "post_archive_imports_approved_by_id_index" => {"btree", "approved_by_id", nil}
    }

    def reset(indexes \\ %{}, fail \\ nil) do
      Process.put(@key, %{indexes: indexes, fail: fail, calls: [], deadline: nil})
    end

    def calls, do: Enum.reverse(Process.get(@key).calls)

    def checkout(callback, options \\ []) do
      # DBConnection's inherited ownership timer starts here, not at query!.
      # Simulate its documented bound without a sixty-second wall-clock test.
      update(fn state ->
        %{
          state
          | deadline: Keyword.get(options, :timeout, 60_000),
            calls: [{:checkout, options} | state.calls]
        }
      end)

      callback.()
    end

    def query!(statement, params \\ [], options \\ []) do
      statement = String.trim(statement)

      update(fn state ->
        %{state | calls: [{:query, statement, params, options} | state.calls]}
      end)

      cond do
        String.contains?(statement, "current_setting") ->
          %{rows: [["0", "0"]]}

        String.starts_with?(statement, "CREATE INDEX") ->
          if Process.get(@key).deadline < Keyword.fetch!(options, :timeout) do
            raise "connection checkout expires before its DDL query"
          end

          [_, name] =
            Regex.run(
              ~r/CREATE INDEX CONCURRENTLY (?:IF NOT EXISTS )?"?([a-zA-Z0-9_]+)/,
              statement
            )

          if Process.get(@key).fail == name, do: raise("simulated index build failure")
          update(fn state -> put_in(state, [:indexes, name], {true, true}) end)
          %{rows: []}

        String.starts_with?(statement, "DROP INDEX") ->
          [_, name] =
            Regex.run(
              ~r/DROP INDEX CONCURRENTLY (?:IF EXISTS )?"?public"?[.]"?([a-zA-Z0-9_]+)/,
              statement
            )

          update(fn state -> %{state | indexes: Map.delete(state.indexes, name)} end)
          %{rows: []}

        String.contains?(statement, "FROM pg_class AS name") ->
          [_schema, name, _table] = params
          %{rows: catalog_rows(name, statement)}

        String.contains?(statement, "FROM pg_index i") ->
          [name, _table] = params
          %{rows: catalog_rows(String.replace_prefix(name, "public.", ""), statement)}

        String.contains?(statement, "FROM pg_proc") or
          String.starts_with?(statement, "CREATE FUNCTION") or
          String.contains?(statement, "set_config") or
            String.contains?(statement, "pg_advisory_") ->
          %{rows: []}

        true ->
          raise "Unhandled migration catalog query: #{statement}"
      end
    end

    defp catalog_rows(name, statement) do
      case Map.get(Process.get(@key).indexes, name) do
        nil ->
          []

        {usable, correct} ->
          {method, expression, predicate} = Map.fetch!(@definitions, name)
          opclass = if method == "gin", do: "jsonb_path_ops", else: "text_ops"

          cond do
            String.contains?(statement, "FROM pg_class AS name") ->
              [[usable, correct]]

            String.contains?(statement, "pg_get_indexdef") ->
              [[usable, correct, method, 1, expression, predicate, true, opclass]]

            true ->
              [[usable, correct, method, 1, expression, opclass, true, true]]
          end
      end
    end

    defp update(callback), do: Process.put(@key, callback.(Process.get(@key)))
  end

  defp run_migration(module) do
    with_mocks [
      {Runner, [:passthrough],
       [
         repo: fn -> Catalog end,
         migrator_direction: fn -> :up end,
         prefix: fn -> nil end,
         execute: fn callback -> callback.() end,
         flush: fn -> :ok end
       ]},
      {SQL, [:passthrough],
       [
         query!: fn repo, statement, params, options ->
           if repo == Catalog,
             do: Catalog.query!(statement, params, options),
             else: :meck.passthrough([repo, statement, params, options])
         end
       ]}
    ] do
      module.up()
    end
  end

  defp ddl_calls do
    Enum.filter(Catalog.calls(), fn
      {:query, statement, _, _} ->
        String.starts_with?(statement, "CREATE INDEX") or
          String.starts_with?(statement, "DROP INDEX")

      _ ->
        false
    end)
  end

  # ---------------------------------------------------------------------------
  # Timeout, identity, recovery and cleanup regressions
  # ---------------------------------------------------------------------------

  for module <- [
        AddMediaReferenceUriIndexes,
        AddWorkflowMediaReferenceIndexes,
        AddPostArchiveApprovalLookupIndex
      ] do
    test "#{inspect(module)} gives the checkout its own DDL budget" do
      Catalog.reset()
      run_migration(unquote(module))
      assert ddl_calls() != []

      assert Enum.all?(Catalog.calls(), fn
               {:checkout, options} -> Keyword.fetch!(options, :timeout) > 60_000
               _ -> true
             end)
    end
  end

  for {module, name, error} <- [
        {AddMediaReferenceUriIndexes, "objects_media_reference_uris_v1_idx", RuntimeError},
        {AddWorkflowMediaReferenceIndexes, "scheduled_media_reference_uris_v1_idx", RuntimeError},
        {AddPostArchiveApprovalLookupIndex, "post_archive_imports_approved_by_id_index",
         Ecto.MigrationError}
      ] do
    test "#{inspect(module)} repairs only an invalid index with the correct identity" do
      Catalog.reset(%{unquote(name) => {false, true}})
      run_migration(unquote(module))

      assert Enum.any?(ddl_calls(), fn {:query, statement, _, _} ->
               String.starts_with?(statement, "DROP INDEX") and
                 String.contains?(statement, unquote(name))
             end)
    end

    test "#{inspect(module)} refuses a wrong existing definition" do
      Catalog.reset(%{unquote(name) => {false, false}})
      assert_raise unquote(error), fn -> run_migration(unquote(module)) end
      assert ddl_calls() == []
    end

    test "#{inspect(module)} keeps an already valid index" do
      Catalog.reset(%{unquote(name) => {true, true}})
      run_migration(unquote(module))

      refute Enum.any?(ddl_calls(), fn {:query, statement, _, _} ->
               String.contains?(statement, unquote(name))
             end)
    end

    test "#{inspect(module)} restores settings after DDL failure" do
      Catalog.reset(%{}, unquote(name))

      assert_raise RuntimeError, "simulated index build failure", fn ->
        run_migration(unquote(module))
      end

      assert Enum.any?(Catalog.calls(), fn
               {:query, statement, ["0", "0"], _} -> String.contains?(statement, "set_config")
               _ -> false
             end)
    end
  end
end

# end of concurrent_index_session_test.exs
