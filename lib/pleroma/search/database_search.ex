# Project: Unfathomably backend search
# File: database_search.ex
# Purpose: Search public status content in PostgreSQL while preserving visibility rules.
# Responsibilities:
#   - apply author, visibility, and status filters
#   - build full-text search queries for GIN and optional RUM indexing
# This file intentionally does not contain:
#   - API query parsing, which belongs to Pleroma.Search
#   - remote search-index lifecycle management
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2021 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Search.DatabaseSearch do
  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.Object.Fetcher
  alias Pleroma.Pagination
  alias Pleroma.Repo
  alias Pleroma.Search
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Visibility

  require Logger
  require Pleroma.Constants

  import Ecto.Query

  @behaviour Pleroma.Search.SearchBackend
  @indexed_content_probe_ms 1_500

  @impl true
  def search(user, search_query, options \\ []) do
    {search_query, status_filters} = Search.parse_status_query(search_query)
    {search_fields, status_filters} = Map.pop(status_filters, :search_field)
    {from_filter, status_filters} = Map.pop(status_filters, :from)
    {relation_filter, status_filters} = Map.pop(status_filters, :relation)

    search_field =
      case search_fields do
        nil -> :all
        [field] when field in [:content, :summary] -> field
        _ -> :invalid
      end

    index_type =
      if search_field == :all and Config.get([:database, :rum_enabled]),
        do: :rum,
        else: :gin

    limit = Enum.min([Keyword.get(options, :limit), 40])
    offset = Keyword.get(options, :offset, 0)
    author = Keyword.get(options, :author)

    try do
      Activity
      |> Activity.with_preloaded_object()
      |> Activity.restrict_deactivated_users()
      |> restrict_public(user)
      |> query_with(index_type, search_query, search_field)
      |> maybe_restrict_local(user)
      |> maybe_restrict_author(author)
      |> maybe_restrict_search_author(from_filter)
      |> maybe_restrict_search_relation(relation_filter, user)
      |> maybe_restrict_status_filters(status_filters)
      |> maybe_restrict_blocked(user)
      |> fetch_search_page(
        %{"offset" => offset, "limit" => limit, "skip_order" => index_type == :rum},
        search_field
      )
      |> maybe_fetch(user, search_query, options)
    rescue
      error ->
        Logger.warning(
          "Database search failed; returning fallback results: #{search_error_summary(error)}"
        )

        maybe_fetch([], user, search_query, options)
    end
  end

  @impl true
  def add_to_index(_activity), do: :ok

  @impl true
  def remove_from_index(_object), do: :ok

  @impl true
  def healthcheck_endpoints, do: nil

  defp fetch_search_page(query, pagination, :content) do
    if Config.get([:database, :rum_enabled]) do
      paginated = Pagination.paginate(query, Pagination.cast_params(pagination), :offset)

      # Plan this execution with the probe's settings even on installations
      # that cache prepared statements for ordinary reads.
      case indexed_content_page(fn -> Repo.all(paginated, prepare: :unnamed) end) do
        :fallback -> Repo.all(paginated)
        page -> page
      end
    else
      Pagination.fetch_paginated(query, pagination, :offset)
    end
  end

  defp fetch_search_page(query, pagination, _field),
    do: Pagination.fetch_paginated(query, pagination, :offset)

  defp indexed_content_page(paginate) do
    if Repo.in_transaction?() do
      with_indexed_content_plan(paginate)
    else
      {:ok, result} = Repo.transact(fn -> {:ok, with_indexed_content_plan(paginate)} end)
      result
    end
  rescue
    error in Postgrex.Error ->
      if error.postgres[:code] == :query_canceled,
        do: :fallback,
        else: reraise(error, __STACKTRACE__)
  end

  defp with_indexed_content_plan(paginate) do
    Repo.query!("SAVEPOINT indexed_content_search")

    try do
      # On the hybrid RUM/GIN schema, an overestimated content match can make
      # PostgreSQL scan all activities before ranking. Try the indexed joins
      # for a short window, keeping the exact query and honoring tighter limits.
      result =
        Repo.query!(
          """
          SELECT set_config('enable_hashjoin', 'off', true),
                 set_config('enable_mergejoin', 'off', true),
                 set_config('gin_fuzzy_search_limit', '0', true),
                 set_config('statement_timeout',
                   LEAST(COALESCE(NULLIF(setting::integer, 0), $1), $1)::text, true)
          FROM pg_settings WHERE name = 'statement_timeout'
            AND current_setting('default_text_search_config')::regconfig = 'english'::regconfig
            AND EXISTS (
              SELECT 1 FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
              JOIN pg_am am ON am.oid = c.relam
              WHERE i.indrelid = 'objects'::regclass AND i.indisvalid AND i.indisready
                AND c.relname IN ('objects_content_fts', 'objects_fts') AND am.amname = 'gin'
            )
          """,
          [@indexed_content_probe_ms]
        )

      if result.num_rows == 1, do: paginate.(), else: :fallback
    after
      # The probe only reads. Rolling back also clears cancellation and all
      # temporary planner settings before an ordinary query or caller resumes.
      Repo.query!("ROLLBACK TO SAVEPOINT indexed_content_search")
      Repo.query!("RELEASE SAVEPOINT indexed_content_search")
    end
  end

  defp search_error_summary(%{postgres: postgres}) when is_map(postgres) do
    code = Map.get(postgres, :code, :unknown)
    message = Map.get(postgres, :message, "unknown PostgreSQL error")
    "PostgreSQL #{inspect(code)}: #{message}"
  end

  defp search_error_summary(error), do: "#{inspect(error.__struct__)}"

  def maybe_restrict_author(query, %User{} = author) do
    Activity.Queries.by_author(query, author)
  end

  def maybe_restrict_author(query, _), do: query

  def maybe_restrict_search_author(query, nil), do: query

  def maybe_restrict_search_author(query, [nickname]) when is_binary(nickname) do
    case User.get_by_nickname(nickname) do
      %User{} = author -> Activity.Queries.by_author(query, author)
      _ -> where(query, false)
    end
  end

  def maybe_restrict_search_author(query, _), do: where(query, false)

  defp maybe_restrict_search_relation(query, nil, _user), do: query

  defp maybe_restrict_search_relation(
         query,
         [relation],
         %User{id: user_id}
       )
       when relation in [:following, :followers] do
    related_actors =
      case relation do
        :following ->
          from(relationship in Pleroma.FollowingRelationship,
            join: related_user in User,
            on: related_user.id == relationship.following_id,
            where:
              relationship.follower_id == ^user_id and
                relationship.state == :follow_accept,
            select: related_user.ap_id
          )

        :followers ->
          from(relationship in Pleroma.FollowingRelationship,
            join: related_user in User,
            on: related_user.id == relationship.follower_id,
            where:
              relationship.following_id == ^user_id and
                relationship.state == :follow_accept,
            select: related_user.ap_id
          )
      end

    from([activity, _object] in query,
      where: activity.actor in subquery(related_actors)
    )
  end

  defp maybe_restrict_search_relation(query, _relation_filter, _user), do: where(query, false)

  def maybe_restrict_status_filters(query, status_filters) when is_map(status_filters) do
    Enum.reduce(status_filters, query, fn
      {field, [expected]}, query when is_boolean(expected) ->
        restrict_status_filter(query, field, expected)

      {_field, _values}, query ->
        where(query, false)
    end)
  end

  def maybe_restrict_status_filters(query, _status_filters), do: query

  def maybe_restrict_blocked(query, %User{} = user) do
    Activity.Queries.exclude_authors(query, User.blocked_users_ap_ids(user))
  end

  def maybe_restrict_blocked(query, _), do: query

  defp restrict_status_filter(query, :is_reply, expected) do
    from([_activity, object] in query,
      where: fragment("(COALESCE(?->>'inReplyTo', '') <> '')", object.data) == ^expected
    )
  end

  defp restrict_status_filter(query, :local, expected) do
    from([activity, _object] in query, where: activity.local == ^expected)
  end

  defp restrict_status_filter(query, :sensitive, expected) do
    from([_activity, object] in query,
      where: fragment("COALESCE(?->'sensitive' = 'true'::jsonb, false)", object.data) == ^expected
    )
  end

  defp restrict_status_filter(query, :has_media, expected) do
    from([_activity, object] in query,
      where:
        fragment(
          """
          CASE jsonb_typeof(?->'attachment')
            WHEN 'array' THEN jsonb_array_length(?->'attachment') > 0
            WHEN 'object' THEN ?->'attachment' <> '{}'::jsonb
            ELSE false
          END
          """,
          object.data,
          object.data,
          object.data
        ) == ^expected
    )
  end

  defp restrict_status_filter(query, :has_poll, expected) do
    from([_activity, object] in query,
      where:
        fragment(
          """
          (
            CASE
              WHEN jsonb_typeof(?->'anyOf') = 'array'
                THEN jsonb_array_length(?->'anyOf') > 0
              ELSE false
            END
          ) OR (
            CASE
              WHEN jsonb_typeof(?->'oneOf') = 'array'
                THEN jsonb_array_length(?->'oneOf') > 0
              ELSE false
            END
          )
          """,
          object.data,
          object.data,
          object.data,
          object.data
        ) == ^expected
    )
  end

  defp restrict_status_filter(query, field, expected)
       when field in [:has_image, :has_video, :has_audio] do
    media_type =
      case field do
        :has_image -> "image"
        :has_video -> "video"
        :has_audio -> "audio"
      end

    mime_type_pattern = media_type <> "/%"

    from([_activity, object] in query,
      where:
        fragment(
          """
          CASE jsonb_typeof(?->'attachment')
            WHEN 'array' THEN EXISTS (
              SELECT 1
              FROM jsonb_array_elements(?->'attachment') AS attachment(item)
              WHERE lower(COALESCE(attachment.item->>'mediaType', '')) LIKE ?
                OR lower(COALESCE(attachment.item->>'type', '')) = ?
            )
            WHEN 'object' THEN
              lower(COALESCE(?->'attachment'->>'mediaType', '')) LIKE ?
              OR lower(COALESCE(?->'attachment'->>'type', '')) = ?
            ELSE false
          END
          """,
          object.data,
          object.data,
          ^mime_type_pattern,
          ^media_type,
          object.data,
          ^mime_type_pattern,
          object.data,
          ^media_type
        ) == ^expected
    )
  end

  defp restrict_status_filter(query, _field, _expected), do: where(query, false)

  defp query_with(q, _index_type, "", :all) do
    from([a, _o] in q, order_by: [desc: a.inserted_at])
  end

  defp query_with(q, _index_type, "", _search_field), do: where(q, false)

  defp query_with(q, index_type, search_query, :all) do
    query_with(q, index_type, search_query)
  end

  defp query_with(q, :rum, search_query, search_field)
       when search_field in [:content, :summary] do
    query_with(q, :gin, search_query, search_field)
  end

  defp query_with(q, :gin, search_query, search_field)
       when search_field in [:content, :summary] do
    query_with_gin_field(q, search_query, search_field)
  end

  defp query_with(q, _index_type, _search_query, _search_field), do: where(q, false)

  defp restrict_public(q, user) when not is_nil(user) do
    intended_recipients = [
      Pleroma.Constants.as_public(),
      Pleroma.Web.ActivityPub.Utils.as_local_public()
    ]

    from([a, o] in q,
      where: fragment("?->>'type' = 'Create'", a.data),
      where: fragment("? && ?", ^intended_recipients, a.recipients)
    )
  end

  defp restrict_public(q, _user) do
    from([a, o] in q,
      where: fragment("?->>'type' = 'Create'", a.data),
      where: ^Pleroma.Constants.as_public() in a.recipients
    )
  end

  defp query_with(q, _index_type, "") do
    from([a, _o] in q, order_by: [desc: a.inserted_at])
  end

  defp query_with(q, :gin, search_query) do
    %{rows: [[tsc, english_tsc]]} =
      Ecto.Adapters.SQL.query!(
        Pleroma.Repo,
        "select current_setting('default_text_search_config')::regconfig::oid, 'english'::regconfig::oid;"
      )

    if tsc == english_tsc do
      query_with_gin_english(q, search_query, search_function())
    else
      query_with_gin(q, search_query, tsc, search_function())
    end
  end

  defp query_with(q, :rum, search_query) do
    query_with_rum(q, search_query, search_function())
  end

  defp query_with_gin_field(q, search_query, field) do
    %{rows: [[tsc, english_tsc]]} =
      Ecto.Adapters.SQL.query!(
        Pleroma.Repo,
        "select current_setting('default_text_search_config')::regconfig::oid, 'english'::regconfig::oid;"
      )

    if tsc == english_tsc do
      query_with_gin_english_field(q, search_query, field, search_function())
    else
      query_with_gin_configured_field(q, search_query, tsc, field, search_function())
    end
  end

  defp query_with_gin_english_field(q, search_query, :content, :websearch) do
    from([a, o] in q,
      where:
        fragment(
          "to_tsvector('english', ?->>'content') @@ websearch_to_tsquery('english', ?)",
          o.data,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            "ts_rank(to_tsvector('english', ?->>'content'), websearch_to_tsquery('english', ?))",
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin_english_field(q, search_query, :summary, :websearch) do
    from([a, o] in q,
      where:
        fragment("COALESCE(?->>'summary', '') <> ''", o.data) and
          fragment(
            "to_tsvector('english', ?->>'summary') @@ websearch_to_tsquery('english', ?)",
            o.data,
            ^search_query
          ),
      order_by: [
        desc:
          fragment(
            "ts_rank(to_tsvector('english', ?->>'summary'), websearch_to_tsquery('english', ?))",
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin_english_field(q, search_query, :content, :plain) do
    from([a, o] in q,
      where:
        fragment(
          "to_tsvector('english', ?->>'content') @@ plainto_tsquery('english', ?)",
          o.data,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            "ts_rank(to_tsvector('english', ?->>'content'), plainto_tsquery('english', ?))",
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin_english_field(q, search_query, :summary, :plain) do
    from([a, o] in q,
      where:
        fragment("COALESCE(?->>'summary', '') <> ''", o.data) and
          fragment(
            "to_tsvector('english', ?->>'summary') @@ plainto_tsquery('english', ?)",
            o.data,
            ^search_query
          ),
      order_by: [
        desc:
          fragment(
            "ts_rank(to_tsvector('english', ?->>'summary'), plainto_tsquery('english', ?))",
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin_configured_field(q, search_query, tsc, field, :websearch) do
    field_name = Atom.to_string(field)

    from([a, o] in q,
      where:
        fragment(
          "to_tsvector(?::oid::regconfig, ?->>?) @@ websearch_to_tsquery(?)",
          ^tsc,
          o.data,
          ^field_name,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            "ts_rank(to_tsvector(?::oid::regconfig, ?->>?), websearch_to_tsquery(?))",
            ^tsc,
            o.data,
            ^field_name,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin_configured_field(q, search_query, tsc, field, :plain) do
    field_name = Atom.to_string(field)

    from([a, o] in q,
      where:
        fragment(
          "to_tsvector(?::oid::regconfig, ?->>?) @@ plainto_tsquery(?)",
          ^tsc,
          o.data,
          ^field_name,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            "ts_rank(to_tsvector(?::oid::regconfig, ?->>?), plainto_tsquery(?))",
            ^tsc,
            o.data,
            ^field_name,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  # Keep these field expressions aligned with the GIN indexes. PostgreSQL can
  # only use an expression index when the query has the same expression.
  defp query_with_gin_english(q, search_query, :websearch) do
    from([a, o] in q,
      where:
        fragment(
          """
          to_tsvector('english', ?->>'content') @@ websearch_to_tsquery('english', ?)
          OR (
            COALESCE(?->>'summary', '') <> ''
            AND to_tsvector('english', ?->>'summary') @@ websearch_to_tsquery('english', ?)
          )
          """,
          o.data,
          ^search_query,
          o.data,
          o.data,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            """
            COALESCE(
              ts_rank(
                to_tsvector('english', ?->>'content'),
                websearch_to_tsquery('english', ?)
              ),
              0
            ) + COALESCE(
              ts_rank(
                to_tsvector('english', ?->>'summary'),
                websearch_to_tsquery('english', ?)
              ),
              0
            )
            """,
            o.data,
            ^search_query,
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin_english(q, search_query, :plain) do
    from([a, o] in q,
      where:
        fragment(
          """
          to_tsvector('english', ?->>'content') @@ plainto_tsquery('english', ?)
          OR (
            COALESCE(?->>'summary', '') <> ''
            AND to_tsvector('english', ?->>'summary') @@ plainto_tsquery('english', ?)
          )
          """,
          o.data,
          ^search_query,
          o.data,
          o.data,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            """
            COALESCE(
              ts_rank(
                to_tsvector('english', ?->>'content'),
                plainto_tsquery('english', ?)
              ),
              0
            ) + COALESCE(
              ts_rank(
                to_tsvector('english', ?->>'summary'),
                plainto_tsquery('english', ?)
              ),
              0
            )
            """,
            o.data,
            ^search_query,
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin(q, search_query, tsc, :websearch) do
    from([a, o] in q,
      where:
        fragment(
          """
          to_tsvector(
            ?::oid::regconfig,
            COALESCE(?->>'summary', '') || ' ' || (?->>'content')
          ) @@ websearch_to_tsquery(?)
          """,
          ^tsc,
          o.data,
          o.data,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            """
            ts_rank(
              to_tsvector(
                ?::oid::regconfig,
                COALESCE(?->>'summary', '') || ' ' || (?->>'content')
              ),
              websearch_to_tsquery(?)
            )
            """,
            ^tsc,
            o.data,
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_gin(q, search_query, tsc, :plain) do
    from([a, o] in q,
      where:
        fragment(
          """
          to_tsvector(
            ?::oid::regconfig,
            COALESCE(?->>'summary', '') || ' ' || (?->>'content')
          ) @@ plainto_tsquery(?)
          """,
          ^tsc,
          o.data,
          o.data,
          ^search_query
        ),
      order_by: [
        desc:
          fragment(
            """
            ts_rank(
              to_tsvector(
                ?::oid::regconfig,
                COALESCE(?->>'summary', '') || ' ' || (?->>'content')
              ),
              plainto_tsquery(?)
            )
            """,
            ^tsc,
            o.data,
            o.data,
            ^search_query
          ),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_rum(q, search_query, :websearch) do
    from([a, o] in q,
      where:
        fragment(
          "? @@ websearch_to_tsquery(?)",
          o.fts_content,
          ^search_query
        ),
      order_by: [
        desc: fragment("ts_rank(?, websearch_to_tsquery(?))", o.fts_content, ^search_query),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp query_with_rum(q, search_query, :plain) do
    from([a, o] in q,
      where:
        fragment(
          "? @@ plainto_tsquery(?)",
          o.fts_content,
          ^search_query
        ),
      order_by: [
        desc: fragment("ts_rank(?, plainto_tsquery(?))", o.fts_content, ^search_query),
        desc: a.inserted_at,
        desc: a.id
      ]
    )
  end

  defp search_function do
    case :persistent_term.get({Pleroma.Repo, :postgres_version}, nil) do
      version when is_integer(version) and version < 110_000 -> :plain
      version when is_float(version) and version < 11.0 -> :plain
      _ -> :websearch
    end
  end

  def maybe_restrict_local(q, user) do
    limit = Config.get([:instance, :limit_to_local_content], :unauthenticated)

    case {limit, user} do
      {:all, _} -> restrict_local(q)
      {:unauthenticated, %User{}} -> q
      {:unauthenticated, _} -> restrict_local(q)
      {false, _} -> q
    end
  end

  defp restrict_local(q), do: where(q, local: true)

  @doc """
  Fetches a URL from search only when the caller explicitly requested remote
  resolution and the request is allowed to resolve remote content.

  Resolution stays on the first page so pagination does not insert a newly
  fetched status ahead of results from later pages. Anonymous resolution also
  follows the instance's local-content setting.
  """
  def maybe_fetch(activities, user, search_query, options) do
    if remote_fetch_allowed?(user, options) and Regex.match?(~r/https?:/, search_query) do
      case Fetcher.fetch_object_from_id(search_query) do
        {:ok, object} ->
          prepend_visible_activity(activities, user, fetched_search_activity(object))

        _ ->
          maybe_fetch_public_event(activities, user, search_query)
      end
    else
      activities
    end
  end

  defp remote_fetch_allowed?(user, options) do
    options[:resolve] == true and (options[:offset] || 0) == 0 and
      case Config.get([:instance, :limit_to_local_content], :unauthenticated) do
        :all -> false
        :unauthenticated -> match?(%User{}, user)
        false -> true
        _ -> false
      end
  end

  # Some event platforms expose a public Event object at its canonical URL but
  # do not publish the matching Create activity. Search normally renders
  # statuses from Create activities, so accept this narrow compatibility form
  # only after the normal incoming pipeline verifies the actor, containment,
  # recipients, and object schema. Arbitrary object-only URLs must never gain
  # a synthetic status through this path.
  defp fetched_search_activity(%{data: %{"id" => object_id} = object})
       when is_binary(object_id) do
    Activity.get_create_by_object_ap_id(object_id) ||
      maybe_create_public_event_activity(object)
  end

  defp fetched_search_activity(_object), do: nil

  defp maybe_fetch_public_event(activities, user, event_url) do
    with {:ok, event} <- Fetcher.fetch_and_contain_remote_object_from_id(event_url) do
      prepend_visible_activity(activities, user, maybe_create_public_event_activity(event))
    else
      _ -> activities
    end
  end

  defp prepend_visible_activity(activities, user, %Activity{} = activity) do
    if Visibility.visible_for_user?(activity, user), do: [activity | activities], else: activities
  end

  defp prepend_visible_activity(activities, _user, _activity), do: activities

  defp maybe_create_public_event_activity(
         %{"id" => object_id, "type" => "Event", "actor" => actor} = object
       )
       when is_binary(object_id) and is_binary(actor) do
    with true <- public_event?(object),
         %{} = create <- public_event_create_activity(object, actor),
         {:ok, %Activity{}} <- Transmogrifier.handle_incoming(create) do
      Activity.get_create_by_object_ap_id(object_id)
    else
      _ -> nil
    end
  end

  defp maybe_create_public_event_activity(_object), do: nil

  defp public_event_create_activity(%{"id" => _object_id} = object, actor) do
    object =
      object
      |> Map.put("actor", actor)
      |> Map.put("attributedTo", actor)

    %{
      "type" => "Create",
      "actor" => actor,
      "object" => object,
      "to" => event_recipients(object["to"]),
      "cc" => event_recipients(object["cc"])
    }
  end

  defp public_event?(object) do
    recipients = event_recipients(object["to"]) ++ event_recipients(object["cc"])
    Pleroma.Constants.as_public() in recipients
  end

  defp event_recipients(value) when is_binary(value), do: [value]
  defp event_recipients(value) when is_list(value), do: Enum.filter(value, &is_binary/1)
  defp event_recipients(_value), do: []
end

# end of database_search.ex
