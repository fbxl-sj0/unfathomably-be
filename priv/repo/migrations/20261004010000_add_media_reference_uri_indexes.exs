# Project: Unfathomably backend
# File: 20261004010000_add_media_reference_uri_indexes.exs
# Purpose: index media references across profiles and preserved vocabularies.
# Responsibilities: immutable URI projection and concurrent verified indexes.
# Does not reclaim files, change ownership, or dereference federated links.

defmodule Pleroma.Repo.Migrations.AddMediaReferenceUriIndexes do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  @query_timeout :timer.minutes(31)
  @checkout_timeout :timer.minutes(61)

  def up do
    # JSONB is an acyclic value tree. Traverse values rather than vocabulary
    # keys, because custom objects deliberately retain unknown extension data.
    # Include literal and decoded inline URLs; retaining an extra reference is
    # safer than removing media still displayed through HTML or a future field.
    create_verified_function("public.unfathomably_media_reference_uris_v1(jsonb)", true, """
    CREATE FUNCTION public.unfathomably_media_reference_uris_v1(input jsonb)
    RETURNS jsonb LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT
    SET search_path = pg_catalog, public AS $media$
      WITH RECURSIVE nodes(value) AS (
        SELECT input
        UNION ALL
        SELECT child.value FROM nodes
        CROSS JOIN LATERAL (
          SELECT entry.value FROM jsonb_each(
            CASE WHEN jsonb_typeof(nodes.value) = 'object' THEN nodes.value ELSE '{}'::jsonb END
          ) AS entry(key, value)
          UNION ALL
          SELECT element.value FROM jsonb_array_elements(
            CASE WHEN jsonb_typeof(nodes.value) = 'array' THEN nodes.value ELSE '[]'::jsonb END
          ) AS element(value)
        ) AS child(value)
      ), strings AS (
        SELECT value #>> '{}' AS text FROM nodes WHERE jsonb_typeof(value) = 'string'
      ), matches AS (
        SELECT found.parts[1] AS uri FROM strings
        CROSS JOIN LATERAL (
          VALUES (strings.text), (replace(strings.text, '&amp;', '&'))
        ) AS representation(text)
        CROSS JOIN LATERAL regexp_matches(
          representation.text, 'https?://[^[:space:]<>"'']+', 'g'
        ) AS found(parts)
      ), reference_values AS (
        SELECT variants.uri FROM matches
        CROSS JOIN LATERAL (
          VALUES (matches.uri), (rtrim(matches.uri, '.,;:)]}'))
        ) AS variants(uri)
      )
      SELECT jsonb_build_object('uris', COALESCE(jsonb_agg(DISTINCT uri), '[]'::jsonb))
      FROM reference_values;
    $media$
    """)

    create_verified_function(
      "public.unfathomably_profile_media_reference_uris_v1(jsonb,jsonb,jsonb)",
      false,
      """
      CREATE FUNCTION public.unfathomably_profile_media_reference_uris_v1(
        avatar jsonb, banner jsonb, background jsonb
      ) RETURNS jsonb LANGUAGE sql IMMUTABLE PARALLEL SAFE
      SET search_path = pg_catalog, public AS $media$
        SELECT public.unfathomably_media_reference_uris_v1(
          jsonb_build_array(avatar, banner, background)
        );
      $media$
      """
    )

    create_verified_index(
      "objects_media_reference_uris_v1_idx",
      "objects",
      "unfathomably_media_reference_uris_v1(data)"
    )

    create_verified_index(
      "users_media_reference_uris_v1_idx",
      "users",
      "unfathomably_profile_media_reference_uris_v1(avatar, banner, background)"
    )
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS public.users_media_reference_uris_v1_idx")
    execute("DROP INDEX CONCURRENTLY IF EXISTS public.objects_media_reference_uris_v1_idx")

    execute(
      "DROP FUNCTION IF EXISTS public.unfathomably_profile_media_reference_uris_v1(jsonb, jsonb, jsonb)"
    )

    execute("DROP FUNCTION IF EXISTS public.unfathomably_media_reference_uris_v1(jsonb)")
  end

  defp create_verified_index(name, table, expression) do
    execute(fn ->
      # Pin settings to the DDL connection and restore them even on failure.
      # A query's timeout cannot extend DBConnection's checkout deadline.
      # The checkout covers a possible interrupted-index drop plus rebuild;
      # PostgreSQL still bounds each statement to thirty minutes.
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

            case index_state(name, table, expression) do
              :valid ->
                :ok

              state when state in [:missing, :invalid] ->
                if state == :invalid do
                  repo().query!("DROP INDEX CONCURRENTLY IF EXISTS public.#{name}", [],
                    timeout: @query_timeout
                  )
                end

                repo().query!(
                  "CREATE INDEX CONCURRENTLY IF NOT EXISTS #{name} " <>
                    "ON public.#{table} USING gin (public.#{expression} jsonb_path_ops)",
                  [],
                  timeout: @query_timeout
                )
            end

            verify_index(name, table, expression)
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
    end)

    # Migration commands are queued. Flush before inspecting the index so the
    # catalog check cannot run ahead of function and index creation.
    flush()
  end

  defp create_verified_function(identity, strict, sql) do
    execute(fn ->
      # An immutable function is part of the index contents. Never replace its
      # implementation underneath an existing index. Future changes need a
      # new versioned function and a newly built index.
      result =
        repo().query!(
          """
          SELECT p.prosrc, p.prorettype = 'jsonb'::regtype, l.lanname,
                 p.provolatile, p.proparallel, p.proisstrict, p.prosecdef, p.proconfig
          FROM pg_proc p JOIN pg_language l ON l.oid = p.prolang
          WHERE p.oid = to_regprocedure($1::text)
          """,
          [identity]
        )

      expected = sql |> String.split("$media$") |> Enum.at(1) |> String.trim()

      case result.rows do
        [] ->
          repo().query!(sql)

        [[body, true, "sql", "i", "s", ^strict, false, ["search_path=pg_catalog, public"]]] ->
          unless String.trim(body) == expected do
            raise "Unexpected media-reference function implementation: #{identity}"
          end

        _ ->
          raise "Unexpected media-reference function attributes: #{identity}"
      end
    end)
  end

  defp verify_index(name, table, expression) do
    unless index_state(name, table, expression) == :valid do
      raise "Invalid media-reference index after creation: #{name}"
    end
  end

  defp index_state(name, table, expression) do
    # IF NOT EXISTS only checks the name. A wrong or interrupted index is not
    # a successful migration and must not silently become a release receipt.
    result =
      repo().query!(
        """
        SELECT i.indisvalid AND i.indisready AND i.indislive,
               i.indrelid = $2::text::regclass, am.amname, i.indnatts,
               pg_get_expr(i.indexprs, i.indrelid), opc.opcname,
               i.indpred IS NULL, NOT i.indisunique
        FROM pg_index i
        JOIN pg_class c ON c.oid = i.indexrelid
        JOIN pg_am am ON am.oid = c.relam
        JOIN pg_opclass opc ON opc.oid = i.indclass[0]
        WHERE i.indexrelid = to_regclass($1)
        """,
        ["public.#{name}", "public.#{table}"]
      )

    case result.rows do
      [] ->
        :missing

      [[usable, true, "gin", 1, actual, "jsonb_path_ops", true, true]]
      when is_boolean(usable) and is_binary(actual) ->
        unless String.replace(actual, "public.", "") == expression do
          raise "Unexpected media-reference index expression: #{name}"
        end

        if usable, do: :valid, else: :invalid

      _ ->
        raise "Invalid or unexpected media-reference index: #{name}"
    end
  end
end

# end of 20261004010000_add_media_reference_uri_indexes.exs
