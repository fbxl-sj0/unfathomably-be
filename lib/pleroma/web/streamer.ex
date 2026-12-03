# Project: Unfathomably BE live stream dispatch
# File: streamer.ex
# Purpose: Authorize and fan out viewer-specific live stream events.
# Responsibilities: Topics, cluster dispatch, and current-recipient filtering.
# This file does not create activities or own websocket transport lifecycle.
#
# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Streamer do
  require Logger
  require Pleroma.Constants

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Chat.MessageReference
  alias Pleroma.Config
  alias Pleroma.Conversation.Participation
  alias Pleroma.FollowingRelationship
  alias Pleroma.Hashtag
  alias Pleroma.Marker
  alias Pleroma.Notification
  alias Pleroma.Notification.Policy
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.StreamerView

  @mix_env Mix.env()
  @registry Pleroma.Web.StreamerRegistry
  @cluster_topic "pleroma:streamer:v1"

  def registry, do: @registry
  def cluster_topic, do: @cluster_topic

  @public_streams Pleroma.Constants.public_streams()
  @local_streams ["public:local", "public:local:media"]
  @aggregate_target_streams ["user:groups", "user:sources"]
  @user_streams ["user", "user:notification", "direct", "user:pleroma_chat"] ++
                  @aggregate_target_streams
  @max_target_stream_identifier_bytes 2048

  @doc "Expands and authorizes a stream, and registers the process for streaming."
  @spec get_topic_and_add_socket(
          stream :: String.t(),
          User.t() | nil,
          Token.t() | nil,
          map() | nil
        ) ::
          {:ok, topic :: String.t()} | {:error, :bad_topic} | {:error, :unauthorized}
  def get_topic_and_add_socket(stream, user, oauth_token, params \\ %{}) do
    with {:ok, topic} <- get_topic(stream, user, oauth_token, params) do
      add_socket(topic, oauth_token)
    end
  end

  defp can_access_stream(user, oauth_token, kind) do
    with {_, true} <- {:restrict?, Config.restrict_unauthenticated_access?(:timelines, kind)},
         {_, %User{id: user_id}, %Token{user_id: user_id}} <- {:user, user, oauth_token},
         {_, true} <-
           {:scopes,
            OAuthScopesPlug.filter_descendants(["read:statuses"], oauth_token.scopes) != []} do
      true
    else
      {:restrict?, _} ->
        true

      _ ->
        false
    end
  end

  @doc "Expand and authorizes a stream"
  @spec get_topic(stream :: String.t() | nil, User.t() | nil, Token.t() | nil, map()) ::
          {:ok, topic :: String.t() | nil} | {:error, :bad_topic}
  def get_topic(stream, user, oauth_token, params \\ %{})

  def get_topic(nil = _stream, _user, _oauth_token, _params) do
    {:ok, nil}
  end

  # Allow all public steams if the instance allows unauthenticated access.
  # Otherwise, only allow users with valid oauth tokens.
  def get_topic(stream, user, oauth_token, _params) when stream in @public_streams do
    kind = if stream in @local_streams, do: :local, else: :federated

    if can_access_stream(user, oauth_token, kind) do
      {:ok, stream}
    else
      {:error, :unauthorized}
    end
  end

  # Allow all hashtags streams.
  def get_topic("hashtag", user, oauth_token, %{"tag" => tag} = _params) do
    if can_access_stream(user, oauth_token, :federated) do
      {:ok, "hashtag:" <> tag}
    else
      {:error, :unauthorized}
    end
  end

  # Allow remote instance streams.
  def get_topic("public:remote", user, oauth_token, %{"instance" => instance} = _params) do
    if can_access_stream(user, oauth_token, :federated) do
      {:ok, "public:remote:" <> instance}
    else
      {:error, :unauthorized}
    end
  end

  def get_topic("public:remote:media", user, oauth_token, %{"instance" => instance} = _params) do
    if can_access_stream(user, oauth_token, :federated) do
      {:ok, "public:remote:media:" <> instance}
    else
      {:error, :unauthorized}
    end
  end

  # Expand user streams.
  def get_topic(
        stream,
        %User{id: user_id} = user,
        %Token{user_id: user_id} = oauth_token,
        _params
      )
      when stream in @user_streams do
    # Note: "read" works for all user streams (not mentioning it since it's an ancestor scope)
    required_scopes =
      case stream do
        "user" -> ["read:statuses", "read:notifications"]
        "user:notification" -> ["read:notifications"]
        "user:pleroma_chat" -> ["read:chats"]
        _ -> ["read:statuses"]
      end

    if OAuthScopesPlug.filter_descendants(required_scopes, oauth_token.scopes) != required_scopes do
      {:error, :unauthorized}
    else
      {:ok, stream <> ":" <> to_string(user.id)}
    end
  end

  def get_topic("books:catalogue", %User{id: id}, %Token{user_id: id} = token, _params) do
    if OAuthScopesPlug.filter_descendants(["read:statuses"], token.scopes) == [] do
      {:error, :unauthorized}
    else
      {:ok, "books:catalogue"}
    end
  end

  def get_topic("books:catalogue", _user, _token, _params), do: {:error, :unauthorized}

  def get_topic("group:" <> id, user, oauth_token, params) do
    get_topic("group", user, oauth_token, Map.put(params, "group", id))
  end

  def get_topic("group", user, oauth_token, %{"group" => id}) when is_binary(id) do
    with {:ok, id} <- normalize_target_stream_identifier(id),
         true <- can_access_stream(user, oauth_token, :federated),
         {:ok, %User{id: group_id}} <- FederatedTarget.resolve_group(id) do
      {:ok, "group:" <> to_string(group_id)}
    else
      false -> {:error, :unauthorized}
      _ -> {:error, :bad_topic}
    end
  end

  def get_topic("group", _user, _oauth_token, _params), do: {:error, :bad_topic}

  def get_topic("source:" <> id, user, oauth_token, params) do
    get_topic("source", user, oauth_token, Map.put(params, "source", id))
  end

  def get_topic("source", user, oauth_token, %{"source" => id}) when is_binary(id) do
    with {:ok, id} <- normalize_target_stream_identifier(id),
         true <- can_access_stream(user, oauth_token, :federated),
         {:ok, %User{id: source_id}} <- FederatedTarget.resolve_source(id) do
      {:ok, "source:" <> to_string(source_id)}
    else
      false -> {:error, :unauthorized}
      _ -> {:error, :bad_topic}
    end
  end

  def get_topic("source", _user, _oauth_token, _params), do: {:error, :bad_topic}

  def get_topic(stream, _user, _oauth_token, _params) when stream in @user_streams do
    {:error, :unauthorized}
  end

  # List streams.
  def get_topic(
        "list",
        %User{id: user_id} = user,
        %Token{user_id: user_id} = oauth_token,
        %{"list" => id}
      ) do
    cond do
      # List management uses read:lists, but the live list feed delivers
      # statuses and follows the streaming API's read:statuses scope.
      OAuthScopesPlug.filter_descendants(["read:statuses"], oauth_token.scopes) == [] ->
        {:error, :unauthorized}

      Pleroma.List.get(id, user) ->
        {:ok, "list:" <> to_string(id)}

      true ->
        {:error, :bad_topic}
    end
  end

  def get_topic("list", _user, _oauth_token, _params) do
    {:error, :unauthorized}
  end

  def get_topic(_stream, _user, _oauth_token, _params) do
    {:error, :bad_topic}
  end

  defp normalize_target_stream_identifier(id) when is_binary(id) do
    if byte_size(id) <= @max_target_stream_identifier_bytes and String.valid?(id) do
      id = String.trim(id)

      if id == "" or String.contains?(id, <<0>>) do
        {:error, :bad_topic}
      else
        {:ok, id}
      end
    else
      {:error, :bad_topic}
    end
  end

  @doc "Registers the process for streaming. Use `get_topic/3` to get the full authorized topic."
  def add_socket(topic, oauth_token) do
    do_add_socket(topic, oauth_token)
  end

  def remove_socket(topic) do
    do_remove_socket(topic)
  end

  def stream(topics, items) do
    cluster_broadcast({:streamer_stream, node(), topics, items})
    do_stream_topics(topics, items)
  end

  def stream_from_cluster(topics, items) do
    do_stream_topics(topics, items)
  end

  @doc """
  Streams a viewer-specific status update to one user's authenticated tabs.

  Favourite state is part of the rendered status for the viewing user. It must
  therefore stay on that user's private stream rather than being broadcast as
  a public ActivityPub Update.
  """
  def stream_status_update(%User{id: user_id}, %Activity{} = activity) do
    cluster_broadcast({:streamer_status_update, node(), %User{id: user_id}, activity})
    stream_status_update_from_cluster(%User{id: user_id}, activity)
  end

  def stream_status_update_from_cluster(%User{id: user_id}, %Activity{} = activity) do
    topic = "user:#{user_id}"

    Registry.dispatch(@registry, topic, fn sockets ->
      Enum.each(sockets, fn
        {_pid, false} ->
          :ok

        {pid, _oauth_token_id} ->
          send(pid, {:render_with_user, StreamerView, "status_update.json", activity, topic})
      end)
    end)

    :ok
  end

  def filtered_by_user?(user, item, streamed_type \\ :activity)

  def filtered_by_user?(%User{} = user, %Activity{} = item, streamed_type) do
    %{block: blocked_ap_ids, mute: muted_ap_ids, reblog_mute: reblog_muted_ap_ids} =
      User.outgoing_relationships_ap_ids(user, [:block, :mute, :reblog_mute])

    recipient_blocks = MapSet.new(blocked_ap_ids ++ muted_ap_ids)
    recipients = MapSet.new(item.recipients)

    following_ap_ids =
      if user.domain_blocks == [], do: [], else: User.get_cached_user_friends_ap_ids(user)

    with parent <- Object.normalize(item, fetch: false) || item,
         item_actor when is_binary(item_actor) <- item.actor,
         parent_actor when is_binary(parent_actor) <- parent.data["actor"],
         true <- Enum.all?([blocked_ap_ids, muted_ap_ids], &(item.actor not in &1)),
         true <- item.data["type"] != "Announce" || item.actor not in reblog_muted_ap_ids,
         true <-
           !(streamed_type == :activity && item.data["type"] == "Announce" &&
               parent.data["actor"] == user.ap_id),
         true <- Enum.all?([blocked_ap_ids, muted_ap_ids], &(parent.data["actor"] not in &1)),
         true <- MapSet.disjoint?(recipients, recipient_blocks),
         false <-
           item_actor not in following_ap_ids and
             User.blocks_domain?(user, item_actor),
         false <-
           parent_actor not in following_ap_ids and
             User.blocks_domain?(user, parent_actor),
         true <- thread_containment(item, user),
         false <- CommonAPI.thread_muted?(user, parent) do
      false
    else
      _ -> true
    end
  end

  def filtered_by_user?(%User{id: user_id}, %Notification{user_id: user_id} = notification, _) do
    # An account switch or a role change can happen while a render message is
    # waiting in the socket mailbox. Check ownership and current recipient state
    # at consumption time, not only when the producer emitted the notification.
    case Policy.authorize_delivery(notification) do
      {:ok, user} -> filtered_by_user?(user, notification.activity, :notification)
      _ -> true
    end
  end

  def filtered_by_user?(%User{}, %Notification{}, _), do: true

  defp do_stream("direct", item) do
    recipient_topics =
      item
      |> User.get_recipients_from_activity()
      |> Enum.map(fn %{id: id} -> "direct:#{id}" end)

    Enum.each(recipient_topics, fn user_topic ->
      Logger.debug("Trying to push direct message to #{user_topic}\n\n")
      push_to_socket(user_topic, item)
    end)
  end

  defp do_stream("follow_relationship", item) do
    user_topic = "user:#{item.follower.id}"
    text = StreamerView.render("follow_relationships_update.json", item, user_topic)

    Logger.debug("Trying to push follow relationship update to #{user_topic}\n\n")

    dispatch_private_event(user_topic, item.follower.id, ["read:follows"], fn pid ->
      send(pid, {:text, text})
    end)
  end

  defp do_stream("participation", participation) do
    user_topic = "direct:#{participation.user_id}"
    Logger.debug("Trying to push a conversation participation to #{user_topic}\n\n")

    push_to_socket(user_topic, participation)
  end

  defp do_stream("list", item) do
    # filter the recipient list if the activity is not public, see #270.
    recipient_lists =
      case Visibility.is_public?(item) do
        true ->
          Pleroma.List.get_lists_from_activity(item)

        _ ->
          item
          |> Pleroma.List.get_lists_from_activity()
          |> Enum.filter(fn list ->
            owner = User.get_cached_by_id(list.user_id)

            Visibility.visible_for_user?(item, owner)
          end)
      end

    recipient_topics =
      recipient_lists
      |> Enum.map(fn %{id: id} -> "list:#{id}" end)

    Enum.each(recipient_topics, fn list_topic ->
      Logger.debug("Trying to push message to #{list_topic}\n\n")
      push_to_socket(list_topic, item)
    end)
  end

  defp do_stream(topic, %Notification{} = item)
       when topic in ["user", "user:notification"] do
    with {:ok, _user} <- Policy.authorize_delivery(item) do
      user_topic = "#{topic}:#{item.user_id}"

      dispatch_private_event(user_topic, item.user_id, ["read:notifications"], fn pid ->
        send(pid, {:render_with_user, StreamerView, "notification.json", item, user_topic})
      end)
    end
  end

  defp do_stream(topic, {user, %MessageReference{} = cm_ref})
       when topic in ["user", "user:pleroma_chat"] do
    topic = "#{topic}:#{user.id}"

    text = StreamerView.render("chat_update.json", %{chat_message_reference: cm_ref}, topic)

    dispatch_private_event(topic, user.id, ["read:chats"], fn pid ->
      send(pid, {:text, text})
    end)
  end

  defp do_stream(topic, %Marker{} = marker) do
    Registry.dispatch(@registry, "#{topic}:#{marker.user_id}", fn list ->
      Enum.each(list, fn {pid, _auth} ->
        text = StreamerView.render("marker.json", marker)

        send(pid, {:text, text})
      end)
    end)
  end

  defp do_stream("user", %Activity{} = item) do
    Logger.debug("Trying to push to users")

    recipient_topics =
      item
      |> User.get_recipients_from_activity()
      |> Enum.map(fn %{id: id} -> "user:#{id}" end)

    hashtag_recipients =
      if Pleroma.Constants.as_public() in item.recipients do
        item
        |> Hashtag.get_recipients_for_activity()
        |> Enum.map(fn id -> "user:#{id}" end)
      else
        []
      end

    all_recipients = Enum.uniq(recipient_topics ++ hashtag_recipients)

    Enum.each(all_recipients, fn topic ->
      push_to_socket(topic, item)
    end)
  end

  defp do_stream("group:" <> group_id = topic, %Activity{} = item) do
    stream_followed_target("user:groups", group_id, item)
    stream_target(topic, item)
  end

  defp do_stream("source:" <> source_id = topic, %Activity{} = item) do
    stream_followed_target("user:sources", source_id, item)
    stream_target(topic, item)
  end

  defp do_stream("books:catalogue" = topic, :book_catalogue_changed) do
    # The invalidation carries no IDs or content. REST remains authoritative
    # for each reader's visibility, blocks, ownership and current search.
    text = Jason.encode!(%{event: "book_catalogue.changed", payload: "{}"})

    Registry.dispatch(@registry, topic, fn sockets ->
      Enum.each(sockets, fn
        {_pid, false} -> :ok
        {pid, _token_id} -> send(pid, {:text, text})
      end)
    end)
  end

  defp do_stream(topic, item) do
    stream_target(topic, item)
  end

  defp stream_target(topic, item) do
    Logger.debug("Trying to push to #{topic}")
    Logger.debug("Pushing item to #{topic}")
    push_to_socket(topic, item)
  end

  defp stream_followed_target(user_stream, target_id, %Activity{} = item)
       when is_binary(target_id) do
    if aggregate_target_item?(item) do
      target_id
      |> local_follower_ids()
      |> Enum.each(fn user_id ->
        push_to_socket("#{user_stream}:#{user_id}", item)
      end)
    end
  end

  # Aggregate group and source feeds mirror their REST timelines, which contain
  # discussion roots rather than every reply in the target. Other activity
  # types still pass through so deletes and status lifecycle events retain their
  # existing streaming behavior.
  defp aggregate_target_item?(%Activity{data: %{"type" => type}} = item)
       when type in ["Create", "Announce"] do
    case Object.normalize(item, fetch: false) do
      %Object{data: data} when is_map(data) ->
        Map.get(data, "inReplyTo") in [nil, "", []]

      _ ->
        false
    end
  end

  defp aggregate_target_item?(%Activity{}), do: true

  # A combined stream is not consent to every private extension. Check the
  # current credentials before fanout, covering every registry consumer rather
  # than only WebSockets. Batch token reads; ordinary status frames do not use
  # this path or incur a query per post/socket.
  defp dispatch_private_event(topic, user_id, scopes, callback) do
    Registry.dispatch(@registry, topic, fn sockets ->
      ids =
        sockets
        |> Enum.map(fn {_pid, token_id} -> token_id end)
        |> Enum.filter(&(is_integer(&1) and &1 > 0))
        |> Enum.uniq()

      allowed =
        if ids == [] do
          MapSet.new()
        else
          now = NaiveDateTime.utc_now()

          from(token in Token,
            where: token.id in ^ids and token.user_id == ^user_id and token.valid_until >= ^now,
            select: {token.id, token.scopes}
          )
          |> Repo.all()
          |> Enum.filter(fn {_id, granted} ->
            is_list(granted) and Enum.all?(granted, &is_binary/1) and
              OAuthScopesPlug.filter_descendants(scopes, granted) == scopes
          end)
          |> MapSet.new(fn {id, _scopes} -> id end)
        end

      Enum.each(sockets, fn {pid, token_id} ->
        if MapSet.member?(allowed, token_id), do: callback.(pid)
      end)
    end)
  end

  defp local_follower_ids(target_id) do
    FollowingRelationship
    |> join(:inner, [r], follower in User, on: r.follower_id == follower.id)
    |> where([r, follower], r.following_id == ^target_id and r.state == ^:follow_accept)
    |> where([_r, follower], follower.local == true and follower.is_active == true)
    |> select([_r, follower], follower.id)
    |> Repo.all()
  end

  defp push_to_socket(topic, %Participation{} = participation) do
    rendered = StreamerView.render("conversation.json", participation, topic)

    # The render boundary rechecks current DM visibility. A suppressed thread
    # is not a socket frame and must not become an unread/null conversation.
    if is_binary(rendered) do
      Registry.dispatch(Pleroma.Web.StreamerRegistry, topic, fn list ->
        Enum.each(list, fn {pid, _} -> send(pid, {:text, rendered}) end)
      end)
    end
  end

  defp push_to_socket(topic, %Activity{
         data: %{"type" => "Delete", "deleted_activity_id" => deleted_activity_id}
       }) do
    rendered = Jason.encode!(%{event: "delete", payload: to_string(deleted_activity_id)})

    Registry.dispatch(@registry, topic, fn list ->
      Enum.each(list, fn {pid, _} ->
        send(pid, {:text, rendered})
      end)
    end)
  end

  defp push_to_socket(_topic, %Activity{data: %{"type" => "Delete"}}), do: :noop

  defp push_to_socket(topic, %Activity{data: %{"type" => "Update"}} = item) do
    case Pleroma.Activity.get_create_by_object_ap_id(item.object.data["id"]) do
      %Activity{} = create_activity ->
        create_activity = Map.put(create_activity, :object, item.object)
        anon_render = StreamerView.render("status_update.json", create_activity, topic)

        dispatch_status(topic, create_activity, "status_update.json", anon_render)

      nil ->
        :noop
    end
  end

  defp push_to_socket(topic, item) do
    Registry.dispatch(@registry, topic, fn list ->
      anon_render =
        anonymous_status(list, item, topic)

      Enum.each(list, &send_status(&1, item, topic, "update.json", anon_render))
    end)
  end

  defp dispatch_status(topic, item, template, anon_render) do
    Registry.dispatch(@registry, topic, fn sockets ->
      Enum.each(sockets, &send_status(&1, item, topic, template, anon_render))
    end)
  end

  defp send_status({pid, auth?}, item, topic, template, anon_render) do
    if auth? do
      send(pid, {:render_with_user, StreamerView, template, item, topic})
    else
      send_anonymous_status(pid, anon_render)
    end
  end

  defp send_anonymous_status(pid, rendered) when is_binary(rendered),
    do: send(pid, {:text, rendered})

  defp send_anonymous_status(_pid, _rendered), do: :ok

  defp thread_containment(_activity, %User{skip_thread_containment: true}), do: true

  defp thread_containment(activity, user) do
    if Config.get([:instance, :skip_thread_containment]) do
      true
    else
      ActivityPub.contain_activity(activity, user)
    end
  end

  def close_streams_by_oauth_token(oauth_token) do
    cluster_broadcast({:streamer_close_token, node(), oauth_token})
    do_close_streams_by_oauth_token(oauth_token)
  end

  def close_streams_from_cluster(oauth_token) do
    do_close_streams_by_oauth_token(oauth_token)
  end

  def close_streams_by_user(%User{id: user_id}) do
    user_id
    |> Token.Query.get_by_user()
    |> Repo.all()
    |> Enum.each(&close_streams_by_oauth_token/1)

    :ok
  end

  defp register_socket(topic, oauth_token) do
    oauth_token_id = if oauth_token, do: oauth_token.id, else: false
    Registry.register(@registry, topic, oauth_token_id)
  end

  defp cluster_broadcast(message) do
    if Process.whereis(Pleroma.PubSub) do
      Phoenix.PubSub.broadcast(Pleroma.PubSub, @cluster_topic, message)
    else
      :ok
    end
  catch
    :exit, reason ->
      Logger.debug("Unable to broadcast clustered stream event: #{inspect(reason)}")
      :ok
  end

  defp stream_topics(topics, items) do
    for topic <- List.wrap(topics), item <- List.wrap(items) do
      spawn_streamer(topic, item)
    end
  end

  @streamer_database_retry_delay 250
  @streamer_database_retries 1

  defp run_streamer(topic, item, retries_left) do
    do_stream(topic, item)
  rescue
    error in ArgumentError ->
      # A restarted registry may already exist by the time this rescue runs.
      # Retry once against that replacement; if it is still down, its sockets
      # are gone too. Unrelated argument errors must still reach the caller.
      cond do
        Exception.message(error) != "unknown registry: #{inspect(@registry)}" ->
          reraise error, __STACKTRACE__

        retries_left > 0 and streamer_registry_started?() ->
          run_streamer(topic, item, retries_left - 1)

        true ->
          :ok
      end

    _error in DBConnection.ConnectionError ->
      if retries_left > 0 do
        Process.sleep(@streamer_database_retry_delay)
        run_streamer(topic, item, retries_left - 1)
      else
        Logger.warning(
          "Skipping #{topic} stream delivery because the database pool remained unavailable"
        )

        :ok
      end
  end

  if @mix_env == :test do
    @test_streamer_table :pleroma_streamer_test_workers

    def wait_for_test_streams(_owner, timeout \\ 5000) do
      ensure_test_streamer_table()

      deadline = System.monotonic_time(:millisecond) + timeout
      drain_test_streamers(deadline)
    end

    defp drain_test_streamers(deadline) do
      entries = :ets.tab2list(@test_streamer_table)

      Enum.each(entries, &:ets.delete_object(@test_streamer_table, &1))

      entries
      |> Enum.map(fn {_owner, pid} -> pid end)
      |> Enum.uniq()
      |> Enum.each(fn pid ->
        remaining = max(deadline - System.monotonic_time(:millisecond), 0)
        ref = Process.monitor(pid)

        receive do
          {:DOWN, ^ref, :process, ^pid, _} -> :ok
        after
          remaining ->
            Process.demonitor(ref, [:flush])
        end
      end)

      if System.monotonic_time(:millisecond) < deadline do
        # A worker may be registered by another test-owned process while the
        # previous snapshot is being drained. Require a short quiet period so
        # that late registration cannot be erased without being observed.
        Process.sleep(10)

        case :ets.tab2list(@test_streamer_table) do
          [] -> :ok
          _entries -> drain_test_streamers(deadline)
        end
      else
        :ets.delete_all_objects(@test_streamer_table)
        :ok
      end
    end

    defp spawn_streamer(topic, item) do
      observer = Application.get_env(:pleroma, :streamer_test_observer)

      if is_atom(observer) and not is_nil(observer) and Process.whereis(observer) do
        spawn_observed_test_streamer(Process.whereis(observer), topic, item)
      else
        owner = self()

        pid =
          spawn(fn ->
            try do
              run_streamer(topic, item, @streamer_database_retries)
            rescue
              _ -> :ok
            catch
              _, _ -> :ok
            end
          end)

        track_test_streamer(owner, pid)
        pid
      end
    end

    defp spawn_observed_test_streamer(observer, topic, item) do
      # Register the monitor before releasing work. The observer is supervised,
      # unlike the transient RPC caller/legacy ETS owner on a private peer.
      pid =
        spawn(fn ->
          receive do
            :run -> :ok
          after
            5_000 -> exit(:qualification_worker_not_released)
          end

          outcome =
            try do
              run_streamer(topic, item, @streamer_database_retries)
              :ok
            rescue
              exception -> {:error, Exception.message(exception)}
            catch
              kind, reason -> {:error, {kind, reason}}
            end

          GenServer.cast(observer, {:finished, self(), outcome})
        end)

      :ok = GenServer.call(observer, {:track, pid}, 5_000)
      send(pid, :run)
      pid
    end

    defp track_test_streamer(owner, pid) do
      ensure_test_streamer_table()
      :ets.insert(@test_streamer_table, {owner, pid})
    end

    defp ensure_test_streamer_table do
      case :ets.whereis(@test_streamer_table) do
        :undefined ->
          try do
            :ets.new(@test_streamer_table, [:named_table, :public, :bag])
          rescue
            ArgumentError -> :ok
          end

        _ ->
          :ok
      end
    end
  else
    defp spawn_streamer(topic, item) do
      spawn(fn -> run_streamer(topic, item, @streamer_database_retries) end)
    end
  end

  defp close_streams(oauth_token) do
    @registry
    |> Registry.select([
      {
        {:"$1", :"$2", :"$3"},
        [{:==, :"$3", oauth_token.id}],
        [:"$2"]
      }
    ])
    |> Enum.each(fn pid -> send(pid, :close) end)
  end

  defp streamer_registry_started? do
    case Process.whereis(@registry) do
      nil -> false
      pid -> Process.alive?(pid)
    end
  end

  if @mix_env == :benchmark do
    defp do_add_socket(topic, _oauth_token), do: {:ok, topic}
    defp do_remove_socket(_topic), do: :ok
    defp do_stream_topics(_topics, _items), do: :ok
    defp do_close_streams_by_oauth_token(_oauth_token), do: :ok
  else
    defp do_add_socket(topic, oauth_token) do
      if streamer_registry_started?(), do: register_socket(topic, oauth_token)
      {:ok, topic}
    end

    defp do_remove_socket(topic) do
      if streamer_registry_started?(), do: Registry.unregister(@registry, topic)
    end

    defp do_stream_topics(topics, items) do
      if streamer_registry_started?(), do: stream_topics(topics, items)
    end

    defp do_close_streams_by_oauth_token(oauth_token) do
      if streamer_registry_started?(), do: close_streams(oauth_token)
    end
  end

  # Streaming depends on whether the registry has been started.
  #
  # In dev and production, the streamer registry is part of the normal
  # supervision tree, so the runtime application config allows streaming
  # without a compile-time Mix environment branch. Tests and smoke stacks can
  # disable the registry in Pleroma.Application config while still allowing
  # individual tests to start the registry and exercise streaming behavior.
  def should_env_send? do
    application_config = Application.get_env(:pleroma, Pleroma.Application, [])

    if Keyword.get(application_config, :streamer_registry, false) do
      true
    else
      streamer_registry_started?()
    end
  end

  defp anonymous_status(list, item, topic) do
    if Enum.any?(list, fn {_pid, auth?} -> !auth? end) do
      StreamerView.render("update.json", item, topic)
    end
  end
end

# End of streamer.ex
