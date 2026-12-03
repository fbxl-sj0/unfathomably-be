# Project: Unfathomably backend search
# File: 20261123190000_ensure_content_search_gin_index.exs
# Purpose: Index the live English content expression used by field-scoped search.
# Responsibilities:
#   - preserve the legacy GIN index when it already covers the expression
#   - add the expression index alongside RUM without blocking ordinary writes
# Stored vectors and search ranking are owned by the search backend.

defmodule Pleroma.Repo.Migrations.EnsureContentSearchGinIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true
  @index_name "objects_content_fts"

  def up do
    indexes = content_indexes()

    case List.keyfind(indexes, @index_name, 0) do
      {@index_name, false, true} ->
        # An interrupted concurrent build can leave a same-name invalid index.
        # Only discard it after verifying its table, method and expression.
        drop_content_index()
        create_content_index()

      {@index_name, _, false} ->
        raise "objects_content_fts exists with an unexpected definition"

      _ ->
        unless Enum.any?(indexes, fn {_, ready?, equivalent?} -> ready? and equivalent? end) do
          create_content_index()
        end
    end
  end

  def down do
    case List.keyfind(content_indexes(), @index_name, 0) do
      {@index_name, _, true} -> drop_content_index()
      _ -> :ok
    end
  end

  defp content_indexes do
    %{rows: rows} =
      repo().query!("""
      SELECT idx.relname,
             index_info.indisvalid AND index_info.indisready,
             COALESCE(
               method.amname = 'gin' AND index_info.indnatts = 1
               AND index_info.indpred IS NULL AND opclass.opcname = 'tsvector_ops'
               AND pg_get_expr(index_info.indexprs, index_info.indrelid) =
                 'to_tsvector(''english''::regconfig, (data ->> ''content''::text))',
               false
             )
      FROM pg_index AS index_info
      JOIN pg_class AS idx ON idx.oid = index_info.indexrelid
      JOIN pg_am AS method ON method.oid = idx.relam
      JOIN pg_opclass AS opclass ON opclass.oid = index_info.indclass[0]
      WHERE index_info.indrelid = 'objects'::regclass
      """)

    Enum.map(rows, fn [name, ready?, equivalent?] -> {name, ready?, equivalent?} end)
  end

  defp create_content_index do
    execute("""
    CREATE INDEX CONCURRENTLY objects_content_fts
    ON objects USING GIN (to_tsvector('english', data->>'content'))
    """)
  end

  defp drop_content_index, do: execute("DROP INDEX CONCURRENTLY objects_content_fts")
end

# end of 20261123190000_ensure_content_search_gin_index.exs
