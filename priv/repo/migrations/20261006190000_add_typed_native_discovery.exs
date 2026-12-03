# Project: Unfathomably BE
# File: 20261006190000_add_typed_native_discovery.exs
# Purpose: Index native objects with scalar, IRI or array-valued AP types.
# Responsibilities: Stable type selection and rolling-upgrade-safe classifiers.
# This file does not rewrite objects, weaken visibility or alter old indexes.

defmodule Pleroma.Repo.Migrations.AddTypedNativeDiscovery do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  @type_priority ~w[
    Tombstone BoardTopic Comment Photo Quotation Rating Review BookList PhotoAlbum
    Shelf ListItem ShelfItem Series SeriesBook Playlist PlaylistTrack Branch Commit
    Issue MergeRequest Offer Patch Proposal PullRequest Push Ticket TicketDependency
    Author Book Edition Work Model Print Repository Route Audio Event Image Video
    Answer Article ChatMessage Document Emoji Hashtag Link Mention Note Page Place
    Profile PropertyValue Question Relationship Track Collection CollectionPage
    OrderedCollection OrderedCollectionPage
  ]

  @indexes ~w[
    objects_native_typed_recent_index objects_native_typed_family_recent_index
    objects_native_typed_search_index objects_actor_native_typed_family_index
    objects_owned_marketplace_typed_recent_index
  ]

  def up do
    priority = Enum.map_join(@type_priority, ",", &"'#{&1}'")

    # Do not replace an IMMUTABLE function beneath an existing partial index:
    # stored index membership would become stale before REINDEX finished.
    # Additive names keep the old application and its indexes valid throughout
    # a B-before-A rollout. The new queries have their own concurrent indexes.
    execute("""
    CREATE OR REPLACE FUNCTION unfathomably_native_typed_data(data jsonb)
    RETURNS jsonb LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $function$
    DECLARE
      raw_type text;
      normalized_type text;
      type_shape text;
    BEGIN
      IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RETURN data;
      END IF;

      type_shape := jsonb_typeof(data -> 'type');
      IF type_shape = 'string' THEN
        raw_type := data ->> 'type';

        -- Ordinary scalar types dominate the remote object table. Returning
        -- the original value avoids rebuilding every large JSON document.
        IF raw_type NOT LIKE 'as:%'
          AND raw_type NOT LIKE 'https://www.w3.org/ns/activitystreams#%'
          AND raw_type NOT LIKE 'http://www.w3.org/ns/activitystreams#%' THEN
          RETURN data;
        END IF;
      ELSIF type_shape = 'array' THEN
        WITH types AS (
          SELECT value #>> '{}' AS raw_type,
            regexp_replace(value #>> '{}', '^.*[/#:]', '') AS short_type,
            ordinal
          FROM jsonb_array_elements(data -> 'type')
            WITH ORDINALITY AS entry(value, ordinal)
          WHERE jsonb_typeof(value) = 'string'
        )
        SELECT types.raw_type INTO raw_type FROM types
        ORDER BY CASE
          WHEN short_type = 'Tombstone' THEN 0
          WHEN types.raw_type LIKE 'ValueFlows:%'
            OR types.raw_type LIKE 'https://w3id.org/valueflows#%'
            OR types.raw_type IN ('pair:Project', 'maid:Offer', 'maid:Request',
              'http://virtual-assembly.org/ontologies/pair#Project',
              'https://mutual-aid.app/ns/core#Offer',
              'https://mutual-aid.app/ns/core#Request') THEN 1
          ELSE 2 END,
          array_position(ARRAY[#{priority}]::text[], short_type)
          NULLS LAST, ordinal
        LIMIT 1;
      ELSE
        RETURN data;
      END IF;

      IF raw_type IS NULL THEN
        RETURN data;
      END IF;

      normalized_type := regexp_replace(raw_type,
        '^(https://www[.]w3[.]org/ns/activitystreams#|http://www[.]w3[.]org/ns/activitystreams#|as:)', '');
      RETURN jsonb_set(data, '{type}', to_jsonb(normalized_type));
    END;
    $function$
    """)

    # PostgreSQL uses a restricted search_path during concurrent index builds.
    # Bind nested application functions to public explicitly; an unqualified
    # SQL-function body can validate at creation yet fail inside the builder.
    execute("""
    CREATE OR REPLACE FUNCTION unfathomably_native_discoverable_v2(data jsonb)
    RETURNS boolean LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $function$
    DECLARE
      normalized jsonb := public.unfathomably_native_typed_data(data);
    BEGIN
      -- Materialize once: SQL inlining can otherwise repeat normalization.
      RETURN regexp_replace(COALESCE(normalized ->> 'type', ''), '^.*[/#:]', '')
        <> 'Tombstone' AND public.unfathomably_native_discoverable(normalized);
    END;
    $function$
    """)

    execute("""
    CREATE OR REPLACE FUNCTION unfathomably_native_feed_eligible_v2(data jsonb)
    RETURNS boolean LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $function$
      SELECT public.unfathomably_native_feed_eligible(public.unfathomably_native_typed_data(data));
    $function$
    """)

    execute("""
    CREATE OR REPLACE FUNCTION unfathomably_native_family_v2(data jsonb)
    RETURNS text LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE AS $function$
    DECLARE
      normalized jsonb := public.unfathomably_native_typed_data(data);
    BEGIN
      IF regexp_replace(COALESCE(normalized ->> 'type', ''), '^.*[/#:]', '') = 'Tombstone' THEN
        RETURN NULL;
      END IF;

      RETURN public.unfathomably_native_family(normalized);
    END;
    $function$
    """)

    # A failed concurrent build can leave an invalid index behind. Preserve
    # valid completed indexes when a later build or its runner times out.
    # Reuse is allowed only after checking the owned index definition.

    ensure_index("objects_native_typed_recent_index", """
    CREATE INDEX CONCURRENTLY objects_native_typed_recent_index
    ON objects (id DESC)
    WHERE unfathomably_native_discoverable_v2(data)
      AND unfathomably_native_feed_eligible_v2(data)
    """)

    ensure_index("objects_native_typed_family_recent_index", """
    CREATE INDEX CONCURRENTLY objects_native_typed_family_recent_index
    ON objects (unfathomably_native_family_v2(data), id DESC)
    WHERE unfathomably_native_discoverable_v2(data)
      AND unfathomably_native_feed_eligible_v2(data)
    """)

    ensure_index("objects_native_typed_search_index", """
    CREATE INDEX CONCURRENTLY objects_native_typed_search_index
    ON objects USING GIN (unfathomably_native_search_document(data))
    WHERE unfathomably_native_discoverable_v2(data)
    """)

    ensure_index("objects_actor_native_typed_family_index", """
    CREATE INDEX CONCURRENTLY objects_actor_native_typed_family_index
    ON objects ((data ->> 'actor'), unfathomably_native_family_v2(data))
    WHERE unfathomably_native_discoverable_v2(data)
      AND unfathomably_native_feed_eligible_v2(data)
    """)

    ensure_index("objects_owned_marketplace_typed_recent_index", """
    CREATE INDEX CONCURRENTLY objects_owned_marketplace_typed_recent_index
    ON objects ((COALESCE(data ->> 'actor', data ->> 'attributedTo')), id DESC)
    WHERE unfathomably_native_family_v2(data) = 'marketplace'
    """)
  end

  defp ensure_index(name, definition) do
    execute(fn ->
      %{rows: rows} =
        repo().query!(
          """
          SELECT i.indisvalid, i.indisready, pg_get_indexdef(i.indexrelid)
          FROM pg_index i
          WHERE i.indexrelid = to_regclass($1)
          """,
          ["public.#{name}"],
          timeout: 30_000
        )

      case rows do
        [] ->
          :ok

        [[valid, ready, existing]] ->
          if index_definition(existing) != index_definition(definition) do
            raise "Unexpected definition for migration-owned index #{name}"
          end

          unless valid and ready do
            # Only an invalid index with this exact owned definition is disposable.
            repo().query!("DROP INDEX CONCURRENTLY #{name}", [], timeout: :infinity)
          end
      end
    end)

    # Ordinary migration DDL has an infinite query timeout. Keep creation on
    # Ecto's DDL path instead of inheriting the repo's normal request deadline.
    # The deployment supervisor supplies the finite whole-migration budget.
    execute(
      String.replace(
        definition,
        "CREATE INDEX CONCURRENTLY ",
        "CREATE INDEX CONCURRENTLY IF NOT EXISTS "
      )
    )
  end

  defp index_definition(definition) do
    # pg_get_indexdef adds public qualification, btree spelling, text casts
    # and redundant grouping. Keep operators, literal values and key order.
    ~r/('(?:''|[^'])*')/
    |> Regex.split(definition, include_captures: true)
    |> Enum.map_join(fn part ->
      if String.starts_with?(part, "'") do
        part
      else
        part
        |> String.replace(" CONCURRENTLY ", " ")
        |> String.replace(" ON public.objects ", " ON objects ")
        |> String.replace(" USING btree ", " ")
        |> String.replace(" USING gin ", " USING GIN ")
        |> String.replace("::text", "")
        |> String.replace(~r/[\s()]/u, "")
      end
    end)
  end

  def down do
    Enum.each(@indexes, &execute("DROP INDEX CONCURRENTLY IF EXISTS #{&1}"))

    for name <- ~w[discoverable feed_eligible family] do
      execute("DROP FUNCTION unfathomably_native_#{name}_v2(jsonb)")
    end

    execute("DROP FUNCTION unfathomably_native_typed_data(jsonb)")
  end
end

# end of 20261006190000_add_typed_native_discovery.exs
