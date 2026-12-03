# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.FederatedGroupTimelineController do
  use Pleroma.Web, :controller

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Object.Fetcher
  alias Pleroma.Pagination
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.ControllerHelper
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  require Logger

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)
  @default_remote_group_backfill_limit 20
  @nostr_thread_parent_limit 40
  @public_group_catalog_limit 200
  @remote_group_backfill_limit 40
  @remote_group_backfill_timeout 20_000
  @remote_group_backfill_cache :remote_group_backfill_cache

  plug(OAuthScopesPlug, %{scopes: ["read:statuses"], fallback: :proceed_unauthenticated})

  defp add_link_headers(conn, entries, extra_params \\ %{}),
    do: ControllerHelper.add_link_headers(conn, entries, extra_params)

  @doc "GET /api/v1/timelines/groups"
  def index(conn, %{"discover" => discover} = params)
      when discover in [true, "true", "1", 1] do
    user = conn.assigns[:user]

    activity_params =
      params
      |> pagination_params()
      |> maybe_put_discussion_roots_only()
      |> Map.put(:type, ["Create", "Announce"])
      |> Map.put(:blocking_user, user)
      |> Map.put(:muting_user, user)
      |> Map.put(:reply_filtering_user, user)
      |> Map.put(:announce_filtering_user, user)

    group_ap_ids =
      @public_group_catalog_limit
      |> FederatedTarget.public_native_groups()
      |> Enum.reject(&(FederatedTarget.group_kind(&1) == "collection"))
      |> Enum.map(& &1.ap_id)

    activities =
      group_ap_ids
      |> ActivityPub.fetch_activities_query(activity_params)
      |> Pagination.fetch_paginated(activity_params)
      |> unique_group_activities()

    conn
    |> put_view(StatusView)
    |> add_link_headers(activities, %{"discover" => "true"})
    |> render("index.json",
      activities: activities,
      for: user,
      as: :activity,
      with_muted: Map.get(activity_params, :with_muted, false)
    )
  end

  def index(%{assigns: %{user: %User{} = user}} = conn, params) do
    activity_params =
      params
      |> pagination_params()
      |> maybe_put_discussion_roots_only()
      |> Map.put(:type, ["Create", "Announce"])
      |> Map.put(:blocking_user, user)
      |> Map.put(:muting_user, user)
      |> Map.put(:reply_filtering_user, user)
      |> Map.put(:announce_filtering_user, user)

    activities =
      user
      |> FederatedTarget.followed_group_ap_ids()
      |> ActivityPub.fetch_activities_query(activity_params)
      |> Pagination.fetch_paginated(activity_params)
      |> unique_group_activities()

    conn
    |> put_view(StatusView)
    |> add_link_headers(activities)
    |> render("index.json",
      activities: activities,
      for: user,
      as: :activity,
      with_muted: Map.get(activity_params, :with_muted, false)
    )
  end

  def index(conn, _params), do: render_error(conn, :unauthorized, "authorization required")

  @doc """
  GET /api/v1/timelines/group/:id
  GET /api/v1/groups/:id/statuses
  """
  def show(conn, %{"id" => id} = params) do
    user = conn.assigns[:user]

    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id) do
      activity_params =
        params
        |> pagination_params()
        |> maybe_put_discussion_roots_only()
        |> Map.put(:type, ["Create", "Announce"])
        |> group_activity_params(group)
        |> Map.put(:blocking_user, user)
        |> Map.put(:muting_user, user)
        |> Map.put(:reply_filtering_user, user)
        |> Map.put(:announce_filtering_user, user)

      page_activities =
        group
        |> fetch_group_activities(activity_params)
        |> maybe_backfill_remote_group(group, activity_params)

      link_activities =
        if pinned_timeline?(activity_params) do
          # The status view drops hidden pins, so pagination must not publish their IDs.
          Enum.filter(page_activities, &Visibility.visible_for_user?(&1, user))
        else
          page_activities
        end

      activities =
        page_activities
        |> unique_group_activities()
        |> maybe_include_nostr_thread_parents(group, activity_params)

      conn
      |> put_view(StatusView)
      |> add_link_headers(link_activities)
      |> render("index.json",
        activities: activities,
        for: user,
        group: group,
        as: :activity,
        with_muted: Map.get(activity_params, :with_muted, false)
      )
    else
      _ -> render_error(conn, :not_found, "Record not found")
    end
  end

  defp pagination_params(params) do
    [:limit, :max_id, :min_id, :since_id, :only_media, :pinned, :with_muted, :with_replies]
    |> Enum.reduce(%{}, fn key, acc ->
      case Map.get(params, to_string(key)) do
        nil -> acc
        value -> Map.put(acc, key, normalize_pagination_param(key, value))
      end
    end)
  end

  defp normalize_pagination_param(key, value)
       when key in [:only_media, :pinned, :with_muted] do
    truthy_param?(value)
  end

  defp normalize_pagination_param(_key, value), do: value

  defp truthy_param?(value), do: value in [true, "true", "1", 1]

  defp maybe_put_discussion_roots_only(%{with_replies: with_replies} = params)
       when with_replies in [true, "true", "1", 1] do
    params
    |> Map.delete(:with_replies)
    |> Map.put(:include_thread_parents, true)
  end

  defp maybe_put_discussion_roots_only(params) do
    params
    |> Map.delete(:with_replies)
    |> Map.put(:discussion_roots_only, true)
  end

  defp group_activity_params(params, %User{local: false} = group) do
    Map.put(params, :pinned_object_ids, pinned_object_ids(params, group))
  end

  defp group_activity_params(params, %User{ap_id: ap_id} = group) when is_binary(ap_id) do
    Map.put(params, :pinned_object_ids, pinned_object_ids(params, group))
  end

  defp group_activity_params(params, _group), do: params

  defp pinned_object_ids(%{pinned: true}, %User{pinned_objects: pinned_objects})
       when is_map(pinned_objects) do
    Map.keys(pinned_objects)
  end

  defp pinned_object_ids(_params, _group), do: []

  defp group_activity_recipients(%User{ap_id: ap_id}) when is_binary(ap_id), do: [ap_id]
  defp group_activity_recipients(_group), do: []

  defp fetch_group_activities(%User{} = group, activity_params) do
    chronological? = Identity.nostr_group?(group) and not pinned_timeline?(activity_params)

    # Generic since_id filtering compares ingestion IDs before pagination.
    # Chronological Nostr bounds must instead be applied to publication time.
    query_params =
      if chronological?,
        do: Map.drop(activity_params, [:max_id, :min_id, :since_id]),
        else: activity_params

    query =
      group
      |> group_activity_recipients()
      |> ActivityPub.fetch_activities_query(query_params)

    if chronological? do
      fetch_nostr_group_activities(query, activity_params)
    else
      Pagination.fetch_paginated(query, activity_params)
    end
  end

  # Nostr history commonly arrives as a bounded backfill. Its local activity
  # IDs therefore describe ingestion order, not the event chronology users
  # expect. Keep Mastodon-compatible activity IDs as cursors, but translate
  # each cursor to the joined object's published time before applying limits.
  defp fetch_nostr_group_activities(query, activity_params) do
    pagination_params =
      activity_params
      |> Map.drop([:max_id, :min_id, :since_id])
      |> Map.put(:skip_order, true)

    authorized_query =
      query
      |> where([activity], fragment("?->>'type'", activity.data) == "Create")
      |> exclude(:order_by)

    authorized_query
    |> apply_nostr_group_cursor(authorized_query, :max_id, activity_params, :older)
    |> apply_nostr_group_cursor(authorized_query, :min_id, activity_params, :newer)
    |> apply_nostr_group_cursor(authorized_query, :since_id, activity_params, :newer)
    |> order_by(
      [activity, object: object],
      desc:
        fragment(
          "COALESCE(NULLIF(?->>'published', '')::timestamptz, ?)",
          object.data,
          activity.inserted_at
        ),
      desc: activity.id
    )
    |> Pagination.fetch_paginated(pagination_params)
  end

  # A chronological Nostr page can start in the middle of an active kind-9
  # conversation. Include a bounded ancestor closure so the frontend can draw
  # that conversation as a thread. The parent query reuses every visibility,
  # recipient, block, mute, and filtering restriction from the timeline query.
  # Link headers continue to use page_activities, keeping pagination cursors
  # independent from these additional context rows.
  defp maybe_include_nostr_thread_parents(
         activities,
         %User{} = group,
         %{include_thread_parents: true} = activity_params
       ) do
    if Identity.nostr_group?(group) do
      query =
        group
        |> group_activity_recipients()
        |> ActivityPub.fetch_activities_query(activity_params)

      seen_object_ids =
        activities
        |> Enum.map(&group_activity_object_id/1)
        |> Enum.filter(&is_binary/1)
        |> MapSet.new()

      include_nostr_thread_parents(
        activities,
        query,
        seen_object_ids,
        @nostr_thread_parent_limit
      )
    else
      activities
    end
  end

  defp maybe_include_nostr_thread_parents(activities, _group, _activity_params), do: activities

  defp include_nostr_thread_parents(activities, _query, _seen_object_ids, remaining)
       when remaining <= 0,
       do: activities

  defp include_nostr_thread_parents(activities, query, seen_object_ids, remaining) do
    parent_object_ids =
      activities
      |> Enum.flat_map(fn
        %Activity{object: %{data: %{"inReplyTo" => parent_id}}} when is_binary(parent_id) ->
          [parent_id]

        _activity ->
          []
      end)
      |> Enum.reject(&MapSet.member?(seen_object_ids, &1))
      |> Enum.uniq()
      |> Enum.take(remaining)

    parent_activities = fetch_nostr_thread_parent_activities(query, parent_object_ids)

    case parent_activities do
      [] ->
        activities

      parents ->
        next_seen_object_ids =
          Enum.reduce(parents, seen_object_ids, fn parent, seen ->
            case group_activity_object_id(parent) do
              object_id when is_binary(object_id) -> MapSet.put(seen, object_id)
              _object_id -> seen
            end
          end)

        include_nostr_thread_parents(
          activities ++ parents,
          query,
          next_seen_object_ids,
          remaining - length(parents)
        )
    end
  end

  defp fetch_nostr_thread_parent_activities(_query, []), do: []

  defp fetch_nostr_thread_parent_activities(query, parent_object_ids) do
    query
    |> exclude(:order_by)
    |> where(
      [_activity, object],
      fragment("?->>'id'", object.data) in ^parent_object_ids
    )
    |> Repo.all()
    |> unique_group_activities()
  end

  defp apply_nostr_group_cursor(query, authorized_query, key, params, direction) do
    case Map.fetch(params, key) do
      :error ->
        query

      {:ok, id} when is_binary(id) and id != "" ->
        case nostr_group_cursor_anchor(authorized_query, id, params[:blocking_user]) do
          {cursor_id, published} ->
            restrict_nostr_group_cursor(query, cursor_id, published, direction)

          nil ->
            where(query, false)
        end

      {:ok, _invalid} ->
        where(query, false)
    end
  end

  # Anchors must belong to the original filtered group query, not a global
  # activity lookup or an already cursor-restricted slice. The latter would
  # incorrectly reject valid intersections of min_id and since_id bounds.
  # Select the same SQL timestamp expression used by ordering, including its
  # ingestion-time fallback, rather than maintaining a separate parser.
  defp nostr_group_cursor_anchor(query, id, viewer) do
    anchor =
      query
      |> exclude(:order_by)
      |> exclude(:preload)
      |> exclude(:select)
      |> exclude(:limit)
      |> exclude(:offset)
      |> where([activity], activity.id == ^id)
      |> select([activity, object: object], {
        activity,
        object,
        type(
          fragment(
            "COALESCE(NULLIF(?->>'published', '')::timestamptz, ?)",
            object.data,
            activity.inserted_at
          ),
          :utc_datetime_usec
        )
      })
      |> Repo.one()

    case anchor do
      {%Activity{} = activity, object, published} ->
        activity = %{activity | object: object}

        if Visibility.visible_for_user?(activity, viewer) and
             Visibility.visible_for_user?(object, viewer) do
          {activity.id, published}
        end

      nil ->
        nil
    end
  end

  defp restrict_nostr_group_cursor(query, cursor_id, published, :older) do
    where(
      query,
      [activity, object: object],
      fragment(
        "COALESCE(NULLIF(?->>'published', '')::timestamptz, ?)",
        object.data,
        activity.inserted_at
      ) < ^published or
        (fragment(
           "COALESCE(NULLIF(?->>'published', '')::timestamptz, ?)",
           object.data,
           activity.inserted_at
         ) == ^published and activity.id < ^cursor_id)
    )
  end

  defp restrict_nostr_group_cursor(query, cursor_id, published, :newer) do
    where(
      query,
      [activity, object: object],
      fragment(
        "COALESCE(NULLIF(?->>'published', '')::timestamptz, ?)",
        object.data,
        activity.inserted_at
      ) > ^published or
        (fragment(
           "COALESCE(NULLIF(?->>'published', '')::timestamptz, ?)",
           object.data,
           activity.inserted_at
         ) == ^published and activity.id > ^cursor_id)
    )
  end

  defp unique_group_activities(activities) when is_list(activities) do
    Enum.uniq_by(activities, &group_activity_object_id/1)
  end

  defp unique_group_activities(activities), do: activities

  defp group_activity_object_id(%Activity{object: %{data: %{"id" => id}}}) when is_binary(id),
    do: id

  defp group_activity_object_id(%Activity{data: %{"object" => id}}) when is_binary(id), do: id
  defp group_activity_object_id(%Activity{id: id}), do: id
  defp group_activity_object_id(activity), do: activity

  defp maybe_backfill_remote_group(activities, %User{local: false} = group, activity_params) do
    cond do
      pinned_timeline?(activity_params) ->
        activities

      first_timeline_page?(activity_params) ->
        refreshed_activities = maybe_backfill_first_remote_group_page(group, activity_params)

        case refreshed_activities do
          [] -> activities
          _ -> merge_received_group_announces(activities, refreshed_activities, group)
        end

      true ->
        activities
    end
  end

  defp maybe_backfill_remote_group(activities, _group, _activity_params), do: activities

  defp merge_received_group_announces(activities, refreshed_activities, %User{ap_id: ap_id}) do
    #
    # A remote collection is a useful first-page snapshot, but it is not
    # necessarily a delivery log. Ibis, for example, announces a new Article
    # after an embedded Update while its all-articles collection can still
    # contain only the bootstrap page. Keep authoritative group Announces that
    # have already reached this instance, then use the collection for the rest
    # of the refreshed page.
    #
    received_announces =
      Enum.filter(activities, fn
        %Activity{actor: ^ap_id, data: %{"type" => "Announce"}} -> true
        _ -> false
      end)

    unique_group_activities(received_announces ++ refreshed_activities)
  end

  defp maybe_backfill_first_remote_group_page(%User{} = group, activity_params) do
    group
    |> backfill_remote_group(activity_params)
    |> fallback_group_activities(activity_params)
  end

  defp pinned_timeline?(%{pinned: true}), do: true
  defp pinned_timeline?(_params), do: false

  defp first_timeline_page?(params) do
    not Enum.any?([:max_id, :min_id, :since_id], &Map.has_key?(params, &1))
  end

  defp backfill_remote_group(%User{} = group, activity_params) do
    cache_key = remote_group_backfill_cache_key(group, activity_params)

    case @cachex.get(@remote_group_backfill_cache, cache_key) do
      {:ok, item_ids} when is_list(item_ids) ->
        item_ids

      _ ->
        fetch_and_cache_remote_group_backfill(group, activity_params, cache_key)
    end
  end

  defp fetch_and_cache_remote_group_backfill(%User{} = group, activity_params, cache_key) do
    task = Task.async(fn -> do_backfill_remote_group(group, activity_params) end)

    case Task.yield(task, @remote_group_backfill_timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, item_ids} when is_list(item_ids) ->
        cache_remote_group_backfill(cache_key, item_ids)
        item_ids

      {:exit, reason} ->
        Logger.debug("Could not backfill remote group #{group.ap_id}: #{inspect(reason)}")
        []

      nil ->
        Logger.debug("Timed out backfilling remote group #{group.ap_id}")
        []
    end
  end

  defp cache_remote_group_backfill(_cache_key, []), do: :ok

  defp cache_remote_group_backfill(cache_key, item_ids) do
    @cachex.put(@remote_group_backfill_cache, cache_key, item_ids)
    :ok
  end

  defp remote_group_backfill_cache_key(%User{id: id}, activity_params) do
    {id, remote_group_backfill_limit(activity_params),
     Map.get(activity_params, :discussion_roots_only)}
  end

  defp do_backfill_remote_group(%User{} = group, activity_params) do
    limit = remote_group_backfill_limit(activity_params)

    case FederatedTarget.group_items_result(group, %{"limit" => limit}) do
      {:ok, %{items: items}} when is_list(items) ->
        item_ids =
          items
          |> Enum.map(&Map.get(&1, :id))
          |> Enum.filter(&is_binary/1)
          |> Enum.uniq()

        Enum.each(item_ids, &fetch_remote_group_item/1)
        item_ids

      _ ->
        []
    end
  end

  defp fallback_group_activities([], _activity_params), do: []

  defp fallback_group_activities(item_ids, activity_params) do
    item_ids
    |> Activity.create_by_object_ap_id_with_object()
    |> Repo.all()
    |> Enum.sort_by(&preview_item_index(&1, item_ids))
    |> Enum.take(remote_group_backfill_limit(activity_params))
  end

  defp preview_item_index(%Activity{object: %{data: %{"id" => id}}}, item_ids) do
    Enum.find_index(item_ids, &(&1 == id)) || length(item_ids)
  end

  defp preview_item_index(_activity, item_ids), do: length(item_ids)

  defp remote_group_backfill_limit(%{limit: limit}) when is_integer(limit),
    do: max(1, min(limit, @remote_group_backfill_limit))

  defp remote_group_backfill_limit(%{limit: limit}) when is_binary(limit) do
    case Integer.parse(limit) do
      {limit, _} -> remote_group_backfill_limit(%{limit: limit})
      _ -> @remote_group_backfill_limit
    end
  end

  defp remote_group_backfill_limit(_activity_params), do: @default_remote_group_backfill_limit

  defp fetch_remote_group_item(id) do
    match?({:ok, _object}, Fetcher.fetch_object_from_id(id, depth: 0))
  rescue
    error ->
      Logger.debug("Could not backfill remote group item #{id}: #{inspect(error)}")
      false
  catch
    _kind, error ->
      Logger.debug("Could not backfill remote group item #{id}: #{inspect(error)}")
      false
  end
end
