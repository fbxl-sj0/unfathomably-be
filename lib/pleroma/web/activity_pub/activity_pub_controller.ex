# Project: Unfathomably ActivityPub HTTP interface
# File: activity_pub_controller.ex
# Purpose: Serve actors, objects and collections and receive protocol requests.
# Responsibilities: Apply request boundaries and map results to HTTP responses.
# Does not own persistence, protocol validation or federation job execution.

# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ActivityPubController do
  use Pleroma.Web, :controller

  plug(Pleroma.Web.Plugs.ActivityPubProblemDetailsPlug)

  alias Pleroma.Activity
  alias Pleroma.AudioLibrary
  alias Pleroma.Config
  alias Pleroma.Delivery
  alias Pleroma.Instances.Instance
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.InboxRecipient
  alias Pleroma.Web.ActivityPub.InboxRequestContext
  alias Pleroma.Web.ActivityPub.InternalFetchActor
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Web.ActivityPub.LogSafe
  alias Pleroma.Web.ActivityPub.Marketplace
  alias Pleroma.Web.ActivityPub.ObjectView
  alias Pleroma.Web.ActivityPub.OutboxCountBoundary
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.ActivityPub.TombstoneVisibility
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.UserView
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.ControllerHelper
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Federator
  alias Pleroma.Web.Plugs.EnsureAuthenticatedPlug
  alias Pleroma.Web.Plugs.FederatingPlug
  alias Pleroma.Web.Plugs.RateLimiter

  require Logger

  action_fallback(:errors)

  @federating_only_actions [:internal_fetch, :relay, :relay_following, :relay_followers]
  @emoji_reactions_page_size 40
  @object_replies_known_param_keys ["page", "min_id", "max_id", "since_id", "limit"]
  @outbox_total_cache_ttl :timer.seconds(10)
  # A failed count is temporary, not an empty collection. Collapse retries
  # instead of asking every waiting peer to repeat the same database work.
  @outbox_total_failure_ttl :timer.seconds(60)
  # Tell senders to back off briefly when the durable inbox cannot accept work.
  @inbox_queue_retry_seconds 60
  # Transient origin failures need a peer retry rather than a success ACK.
  @relayed_fetch_retry_seconds 60
  @cachex Config.get([:cachex, :provider], Cachex)

  # Disabling ActivityPub is a network boundary, not an authentication mode.
  # Apply the runtime gate to every C2S and S2S route before any action can
  # advertise, accept, or fetch protocol data.
  plug(FederatingPlug)

  plug(
    :ensure_authenticated,
    [unless_func: &FederatingPlug.federating?/1] when action not in @federating_only_actions
  )

  # Note: :following and :followers must be served even without authentication (as via :api)
  plug(
    :ensure_authenticated
    when action in [:read_inbox, :update_outbox, :whoami, :upload_media]
  )

  # Keep C2S posts in the same per-user budget as Mastodon status actions.
  plug(RateLimiter, [name: :statuses_actions] when action == :update_outbox)

  plug(Majic.Plug, [pool: Pleroma.MajicPool] when action in [:upload_media])

  plug(
    Pleroma.Web.Plugs.Cache,
    [query_params: false, tracking_fun: &__MODULE__.track_object_fetch/2]
    when action in [:activity, :object]
  )

  plug(:log_inbox_metadata when action in [:inbox])
  plug(:set_requester_reachable when action in [:inbox])
  plug(:relay_active? when action in [:relay])

  defp ensure_authenticated(conn, opts) do
    EnsureAuthenticatedPlug.call(conn, EnsureAuthenticatedPlug.init(opts))
  end

  defp relay_active?(conn, _) do
    if Config.get([:instance, :allow_relay]) do
      conn
    else
      conn
      |> render_error(:not_found, "not found")
      |> halt()
    end
  end

  # The marketplace actor uses an internal nickname only for local collection
  # helpers. Its public ActivityPub identity is fixed at `/users/instance`.
  # Serving the internal nickname here would publish two profile routes for the
  # same actor and let remote implementations cache a noncanonical identity.
  def user(conn, %{"nickname" => nickname}) do
    if nickname == Marketplace.service_actor_nickname() do
      {:error, :not_found}
    else
      with %User{local: true} = user <- User.get_cached_by_nickname(nickname) do
        conn
        |> put_resp_content_type("application/activity+json", nil)
        |> put_view(UserView)
        |> render(user_document_template(conn), %{user: user})
      else
        nil -> {:error, :not_found}
        %User{local: false, ap_id: ap_id} -> redirect_remote_actor(conn, ap_id)
      end
    end
  end

  # A qualified nickname such as `community@example.org` may resolve to a
  # cached remote actor. The cached row is useful for discovery, but this
  # server must not republish it as though it owned that actor. Direct peers to
  # the authoritative ActivityPub identifier instead. Restricting redirects to
  # HTTP(S) actor IDs keeps this compatibility route from becoming an open
  # redirect for malformed legacy rows.
  defp redirect_remote_actor(conn, ap_id) when is_binary(ap_id) do
    case URI.new(ap_id) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        redirect(conn, external: ap_id)

      _ ->
        {:error, :not_found}
    end
  end

  defp redirect_remote_actor(_conn, _ap_id), do: {:error, :not_found}

  defp user_document_template(%{assigns: %{authorized_fetch_redacted: true}}),
    do: "restricted_user.json"

  defp user_document_template(_conn), do: "user.json"

  def marketplace_service(conn, _params) do
    case Marketplace.get_service_actor() do
      {:ok, service_actor} ->
        actor_ap_id = Marketplace.service_actor_ap_id()
        template = user_document_template(conn)

        document =
          template
          |> UserView.render(%{user: service_actor})
          |> Map.put("featured", actor_ap_id <> "/collections/featured")
          |> Map.put("following", actor_ap_id <> "/following")
          |> Map.put("type", "Application")
          |> Map.put("url", actor_ap_id)

        conn
        |> put_resp_content_type("application/activity+json", nil)
        |> json(document)

      {:error, :not_found} ->
        send_resp(conn, :not_found, "")
    end
  end

  def marketplace_outbox(conn, params) do
    outbox(conn, Map.put(params, "nickname", Marketplace.service_actor_nickname()))
  end

  def marketplace_followers(conn, params) do
    followers(conn, Map.put(params, "nickname", Marketplace.service_actor_nickname()))
  end

  def marketplace_following(conn, params) do
    following(conn, Map.put(params, "nickname", Marketplace.service_actor_nickname()))
  end

  def marketplace_featured(conn, params) do
    pinned(conn, Map.put(params, "nickname", Marketplace.service_actor_nickname()))
  end

  def marketplace_inbox(conn, params) do
    inbox(conn, Map.put(params, "nickname", Marketplace.service_actor_nickname()))
  end

  def marketplace_item(%{assigns: assigns} = conn, %{"nickname" => nickname, "uuid" => uuid}) do
    with %User{local: true} = seller <- User.get_cached_by_nickname(nickname),
         %Object{} = object <- Object.get_cached_by_ap_id(Endpoint.url() <> "/objects/" <> uuid),
         true <- object.data["actor"] == seller.ap_id,
         true <- Visibility.visible_for_user?(object, Map.get(assigns, :user)),
         {:ok, flohmarkt_object} <- Marketplace.flohmarkt_object(object, seller) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> json(flohmarkt_object)
    else
      _ -> {:error, :not_found}
    end
  end

  def object(%{assigns: assigns} = conn, _) do
    with ap_id <- Endpoint.url() <> conn.request_path,
         %Object{} = object <- Object.get_cached_by_ap_id(ap_id),
         user <- Map.get(assigns, :user, nil),
         {_, _, _, true} <- {:visible?, object, user, Visibility.visible_for_user?(object, user)} do
      object_json =
        "object.json"
        |> ObjectView.render(%{object: object})
        |> prepare_fetched_object(user)

      conn
      |> maybe_skip_cache(user)
      |> assign(:tracking_fun_data, object.id)
      |> set_cache_ttl_for(object)
      |> put_resp_content_type("application/activity+json", nil)
      |> json(object_json)
    else
      {:visible?, object, user, false} ->
        maybe_render_tombstone_object(conn, object, user)

      nil ->
        {:error, :not_found}
    end
  end

  defp maybe_render_tombstone_object(conn, object, user) do
    with %Object{data: %{"type" => "Tombstone"}} <- object,
         true <- TombstoneVisibility.visible_for_user?(object, user) do
      conn
      |> maybe_skip_cache(user)
      |> set_cache_ttl_for(object)
      |> put_status(:gone)
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(ObjectView)
      |> render("object.json", object: object)
    else
      _ -> {:error, :not_found}
    end
  end

  def audio_entity(%{assigns: assigns} = conn, %{"uuid" => uuid, "entity" => entity}) do
    outer_id = Endpoint.url() <> "/objects/" <> uuid
    entity_id = Endpoint.url() <> conn.request_path
    user = Map.get(assigns, :user, nil)

    with %Object{} = object <- Object.get_cached_by_ap_id(outer_id),
         {_, true} <- {:visible?, Visibility.visible_for_user?(object, user)},
         %{"type" => "Audio"} = data <- object.data,
         %{} = entity_data <- audio_entity_data(data, entity),
         ^entity_id <- entity_data["id"] do
      entity_json =
        Map.put(entity_data, "@context", [
          "https://www.w3.org/ns/activitystreams",
          "https://funkwhale.audio/ns"
        ])

      conn
      |> maybe_skip_cache(user)
      |> assign(:tracking_fun_data, object.id)
      |> set_cache_ttl_for(object)
      |> put_resp_content_type("application/activity+json", nil)
      |> json(entity_json)
    else
      _ -> {:error, :not_found}
    end
  end

  defp audio_entity_data(%{"track" => %{} = track}, "track"), do: track

  defp audio_entity_data(%{"track" => %{"album" => %{} = album}}, "album"), do: album

  defp audio_entity_data(
         %{"track" => %{"artist_credit" => [%{} = artist_credit | _]}},
         "artist-credit"
       ),
       do: artist_credit

  defp audio_entity_data(
         %{
           "track" => %{
             "artist_credit" => [%{"artist" => %{} = artist} | _]
           }
         },
         "artist"
       ),
       do: artist

  defp audio_entity_data(_data, _entity), do: nil

  def object_likes(conn, %{"uuid" => uuid}) do
    object_reaction_collection(conn, uuid, "likes")
  end

  def object_dislikes(conn, %{"uuid" => uuid}) do
    object_reaction_collection(conn, uuid, "dislikes")
  end

  def object_emoji_reactions(%{assigns: assigns} = conn, %{"uuid" => uuid} = params) do
    object_ap_id = Endpoint.url() <> "/objects/" <> uuid
    collection_id = object_ap_id <> "/emojiReactions"
    user = Map.get(assigns, :user, nil)

    with %Object{} = object <- Object.get_cached_by_ap_id(object_ap_id),
         {_, true} <- {:visible?, Visibility.visible_for_user?(object, user)} do
      items = emoji_reaction_collection_items(object, user)

      body =
        if params["page"] in ["true", true] do
          emoji_reaction_collection_page(collection_id, object_ap_id, items, params)
        else
          %{
            "id" => collection_id,
            "type" => "OrderedCollection",
            "totalItems" => length(items),
            "first" => collection_id <> "?page=true"
          }
        end

      conn
      |> maybe_skip_cache(user)
      |> set_cache_ttl_for(object)
      |> put_resp_content_type("application/activity+json", nil)
      |> json(Map.merge(Utils.make_json_ld_header(), body))
    else
      _ -> {:error, :not_found}
    end
  end

  defp object_reaction_collection(%{assigns: assigns} = conn, uuid, collection) do
    object_ap_id = Endpoint.url() <> "/objects/" <> uuid
    collection_id = object_ap_id <> "/" <> collection
    user = Map.get(assigns, :user, nil)

    with %Object{} = object <- Object.get_cached_by_ap_id(object_ap_id),
         {_, true} <- {:visible?, Visibility.visible_for_user?(object, user)} do
      conn
      |> maybe_skip_cache(user)
      |> set_cache_ttl_for(object)
      |> put_resp_content_type("application/activity+json", nil)
      |> json(%{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => collection_id,
        "type" => "OrderedCollection",
        "totalItems" => object_reaction_count(object, collection)
      })
    else
      _ -> {:error, :not_found}
    end
  end

  defp object_reaction_count(%Object{data: data}, "likes") do
    case data["like_count"] do
      count when is_integer(count) and count >= 0 -> count
      _ -> data["likes"] |> List.wrap() |> Enum.count(&is_binary/1)
    end
  end

  defp object_reaction_count(%Object{} = object, "dislikes") do
    object
    |> Object.get_emoji_reactions()
    |> Enum.find_value(0, fn
      ["👎", users, _url] when is_list(users) -> Enum.count(users, &is_binary/1)
      _ -> nil
    end)
  end

  defp emoji_reaction_collection_items(%Object{} = object, user) do
    object
    |> Object.get_emoji_reactions()
    |> Pleroma.Web.PleromaAPI.EmojiReactionController.filter_allowed_users(user, true)
    |> Enum.flat_map(fn
      {emoji, actors, url} when is_binary(emoji) and is_list(actors) ->
        Enum.flat_map(actors, fn
          actor when is_binary(actor) ->
            [emoji_reaction_collection_item(object.data["id"], actor, emoji, url)]

          _actor ->
            []
        end)

      _reaction ->
        []
    end)
  end

  defp emoji_reaction_collection_item(object_ap_id, actor, emoji, url) do
    item = %{
      "type" => "EmojiReact",
      "actor" => actor,
      "object" => object_ap_id,
      "content" => emoji
    }

    if is_binary(url) and valid_http_url?(url) do
      Map.put(item, "tag", [
        %{
          "type" => "Emoji",
          "name" => emoji,
          "icon" => %{"type" => "Image", "url" => url}
        }
      ])
    else
      item
    end
  end

  defp emoji_reaction_collection_page(collection_id, object_ap_id, items, params) do
    offset = reaction_collection_offset(params["offset"])
    page_items = Enum.slice(items, offset, @emoji_reactions_page_size)
    page_id = collection_id <> "?page=true&offset=#{offset}"

    page = %{
      "id" => page_id,
      "type" => "OrderedCollectionPage",
      "partOf" => collection_id,
      "orderedItems" => page_items,
      "totalItems" => length(items)
    }

    next_offset = offset + length(page_items)

    page =
      if page_items != [] and next_offset < length(items) do
        Map.put(page, "next", collection_id <> "?page=true&offset=#{next_offset}")
      else
        page
      end

    Map.update!(page, "orderedItems", fn reactions ->
      Enum.map(reactions, &Map.put_new(&1, "object", object_ap_id))
    end)
  end

  defp reaction_collection_offset(offset) when is_binary(offset) do
    case Integer.parse(offset) do
      {value, ""} when value >= 0 and value <= 1_000_000 -> value
      _invalid -> 0
    end
  end

  defp reaction_collection_offset(_offset), do: 0

  defp valid_http_url?(url) do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _uri ->
        false
    end
  end

  def object_replies(%{assigns: assigns, query_params: params} = conn, _all_params) do
    object_ap_id =
      conn.path_info
      |> Enum.reverse()
      |> tl()
      |> Enum.reverse()
      |> Enum.join("/")

    object_ap_id = Endpoint.url() <> "/" <> object_ap_id

    params =
      params
      |> Map.take(@object_replies_known_param_keys)
      |> Enum.into(%{}, fn {key, value} -> {String.to_existing_atom(key), value} end)
      |> Map.put(:object_ap_id, object_ap_id)
      |> Map.put(:order_asc, true)
      |> Map.put(:conn, conn)

    with %Object{} = object <- Object.get_cached_by_ap_id(object_ap_id),
         user <- Map.get(assigns, :user, nil),
         {_, true} <- {:visible?, Visibility.visible_for_user?(object, user)} do
      conn
      |> maybe_skip_cache(user)
      |> set_cache_ttl_for(object)
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(ObjectView)
      |> render("object_replies.json", render_params: params)
    else
      {:visible?, false} -> {:error, :not_found}
      nil -> {:error, :not_found}
    end
  end

  def context(%{assigns: assigns, query_params: query_params} = conn, %{"uuid" => uuid}) do
    context_ap_id = Endpoint.url() <> "/contexts/" <> uuid
    params = context_collection_params(query_params, assigns)
    activities = ActivityPub.fetch_activities_for_context_collection(context_ap_id, params)

    case activities do
      [] ->
        {:error, :not_found}

      _ ->
        conn
        |> maybe_skip_cache(Map.get(assigns, :user))
        |> put_resp_content_type("application/activity+json", nil)
        |> put_view(ObjectView)
        |> render("context.json", context: context_ap_id, activities: activities)
    end
  end

  def context_items(
        %{assigns: assigns, query_params: query_params} = conn,
        %{"uuid" => uuid}
      ) do
    context_ap_id = Endpoint.url() <> "/contexts/" <> uuid
    params = context_collection_params(query_params, assigns)
    activities = ActivityPub.fetch_activities_for_context_collection(context_ap_id, params)

    case activities do
      [] ->
        {:error, :not_found}

      _ ->
        conn
        |> maybe_skip_cache(Map.get(assigns, :user))
        |> put_resp_content_type("application/activity+json", nil)
        |> put_view(ObjectView)
        |> render("context_items.json",
          context: context_ap_id,
          activities: activities,
          page: Map.get(query_params, "page") in [true, "true"]
        )
    end
  end

  defp context_collection_params(query_params, assigns) do
    query_params
    |> Map.take(["max_id", "min_id", "since_id", "limit"])
    |> Map.new(fn {key, value} -> {String.to_existing_atom(key), value} end)
    |> Map.put_new(:limit, 40)
    |> Map.put(:user, Map.get(assigns, :user))
  end

  def track_object_fetch(conn, nil), do: conn

  def track_object_fetch(conn, object_id) do
    with %{assigns: %{user: %User{id: user_id}}} <- conn do
      Delivery.create(object_id, user_id)
    end

    conn
  end

  def activity(%{assigns: assigns} = conn, _) do
    with ap_id <- Endpoint.url() <> conn.request_path,
         %Activity{} = activity <- Activity.normalize(ap_id),
         {_, true} <- {:local?, activity.local},
         user <- Map.get(assigns, :user, nil),
         {_, true} <- {:visible?, fetched_activity_visible?(activity, user)} do
      activity_json =
        "object.json"
        |> ObjectView.render(%{object: activity})
        |> prepare_fetched_object(user)

      conn
      |> maybe_skip_cache(user)
      |> maybe_set_tracking_data(activity)
      |> set_cache_ttl_for(activity)
      |> put_resp_content_type("application/activity+json", nil)
      |> json(activity_json)
    else
      {:visible?, false} -> {:error, :not_found}
      {:local?, false} -> {:error, :not_found}
      nil -> {:error, :not_found}
    end
  end

  # A Group can relay a Delete on behalf of a remote author. Its recipients
  # verify the author's canonical activity. Apply both the Delete audience
  # and the Tombstone's retained audience without treating it as a live post.
  defp fetched_activity_visible?(
         %Activity{
           data: %{"type" => "Delete", "object" => object_id},
           object: %Object{data: %{"id" => tombstone_id, "type" => "Tombstone"}} = tombstone
         } = activity,
         user
       )
       when object_id == tombstone_id do
    TombstoneVisibility.visible_for_user?(tombstone, user) and
      Visibility.visible_for_user?(%{activity | object: nil}, user)
  end

  defp fetched_activity_visible?(activity, user), do: Visibility.visible_for_user?(activity, user)

  # Ghost verifies group Announces by refetching the canonical Create and its
  # object. Its post model supports Note and Article but not Page. Keep Page as
  # the canonical Threadiverse representation, and vary only the representation
  # returned to an authenticated Ghost actor. The IDs and all audience fields
  # remain unchanged, so later replies and reactions still target the canonical
  # local object.
  defp prepare_fetched_object(data, %User{local: false, ap_id: ap_id}) when is_map(data) do
    if remote_software(ap_id) == "ghost" do
      prepare_ghost_fetched_object(data)
    else
      data
    end
  end

  defp prepare_fetched_object(data, _user), do: data

  defp prepare_ghost_fetched_object(%{"type" => "Page"} = page) do
    Map.put(page, "type", "Article")
  end

  defp prepare_ghost_fetched_object(
         %{"type" => "Create", "object" => %{"type" => "Page"} = page} = create
       ) do
    Map.put(create, "object", Map.put(page, "type", "Article"))
  end

  defp prepare_ghost_fetched_object(data), do: data

  defp remote_software(url) do
    with %URI{host: host} = uri when is_binary(host) <- URI.parse(url),
         metadata when is_map(metadata) <- Instance.get_or_update_metadata(uri),
         software_name when is_binary(software_name) <-
           Map.get(metadata, :software_name) || Map.get(metadata, "software_name") do
      String.downcase(String.trim(software_name))
    else
      _ -> nil
    end
  rescue
    _ -> nil
  catch
    _, _ -> nil
  end

  defp maybe_set_tracking_data(conn, %Activity{data: %{"type" => "Create"}} = activity) do
    object_id = Object.normalize(activity, fetch: false).id
    assign(conn, :tracking_fun_data, object_id)
  end

  defp maybe_set_tracking_data(conn, _activity), do: conn

  defp set_cache_ttl_for(conn, %Activity{object: object}) do
    set_cache_ttl_for(conn, object)
  end

  defp set_cache_ttl_for(conn, entity) do
    ttl =
      case entity do
        %Object{data: %{"type" => "Question"}} ->
          Config.get([:web_cache_ttl, :activity_pub_question])

        %Object{} ->
          Config.get([:web_cache_ttl, :activity_pub])

        _ ->
          nil
      end

    assign(conn, :cache_ttl, ttl)
  end

  def maybe_skip_cache(conn, user) do
    if user do
      conn
      |> assign(:skip_cache, true)
    else
      conn
    end
  end

  # GET /relay/following
  def relay_following(conn, _params) do
    with %{halted: false} = conn <- FederatingPlug.call(conn, []) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("following.json", %{user: Relay.get_actor()})
    end
  end

  defp parse_collection_page(page) when is_binary(page) do
    case Integer.parse(page) do
      {number, ""} when number > 0 -> {:ok, number}
      _ -> {:error, :invalid_page}
    end
  end

  defp parse_collection_page(_page), do: {:error, :invalid_page}

  def following(%{assigns: %{user: for_user}} = conn, %{"nickname" => nickname, "page" => page}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname),
         {:show_follows, true} <-
           {:show_follows, (for_user && for_user.id == user.id) || !user.hide_follows},
         {:ok, page} <- parse_collection_page(page) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("following.json", %{user: user, page: page, for: for_user})
    else
      nil ->
        {:error, :not_found}

      {:show_follows, _} ->
        conn
        |> put_resp_content_type("application/activity+json", nil)
        |> send_resp(403, "")

      {:error, :invalid_page} ->
        send_resp(conn, 400, "")
    end
  end

  def following(%{assigns: %{user: for_user}} = conn, %{"nickname" => nickname}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("following.json", %{user: user, for: for_user})
    else
      nil ->
        {:error, :not_found}
    end
  end

  # GET /relay/followers
  def relay_followers(conn, _params) do
    with %{halted: false} = conn <- FederatingPlug.call(conn, []) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("followers.json", %{user: Relay.get_actor()})
    end
  end

  def followers(%{assigns: %{user: for_user}} = conn, %{"nickname" => nickname, "page" => page}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname),
         {:ok, page} <- parse_collection_page(page),
         true <-
           match?(%User{id: id} when id == user.id, for_user) or
             not (user.hide_followers and user.hide_followers_count) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("followers.json", %{user: user, page: page, for: for_user})
    else
      nil ->
        {:error, :not_found}

      {:error, :invalid_page} ->
        send_resp(conn, 400, "")

      false ->
        send_resp(conn, 403, "")
    end
  end

  def followers(%{assigns: %{user: for_user}} = conn, %{"nickname" => nickname}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("followers.json", %{user: user, for: for_user})
    else
      nil ->
        {:error, :not_found}
    end
  end

  def outbox(
        %{assigns: %{user: for_user}} = conn,
        %{"nickname" => nickname, "page" => page?} = params
      )
      when page? in [true, "true"] do
    with %User{} = user <- User.get_cached_by_nickname(nickname),
         true <- valid_outbox_cursors?(params) do
      # "include_poll_votes" is a hack because postgres generates inefficient
      # queries when filtering by 'Answer', poll votes will be hidden by the
      # visibility filter in this case anyway
      pagination_params =
        params
        |> Map.take(~w[page max_id min_id since_id limit offset])
        |> Map.filter(fn {_key, value} ->
          is_binary(value) or is_integer(value) or is_boolean(value)
        end)

      pagination_conn = %{
        conn
        | params: pagination_params,
          query_string: URI.encode_query(pagination_params)
      }

      params =
        params
        |> Map.take(["max_id", "min_id", "since_id", "limit", "offset"])
        |> Map.put("include_poll_votes", true)
        |> Map.new(fn {k, v} -> {String.to_existing_atom(k), v} end)

      activities = ActivityPub.fetch_user_activities(user, for_user, params)
      total_items = OutboxCountBoundary.run(fn -> outbox_total(user, for_user) end)

      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("activity_collection_page.json", %{
        activities: activities,
        total_items: total_items,
        pagination: ControllerHelper.get_pagination_fields(pagination_conn, activities),
        iri: "#{user.ap_id}/outbox"
      })
    else
      nil ->
        {:error, :not_found}

      false ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "Invalid outbox pagination cursor"})
    end
  end

  def outbox(conn, %{"nickname" => nickname}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname) do
      # An unavailable exact total must not prevent peers from discovering
      # the first page. The renderer omits unknown metadata, never invents zero.
      total_items =
        OutboxCountBoundary.run(fn -> outbox_total(user, conn.assigns[:user]) end)

      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("activity_collection.json", %{
        iri: "#{user.ap_id}/outbox",
        total_items: total_items
      })
    else
      nil ->
        {:error, :not_found}
    end
  end

  defp valid_outbox_cursors?(params) do
    params
    |> Map.take(~w[max_id min_id since_id])
    |> Enum.all?(fn {_key, id} -> valid_outbox_cursor?(id) end)
  end

  # Activity IDs use a 128-bit database value. The Ecto compatibility type
  # accepts legacy decimal IDs and Base62 Flake IDs, but its cast does not
  # validate the alphabet and its dumper raises on a malformed Base62 value.
  # Validate the public text before it reaches the activity query.
  defp valid_outbox_cursor?(id) when is_binary(id) and byte_size(id) in 1..17 do
    case Integer.parse(id) do
      {_id, ""} -> true
      _ -> false
    end
  end

  # Twenty-two Base62 digits can hold a 128-bit ID. Check the value as some
  # 22-digit strings would be truncated by a binary-size conversion.
  defp valid_outbox_cursor?(id) when is_binary(id) and byte_size(id) in 18..22 do
    case Base62.decode(id) do
      {:ok, value} -> Bitwise.bsr(value, 128) == 0
      :error -> false
    end
  end

  defp valid_outbox_cursor?(_id), do: false

  def audio_library(
        %{assigns: %{user: reading_user}} = conn,
        %{"nickname" => nickname, "page" => page?} = params
      )
      when page? in [true, "true"] do
    with %User{} = library <- AudioLibrary.get_local_by_nickname(nickname) do
      params =
        params
        |> Map.take(["max_id", "min_id", "since_id"])
        |> Map.new(fn {key, value} -> {String.to_existing_atom(key), value} end)
        |> Map.put(:limit, 20)

      activities =
        ActivityPub.fetch_audio_library_activities(library, reading_user, params)

      page_iri =
        if conn.query_string == "",
          do: "#{library.ap_id}/library?page=true",
          else: "#{library.ap_id}/library?#{conn.query_string}"

      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("audio_library_page.json", %{
        activities: activities,
        library: library,
        page_iri: page_iri,
        pagination: ControllerHelper.get_pagination_fields(conn, Enum.reverse(activities)),
        iri: "#{library.ap_id}/library",
        total_items: AudioLibrary.item_count(library)
      })
    else
      nil ->
        {:error, :not_found}
    end
  end

  def audio_library(conn, %{"nickname" => nickname}) do
    with %User{} = library <- AudioLibrary.get_local_by_nickname(nickname) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> put_view(UserView)
      |> render("activity_collection.json", %{
        iri: "#{library.ap_id}/library",
        total_items: AudioLibrary.item_count(library)
      })
    else
      nil ->
        {:error, :not_found}
    end
  end

  # Collection roots are commonly fetched in synchronized discovery bursts.
  # Cachex Courier collapses concurrent misses in production while this short
  # TTL keeps totalItems close to the exact visibility-aware database count.
  defp outbox_total(%User{} = user, reading_user) do
    key = {:activity_pub_outbox_total, user.id, outbox_reader_id(reading_user)}

    case @cachex.fetch(:web_resp_cache, key, fn _key ->
           result = calculate_outbox_total(user, reading_user)

           expiry =
             if match?({:error, :outbox_total_unavailable}, result),
               do: @outbox_total_failure_ttl,
               else: @outbox_total_cache_ttl

           {:commit, result, expire: expiry}
         end) do
      {status, total_items}
      when status in [:ok, :commit, :ignore] and is_integer(total_items) and total_items >= 0 ->
        total_items

      {status, {:error, :outbox_total_unavailable} = failure}
      when status in [:ok, :commit, :ignore] ->
        failure

      {:error, :no_cache} ->
        Logger.debug("Outbox total cache unavailable: :no_cache")
        calculate_outbox_total(user, reading_user)

      {:error, _reason} ->
        # Courier delivers the same callback exception to every waiter. Retrying
        # here would turn one failed count into a concurrent query per request.
        # Worker exits use this path too. Only a missing cache permits fallback;
        # do not log cached payloads or SQL parameters with this diagnostic.
        Logger.warning("Outbox total loader failed for actor #{user.id}")
        {:error, :outbox_total_unavailable}

      _unexpected ->
        Logger.warning("Invalid outbox total cache result for actor #{user.id}")
        {:error, :outbox_total_unavailable}
    end
  end

  defp calculate_outbox_total(user, reading_user) do
    user
    |> ActivityPub.count_user_activities(reading_user, %{include_poll_votes: true})
  rescue
    error ->
      # The loader commits this small failure marker for the same short TTL as
      # a total. Peers see a retryable response, never a fabricated empty count.
      Logger.warning(
        "Outbox total calculation failed for actor #{user.id} (#{inspect(error.__struct__)})"
      )

      {:error, :outbox_total_unavailable}
  catch
    kind, _reason when kind in [:exit, :throw] ->
      Logger.warning("Outbox total calculation #{kind} for actor #{user.id}")
      {:error, :outbox_total_unavailable}
  end

  defp outbox_reader_id(%User{id: id}), do: id
  defp outbox_reader_id(_reading_user), do: nil

  def inbox(conn, params) do
    if JSONSafety.storable?(params) do
      case InboxRecipient.resolve(conn) do
        {:ok, recipient} ->
          # Routing belongs to the URL, never to an ActivityStreams payload or
          # query parameter. Keep its identity outside the persisted document.
          conn = assign(conn, :inbox_recipient, recipient)

          params =
            params
            |> Map.delete("nickname")
            |> maybe_set_signature_actor_for_feature_request(conn)

          do_inbox(conn, params)

        {:error, :not_found} ->
          errors(conn, {:error, :not_found})

        {:error, :inactive_inbox_recipient} ->
          conn
          |> put_status(:bad_request)
          |> json("error, inactive inbox recipient")
      end
    else
      conn
      |> put_status(:bad_request)
      |> json("error, invalid ActivityPub JSON")
    end
  end

  # FEP-7aa9 permits FeatureRequest without an actor. The HTTP signature plug
  # has already authenticated this request, so use its resolved actor only when
  # the field is absent. Never rewrite a declared actor or other activity.
  defp maybe_set_signature_actor_for_feature_request(
         %{"type" => "FeatureRequest"} = params,
         %{assigns: %{valid_signature: true, actor_id: actor_id}}
       )
       when is_binary(actor_id) and actor_id != "" do
    case Map.fetch(params, "actor") do
      :error ->
        if feature_request_id_matches_signer_origin?(Map.get(params, "id"), actor_id) do
          Map.put(params, "actor", actor_id)
        else
          params
        end

      {:ok, _actor} ->
        params
    end
  end

  defp maybe_set_signature_actor_for_feature_request(params, _conn), do: params

  defp feature_request_id_matches_signer_origin?(request_id, signer_actor_id)
       when is_binary(request_id) and is_binary(signer_actor_id) do
    request_uri = URI.parse(request_id)
    signer_uri = URI.parse(signer_actor_id)

    with request_scheme when request_scheme in ["http", "https"] <- request_uri.scheme,
         signer_scheme when signer_scheme in ["http", "https"] <- signer_uri.scheme,
         request_host when is_binary(request_host) and request_host != "" <- request_uri.host,
         signer_host when is_binary(signer_host) and signer_host != "" <- signer_uri.host,
         true <- is_nil(request_uri.userinfo),
         true <- is_nil(signer_uri.userinfo),
         true <- String.downcase(request_scheme) == String.downcase(signer_scheme),
         true <- String.downcase(request_host) == String.downcase(signer_host),
         true <-
           feature_request_origin_port(request_uri) == feature_request_origin_port(signer_uri) do
      true
    else
      _other -> false
    end
  rescue
    URI.Error -> false
  end

  defp feature_request_id_matches_signer_origin?(_request_id, _signer_actor_id), do: false

  defp feature_request_origin_port(%URI{port: port}) when is_integer(port), do: port

  defp feature_request_origin_port(%URI{scheme: scheme}) when is_binary(scheme) do
    case String.downcase(scheme) do
      "https" -> 443
      "http" -> 80
      _other -> nil
    end
  end

  defp do_inbox(%{assigns: %{valid_signature: true, valid_host_header: false}} = conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json("error, host header mismatch")
  end

  defp do_inbox(
         %{
           assigns: %{
             valid_signature: true,
             valid_host_header: true,
             inbox_recipient: %User{local: true, is_active: true} = recipient
           }
         } = conn,
         params
       ) do
    params = Utils.normalize_params(params)

    with {:ok, %User{is_active: true} = actor} <- User.get_or_fetch_by_ap_id(params["actor"]),
         true <- Utils.recipient_in_message(recipient, actor, params),
         params <- Utils.maybe_splice_recipient(recipient.ap_id, params) do
      enqueue_inbox_activity(conn, params)
    else
      nil ->
        errors(conn, {:error, :not_found})

      {:error, _reason} ->
        conn
        |> put_status(:bad_request)
        |> json("error, could not fetch actor")

      false ->
        conn
        |> put_status(:bad_request)
        |> json("error, recipient not in message")

      _ ->
        conn
        |> put_status(:bad_request)
        |> json("Invalid request.")
    end
  end

  defp do_inbox(%{assigns: %{valid_signature: true, valid_host_header: true}} = conn, params) do
    enqueue_inbox_activity(conn, params)
  end

  defp do_inbox(%{assigns: %{valid_signature: true}} = conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json("error, host header mismatch")
  end

  defp do_inbox(%{assigns: %{valid_signature: false}} = conn, params) do
    with {:ok, _job} <-
           Federator.incoming_failed_signature_ap_doc(
             Map.merge(inbox_retry_context(conn), %{
               method: conn.method,
               req_headers: conn.req_headers,
               request_path: conn.request_path,
               params: params,
               query_string: conn.query_string
             })
           ) do
      json(conn, "ok")
    else
      {:error, reason} -> inbox_enqueue_error(conn, reason)
    end
  end

  # POST /relay/inbox -or- POST /internal/fetch/inbox
  defp do_inbox(conn, %{"type" => "Create"} = params) do
    if FederatingPlug.federating?() do
      post_inbox_relayed_create(conn, params)
    else
      conn
      |> put_status(403)
      |> json("Not federating")
    end
  end

  defp do_inbox(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json("error, missing HTTP Signature")
  end

  defp inbox_retry_context(conn) do
    conn
    |> InboxRecipient.request_context()
    |> Map.merge(InboxRequestContext.request_context(conn))
  end

  # The BEAM request process may end after this response, but Oban owns the
  # persisted activity from this point. An insertion error is not acceptance:
  # acknowledging it would prevent peers from retrying a lost delivery. Oban
  # uniqueness conflicts still return {:ok, job} for the already-durable work.
  defp enqueue_inbox_activity(conn, params) do
    with {:ok, _job} <-
           Federator.incoming_ap_doc(
             Map.merge(InboxRecipient.request_context(conn), %{
               params: params,
               req_headers: conn.req_headers
             })
           ) do
      Pleroma.Web.ActivityPub.FollowersSynchronization.maybe_enqueue(conn, params)
      Pleroma.Web.ActivityPub.BlockSynchronization.Inbound.maybe_enqueue(conn)

      Pleroma.Instances.record_delivery_inbound(conn.assigns[:actor_id],
        source: "activity_pub_inbox"
      )

      json(conn, "ok")
    else
      {:error, reason} -> inbox_enqueue_error(conn, reason)
    end
  end

  defp inbox_enqueue_error(conn, reason) do
    Logger.warning("ActivityPub inbox enqueue failed reason=#{inspect(LogSafe.reason(reason))}")

    conn
    |> put_resp_header("retry-after", Integer.to_string(@inbox_queue_retry_seconds))
    |> put_status(:service_unavailable)
    |> json("error, could not queue activity")
  end

  defp post_inbox_relayed_create(conn, %{"object" => %{"id" => object_id}})
       when is_binary(object_id) do
    Logger.debug(
      "Signature missing or not from author, relayed Create message, fetching object from source"
    )

    if Pleroma.HTTP.PublicAddress.public_url?(object_id) do
      case Fetcher.fetch_object_from_id(object_id) do
        {:ok, %Object{}} -> json(conn, "ok")
        result -> relayed_create_fetch_error(conn, object_id, result)
      end
    else
      conn
      |> put_status(:bad_request)
      |> json("error, relayed Create requires a public object id")
    end
  end

  defp post_inbox_relayed_create(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json("error, relayed Create requires an object id")
  end

  defp relayed_create_fetch_error(conn, object_id, result) do
    status =
      case result do
        {:error, :not_found} ->
          :not_found

        {:error, {:http, 404}} ->
          :not_found

        {:error, {:http, 410}} ->
          :gone

        {:error, :forbidden} ->
          :forbidden

        {:error, {:http, code}} when code in [401, 403] ->
          :forbidden

        {:reject, _reason} ->
          :forbidden

        {:error, {:reject, _reason}} ->
          :forbidden

        {:error, "Object containment failed."} ->
          :bad_request

        {:error, reason} when reason in [:invalid_address, :private_network_address] ->
          :bad_request

        _ ->
          :service_unavailable
      end

    message =
      "Relayed Create fetch failed " <>
        "object=#{Pleroma.Helpers.UriHelper.log_safe_url(object_id)} " <>
        "reason=#{inspect(LogSafe.reason(result))}"

    if status == :service_unavailable, do: Logger.warning(message), else: Logger.info(message)

    conn =
      if status == :service_unavailable do
        put_resp_header(conn, "retry-after", Integer.to_string(@relayed_fetch_retry_seconds))
      else
        conn
      end

    conn |> put_status(status) |> json("error, could not fetch relayed activity")
  end

  defp represent_service_actor(%User{} = user, conn) do
    conn
    |> put_resp_content_type("application/activity+json", nil)
    |> put_view(UserView)
    |> render(user_document_template(conn), %{user: user})
  end

  defp represent_service_actor(nil, _), do: {:error, :not_found}

  def relay(conn, _params) do
    Relay.get_actor()
    |> represent_service_actor(conn)
  end

  def internal_fetch(%Plug.Conn{host: host} = conn, _params) do
    host
    |> InternalFetchActor.configured_origin_for_host()
    |> InternalFetchActor.get_actor()
    |> represent_service_actor(conn)
  end

  @doc "Returns the authenticated user's ActivityPub User object or a 404 Not Found if non-authenticated"
  def whoami(%{assigns: %{user: %User{} = user}} = conn, _params) do
    conn
    |> put_resp_content_type("application/activity+json", nil)
    |> put_view(UserView)
    |> render("user.json", %{user: user})
  end

  def read_inbox(
        %{assigns: %{user: %User{nickname: nickname} = user}} = conn,
        %{"nickname" => nickname, "page" => page?} = params
      )
      when page? in [true, "true"] do
    params =
      params
      |> Map.drop(["nickname", "page"])
      |> Map.put("blocking_user", user)
      |> Map.put("user", user)
      |> Enum.reduce(%{}, fn {key, value}, acc ->
        try do
          Map.put(acc, String.to_existing_atom(key), value)
        rescue
          ArgumentError -> acc
        end
      end)

    activities =
      [user.ap_id | User.following(user)]
      |> ActivityPub.fetch_activities(params)
      |> Enum.reverse()

    conn
    |> put_resp_content_type("application/activity+json", nil)
    |> put_view(UserView)
    |> render("activity_collection_page.json", %{
      activities: activities,
      pagination: ControllerHelper.get_pagination_fields(conn, activities),
      iri: "#{user.ap_id}/inbox"
    })
  end

  def read_inbox(%{assigns: %{user: %User{nickname: nickname} = user}} = conn, %{
        "nickname" => nickname
      }) do
    conn
    |> put_resp_content_type("application/activity+json", nil)
    |> put_view(UserView)
    |> render("activity_collection.json", %{iri: "#{user.ap_id}/inbox"})
  end

  def read_inbox(%{assigns: %{user: %User{nickname: as_nickname}}} = conn, %{
        "nickname" => nickname
      }) do
    err =
      dgettext("errors", "can't read inbox of %{nickname} as %{as_nickname}",
        nickname: nickname,
        as_nickname: as_nickname
      )

    conn
    |> put_status(:forbidden)
    |> json(err)
  end

  defp fix_user_message(%User{ap_id: actor}, %{"type" => "Create", "object" => object} = activity)
       when is_map(object) do
    length =
      [object["content"], object["summary"], object["name"]]
      |> Enum.filter(&is_binary(&1))
      |> Enum.join("")
      |> String.length()

    limit = Config.get([:instance, :limit])

    if length <= limit do
      object =
        object
        |> Transmogrifier.strip_internal_fields()
        |> Map.put("attributedTo", actor)
        |> Map.put("actor", actor)
        |> Map.put("id", Utils.generate_object_id())

      {:ok, Map.put(activity, "object", object)}
    else
      {:error,
       dgettext(
         "errors",
         "Character limit (%{limit} characters) exceeded, contains %{length} characters",
         limit: limit,
         length: length
       )}
    end
  end

  defp fix_user_message(%User{}, %{"type" => "Delete", "object" => object} = activity) do
    # Reuse the central delete policy: configured message privileges and
    # explicit group moderation cannot be replaced by a coarse moderator flag.
    with %Object{} <- Object.normalize(object, fetch: false) do
      changeset =
        Pleroma.Web.ActivityPub.ObjectValidators.DeleteValidator.cast_and_validate(activity)

      cond do
        changeset.valid? -> {:ok, activity}
        Keyword.has_key?(changeset.errors, :actor) -> {:forbidden, "You can't delete this object"}
        true -> {:error, changeset}
      end
    else
      _ -> {:error, "No such object found"}
    end
  end

  defp fix_user_message(%User{}, activity) do
    {:ok, activity}
  end

  # Flag activities have a distinct server-to-server path today. C2S would
  # otherwise respond as if the report had been accepted while the pipeline
  # later fails validation because there is no Flag object validator.
  defp check_allowed_action(_, %{"type" => "Flag"}) do
    {:error, "Flag activities aren't currently supported in C2S"}
  end

  # Updating a local actor profile over C2S is not supported here. Reject it
  # explicitly instead of returning 201 for an update that silently fails later.
  defp check_allowed_action(%{ap_id: ap_id}, %{"type" => "Update", "object" => %{"id" => ap_id}}) do
    {:error, "Updating profile is not currently supported in C2S"}
  end

  defp check_allowed_action(_, %{"type" => "Create", "object" => %{"type" => "Note"}} = activity) do
    {:ok, activity}
  end

  defp check_allowed_action(_, %{"type" => "Create"}) do
    {:error, "Only Note creations are currently supported in C2S"}
  end

  defp check_allowed_action(_, activity), do: {:ok, activity}

  # Undo withdraws an existing activity, not a new interaction with its
  # target. Authorize the saved activity even if its target is now unavailable
  # or no longer visible, while never allowing another actor's withdrawal.
  defp validate_visibility(%User{} = user, %{"type" => "Undo", "object" => reference} = activity) do
    with {:ok, id} <- Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID.cast(reference),
         %Activity{data: original} <- Activity.get_by_ap_id(id),
         true <- original["actor"] == user.ap_id do
      {:ok, activity}
    else
      false -> {:forbidden, "You can't undo this activity"}
      _ -> {:error, "No such activity found"}
    end
  end

  defp validate_visibility(%User{} = user, %{"type" => type, "object" => object} = activity) do
    with {_, %Object{} = normalized_object} <-
           {:normalize, Object.normalize(object, fetch: false)},
         {_, true} <- {:visibility, Visibility.visible_for_user?(normalized_object, user)} do
      {:ok, activity}
    else
      {:normalize, _} ->
        if user.local and type == "Create" do
          {:ok, activity}
        else
          {:error, "No such object found"}
        end

      {:visibility, _} ->
        {:forbidden, "You can't interact with this object"}
    end
  end

  defp validate_visibility(_, activity), do: {:ok, activity}

  def update_outbox(
        %{assigns: %{user: %User{nickname: nickname, ap_id: actor} = user}} = conn,
        %{"nickname" => nickname} = params
      ) do
    params =
      params
      |> Map.drop(["nickname"])
      |> Map.put("id", Utils.generate_activity_id())
      |> Map.put("actor", actor)

    with {:ok, params} <- fix_user_message(user, params),
         {:ok, params} <- check_allowed_action(user, params),
         {:ok, params} <- validate_visibility(user, params),
         {:ok, activity, _} <- Pipeline.common_pipeline(params, local: true),
         %Activity{data: activity_data} <- Activity.normalize(activity) do
      conn
      |> put_status(:created)
      |> put_resp_header("location", activity_data["id"])
      |> json(activity_data)
    else
      {:forbidden, message} ->
        conn
        |> put_status(:forbidden)
        |> json(message)

      {:error, {:client_mutation_denied, reason}}
      when reason in [:unauthorized_group_collection_actor, :unauthorized_lock_actor] ->
        conn
        |> put_status(:forbidden)
        |> json("You can't modify this object or collection")

      {:error, %Ecto.Changeset{} = changeset} ->
        Logger.debug(fn ->
          "AP C2S validation rejected activity: #{inspect(changeset.errors)}"
        end)

        conn
        |> put_status(:bad_request)
        |> json("Bad Request")

      {:error, {:error, %Ecto.Changeset{} = changeset}} ->
        Logger.debug(fn ->
          "AP C2S validation rejected activity: #{inspect(changeset.errors)}"
        end)

        conn
        |> put_status(:bad_request)
        |> json("Bad Request")

      {:error, message} when is_binary(message) ->
        conn
        |> put_status(:bad_request)
        |> json(message)

      {:error, message} ->
        Logger.debug(fn -> "AP C2S validation rejected activity: #{inspect(message)}" end)

        conn
        |> put_status(:bad_request)
        |> json("Bad Request")

      e ->
        Logger.warning(fn -> "AP C2S: #{inspect(e)}" end)

        conn
        |> put_status(:bad_request)
        |> json("Bad Request")
    end
  end

  def update_outbox(%{assigns: %{user: %User{} = user}} = conn, %{"nickname" => nickname}) do
    err =
      dgettext("errors", "can't update outbox of %{nickname} as %{as_nickname}",
        nickname: nickname,
        as_nickname: user.nickname
      )

    conn
    |> put_status(:forbidden)
    |> json(err)
  end

  defp errors(conn, {:error, :not_found}) do
    conn
    |> put_status(:not_found)
    |> json(dgettext("errors", "Not found"))
  end

  defp errors(conn, _e) do
    conn
    |> put_status(:internal_server_error)
    |> json(dgettext("errors", "error"))
  end

  defp set_requester_reachable(
         %Plug.Conn{assigns: %{valid_signature: true, actor_id: actor_id}} = conn,
         _
       )
       when is_binary(actor_id) and actor_id != "" do
    Pleroma.Instances.set_reachable(actor_id)
    conn
  end

  defp set_requester_reachable(%Plug.Conn{} = conn, _), do: conn

  defp log_inbox_metadata(%{params: %{"actor" => actor, "type" => type}} = conn, _) do
    Logger.metadata(actor: actor, type: type)
    conn
  end

  defp log_inbox_metadata(conn, _), do: conn

  def upload_media(%{assigns: %{user: %User{} = user}} = conn, %{"file" => file} = data) do
    with {:ok, object} <-
           ActivityPub.upload(
             file,
             actor: User.ap_id(user),
             description: Map.get(data, "description")
           ) do
      conn
      |> put_status(:created)
      |> json(object.data)
    end
  end

  def pinned(conn, %{"nickname" => nickname}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> json(UserView.render("featured.json", %{user: user}))
    else
      nil ->
        {:error, :not_found}
    end
  end

  def moderators(conn, %{"nickname" => nickname}) do
    with %User{} = user <- User.get_cached_by_nickname(nickname) do
      conn
      |> put_resp_content_type("application/activity+json", nil)
      |> json(UserView.render("moderators.json", %{user: user}))
    else
      nil ->
        {:error, :not_found}
    end
  end
end

# end of activity_pub_controller.ex
