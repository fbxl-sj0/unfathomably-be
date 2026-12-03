# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# Project: Unfathomably backend
# File: timeline_controller.ex
# Purpose: Expose authorized timeline queries and stable pagination contracts.
# Responsibilities: Preserve existing behavior while exposing native feed facets.
# This file does not implement frontend filter controls or infer peer capabilities.

defmodule Pleroma.Web.MastodonAPI.TimelineController do
  use Pleroma.Web, :controller

  alias Pleroma.Config
  alias Pleroma.Pagination
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.NativeFeedFilters
  alias Pleroma.Web.ControllerHelper
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.MastodonAPI.InstanceView
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.Plugs.RateLimiter

  plug(Pleroma.Web.ApiSpec.CastAndValidate)
  plug(:skip_public_check when action in [:public, :hashtag, :bubble])

  # These plugs can be collapsed into a macro once the Phoenix version in use
  # includes support for the following change:
  # https://github.com/phoenixframework/phoenix/commit/2e8c63c01fec4dde5467dbbbf9705ff9e780735e

  plug(RateLimiter, [name: :timeline, bucket_name: :direct_timeline] when action == :direct)
  plug(RateLimiter, [name: :timeline, bucket_name: :public_timeline] when action == :public)
  plug(RateLimiter, [name: :timeline, bucket_name: :public_timeline] when action == :bubble)
  plug(RateLimiter, [name: :timeline, bucket_name: :home_timeline] when action == :home)
  plug(RateLimiter, [name: :timeline, bucket_name: :hashtag_timeline] when action == :hashtag)
  plug(RateLimiter, [name: :timeline, bucket_name: :list_timeline] when action == :list)

  plug(OAuthScopesPlug, %{scopes: ["read:statuses"]} when action in [:home, :direct])
  plug(OAuthScopesPlug, %{scopes: ["read:lists"]} when action == :list)

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:statuses"], fallback: :proceed_unauthenticated}
    when action in [:public, :hashtag, :bubble]
  )

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.TimelineOperation

  defp add_link_headers(conn, entries) do
    ControllerHelper.add_link_headers(conn, entries)
  end

  defp add_link_headers(conn, entries, extra_params) do
    ControllerHelper.add_link_headers(conn, entries, extra_params)
  end

  # GET /api/v1/timelines/home
  def home(%{assigns: %{user: user}} = conn, params) do
    excluded_list_members = Pleroma.List.get_exclusive_list_members(user)

    followed_hashtags =
      user
      |> User.followed_hashtags()
      |> Enum.map(& &1.id)

    params =
      params
      |> Map.put(:type, ["Create", "Announce"])
      |> Map.put(:blocking_user, user)
      |> Map.put(:muting_user, user)
      |> Map.put(:reply_filtering_user, user)
      |> Map.put(:announce_filtering_user, user)
      |> Map.put(:user, user)
      |> Map.put(:local_only, params[:local])
      |> Map.put(:followed_hashtags, followed_hashtags)
      |> Map.delete(:local)

    following = User.following(user)

    # Group follows are the federation-compatible membership relationship.
    # Their addressed posts belong in the Groups timeline, not Home. Keeping
    # them out of this recipient set matches the separate treatment already
    # used by the groups API without changing normal profile and source follows.
    home_following = following -- FederatedTarget.followed_group_ap_ids(user)

    activities =
      [user.ap_id | home_following -- excluded_list_members]
      |> ActivityPub.fetch_home_activities(params)
      |> Enum.reverse()

    conn
    |> add_link_headers(activities)
    |> render("index.json",
      activities: activities,
      for: user,
      filter_context: "home",
      following: home_following,
      as: :activity,
      with_muted: Map.get(params, :with_muted, false)
    )
  end

  # GET /api/v1/timelines/direct
  def direct(%{assigns: %{user: user}} = conn, params) do
    params =
      params
      |> Map.put(:type, "Create")
      |> Map.put(:blocking_user, user)
      |> Map.put(:user, user)
      |> Map.put(:visibility, "direct")

    activities =
      [user.ap_id]
      |> ActivityPub.fetch_activities_query(params)
      |> Pagination.fetch_paginated(params)

    conn
    |> add_link_headers(activities)
    |> render("index.json",
      activities: activities,
      for: user,
      filter_context: "home",
      as: :activity
    )
  end

  defp restrict_unauthenticated?(true = _local_only) do
    Config.restrict_unauthenticated_access?(:timelines, :local)
  end

  defp restrict_unauthenticated?(_) do
    Config.restrict_unauthenticated_access?(:timelines, :federated)
  end

  # GET /api/v1/timelines/public
  def public(%{assigns: %{user: user}} = conn, params) do
    local_only = params[:local]

    cond do
      NativeFeedFilters.requested?(params) and params[:only_native] != true ->
        render_error(conn, :bad_request, "Native feed filters require only_native")

      is_nil(user) and restrict_unauthenticated?(local_only) ->
        fail_on_bad_auth(conn)

      true ->
        activities =
          params
          |> NativeFeedFilters.tag_options()
          |> Map.put(:type, public_timeline_activity_types(params))
          |> Map.put(:local_only, local_only)
          |> Map.put(:blocking_user, user)
          |> Map.put(:muting_user, user)
          |> Map.put(:reply_filtering_user, user)
          |> Map.put(:user, user)
          |> Map.put(:instance, params[:instance])
          # Restricts unfederated content to authenticated users
          |> Map.put(:includes_local_public, not is_nil(user))
          |> ActivityPub.fetch_public_activities()

        conn
        |> add_link_headers(activities, %{
          "local" => local_only,
          "only_native" => params[:only_native],
          "native_family" => params[:native_family],
          "native_query" => params[:native_query],
          "native_media_types" => params[:native_media_types],
          "native_exclude_media_types" => params[:native_exclude_media_types],
          "native_tags" => params[:native_tags],
          "native_exclude_tags" => params[:native_exclude_tags]
        })
        |> render("index.json",
          activities: activities,
          for: user,
          filter_context: "public",
          as: :activity,
          with_muted: Map.get(params, :with_muted, false)
        )
    end
  end

  # Funkwhale publishes listening activity as Listen with an Audio object,
  # rather than as a social Create. Worlds is the one surface that explicitly
  # requests native objects, so it may include that public activity without
  # turning the ordinary public timeline into a scrobble feed.
  defp public_timeline_activity_types(%{only_native: true}), do: ["Create", "Listen"]
  defp public_timeline_activity_types(_params), do: ["Create"]

  # GET /api/v1/timelines/bubble
  def bubble(%{assigns: %{user: user}} = conn, params) do
    bubble_instances = InstanceView.local_bubble_instances()

    cond do
      Enum.empty?(bubble_instances) ->
        render_error(conn, :not_found, "bubble timeline is not configured")

      is_nil(user) and restrict_unauthenticated?(false) ->
        fail_on_bad_auth(conn)

      true ->
        activities =
          params
          |> Map.put(:type, ["Create"])
          |> Map.put(:instance, bubble_instances)
          |> Map.put(:blocking_user, user)
          |> Map.put(:muting_user, user)
          |> Map.put(:reply_filtering_user, user)
          |> Map.put(:includes_local_public, not is_nil(user))
          |> ActivityPub.fetch_public_activities()

        conn
        |> add_link_headers(activities)
        |> render("index.json",
          activities: activities,
          for: user,
          filter_context: "public",
          as: :activity,
          with_muted: Map.get(params, :with_muted, false)
        )
    end
  end

  defp fail_on_bad_auth(conn) do
    render_error(conn, :unauthorized, "authorization required for timeline view")
  end

  defp hashtag_fetching(params, user, local_only) do
    # Note: not sanitizing tag options at this stage (may be mix-cased, have duplicates etc.)
    tags_any =
      [params[:tag], params[:any]]
      |> List.flatten()
      |> Enum.filter(& &1)

    tag_all = Map.get(params, :all, [])
    tag_reject = Map.get(params, :none, [])

    params
    |> Map.put(:type, "Create")
    |> Map.put(:local_only, local_only)
    |> Map.put(:blocking_user, user)
    |> Map.put(:muting_user, user)
    |> Map.put(:user, user)
    |> Map.put(:tag, tags_any)
    |> Map.put(:tag_all, tag_all)
    |> Map.put(:tag_reject, tag_reject)
    |> ActivityPub.fetch_public_activities()
  end

  # GET /api/v1/timelines/tag/:tag
  def hashtag(%{assigns: %{user: user}} = conn, params) do
    local_only = params[:local]

    if is_nil(user) and restrict_unauthenticated?(local_only) do
      fail_on_bad_auth(conn)
    else
      activities = hashtag_fetching(params, user, local_only)

      conn
      |> add_link_headers(activities, %{"local" => local_only})
      |> render("index.json",
        activities: activities,
        for: user,
        filter_context: "public",
        as: :activity,
        with_muted: Map.get(params, :with_muted, false)
      )
    end
  end

  # GET /api/v1/timelines/list/:list_id
  def list(%{assigns: %{user: user}} = conn, %{list_id: id} = params) do
    with %Pleroma.List{title: _title, following: following} <- Pleroma.List.get(id, user) do
      params =
        params
        |> Map.put(:type, "Create")
        |> Map.put(:blocking_user, user)
        |> Map.put(:user, user)
        |> Map.put(:muting_user, user)
        |> Map.put(:local_only, params[:local])

      # we must filter the following list for the user to avoid leaking statuses the user
      # does not actually have permission to see (for more info, peruse security issue #270).

      user_following = User.following(user)

      activities =
        following
        |> Enum.filter(fn x -> x in user_following end)
        |> ActivityPub.fetch_activities_bounded(following, params)
        |> Enum.reverse()

      conn
      |> add_link_headers(activities)
      |> render("index.json",
        activities: activities,
        for: user,
        filter_context: "home",
        following: user_following,
        as: :activity,
        with_muted: Map.get(params, :with_muted, false)
      )
    else
      _ -> render_error(conn, :not_found, "List not found")
    end
  end
end

# end of timeline_controller.ex
