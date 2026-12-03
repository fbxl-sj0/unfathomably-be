# Project: Unfathomably backend
# File: 20261004020000_add_workflow_media_reference_indexes.exs
# Purpose: index independent scheduled, library, and report media references.
# Responsibilities: bounded concurrent builds with verified index identities.
# Does not change URI projection functions, reclaim files, or publish activity.

defmodule Pleroma.Repo.Migrations.AddWorkflowMediaReferenceIndexes do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  @query_timeout :timer.minutes(31)
  @checkout_timeout :timer.minutes(61)

  @indexes [
    {"scheduled_media_reference_uris_v1_idx", "scheduled_activities", "gin",
     "public.unfathomably_media_reference_uris_v1(params) jsonb_path_ops", nil},
    {"scheduled_upload_id_reference_idx", "scheduled_activities", "gin", "params jsonb_path_ops",
     nil},
    {"book_shelf_media_reference_uris_v1_idx", "book_shelf_entries", "gin",
     "public.unfathomably_media_reference_uris_v1(presentation) jsonb_path_ops", nil},
    {"book_shelf_media_uri_reference_idx", "book_shelf_entries", "btree", "book_uri", nil},
    {"report_media_reference_uris_v1_idx", "activities", "gin",
     "public.unfathomably_media_reference_uris_v1(data) jsonb_path_ops",
     "((data ->> 'type'::text) = 'Flag'::text)"}
  ]

  def up do
    Enum.each(@indexes, fn {name, table, method, column, predicate} ->
      execute(fn ->
        with_timeouts(fn ->
          where = if predicate, do: " WHERE " <> predicate, else: ""

          case index_state(name, table, method, column, predicate) do
            :valid ->
              :ok

            state when state in [:missing, :invalid] ->
              if state == :invalid do
                repo().query!("DROP INDEX CONCURRENTLY IF EXISTS public.#{name}", [],
                  timeout: @query_timeout
                )
              end

              repo().query!(
                "CREATE INDEX CONCURRENTLY IF NOT EXISTS #{name} ON public.#{table} " <>
                  "USING #{method} (#{column})" <> where,
                [],
                timeout: @query_timeout
              )
          end

          verify_index(name, table, method, column, predicate)
        end)
      end)
    end)
  end

  def down do
    @indexes
    |> Enum.reverse()
    |> Enum.each(fn {name, _table, _method, _column, _predicate} ->
      execute(fn ->
        with_timeouts(fn ->
          repo().query!("DROP INDEX CONCURRENTLY IF EXISTS public.#{name}", [],
            timeout: @query_timeout
          )
        end)
      end)
    end)
  end

  defp with_timeouts(fun) do
    # Migration helpers must not leak session settings into the application
    # pool. Pin this connection and restore its original values on every exit.
    # Its ownership deadline must cover both a failed-index drop and rebuild;
    # per-query options do not extend an already checked-out connection.
    repo().checkout(
      fn ->
        [[statement_timeout, lock_timeout]] =
          repo().query!(
            "SELECT current_setting('statement_timeout'), current_setting('lock_timeout')"
          ).rows

        try do
          repo().query!(
            "SELECT set_config('statement_timeout', '30min', false), " <>
              "set_config('lock_timeout', '5s', false)"
          )

          fun.()
        after
          repo().query!(
            "SELECT set_config('statement_timeout', $1::text, false), " <>
              "set_config('lock_timeout', $2::text, false)",
            [statement_timeout, lock_timeout]
          )
        end
      end,
      timeout: @checkout_timeout
    )
  end

  defp verify_index(name, table, method, column, predicate) do
    unless index_state(name, table, method, column, predicate) == :valid do
      raise "Invalid workflow media-reference index after creation: #{name}"
    end
  end

  defp index_state(name, table, method, column, predicate) do
    result =
      repo().query!(
        """
        SELECT i.indisvalid AND i.indisready AND i.indislive,
               i.indrelid = $2::text::regclass, am.amname, i.indnatts,
               pg_get_indexdef(i.indexrelid, 1, true),
               pg_get_expr(i.indpred, i.indrelid), NOT i.indisunique, opc.opcname
        FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
        JOIN pg_am am ON am.oid = c.relam
        JOIN pg_opclass opc ON opc.oid = i.indclass[0]
        WHERE i.indexrelid = to_regclass($1::text)
        """,
        ["public.#{name}", "public.#{table}"]
      )

    opclass = if method == "gin", do: "jsonb_path_ops", else: "text_ops"

    case result.rows do
      [] ->
        :missing

      [[usable, true, ^method, 1, actual, ^predicate, true, ^opclass]]
      when is_boolean(usable) and is_binary(actual) ->
        # pg_get_indexdef/3 for an individual column omits its operator class.
        # Verify that class separately rather than accepting the wrong GIN
        # semantics or rejecting a correctly constructed projection index.
        expected =
          column |> String.replace("public.", "") |> String.replace_suffix(" jsonb_path_ops", "")

        unless String.replace(actual, "public.", "") == expected do
          raise "Unexpected workflow media-reference index column: #{name} #{actual}"
        end

        if usable, do: :valid, else: :invalid

      _ ->
        raise "Invalid or unexpected workflow media-reference index: #{name} #{inspect(result.rows)}"
    end
  end
end

# end of 20261004020000_add_workflow_media_reference_indexes.exs
