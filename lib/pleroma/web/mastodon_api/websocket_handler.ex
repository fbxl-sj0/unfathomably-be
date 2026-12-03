# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably websocket_handler.ex: Own authenticated stream subscriptions,
# ping scheduling and transport replies. This handler does not discover actors
# or render raw credentials and client payloads into diagnostic logs.

defmodule Pleroma.Web.MastodonAPI.WebsocketHandler do
  require Logger

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Plugs.OAuthPlug
  alias Pleroma.Web.Streamer
  alias Pleroma.Web.StreamerView

  @behaviour Phoenix.Socket.Transport

  # Client ping period.
  @tick :timer.seconds(30)

  # A multiplexed connection can own several timeline tabs, but must not grow
  # the streamer registry indefinitely with distinct list/tag/group topics.
  @max_topics 32

  # Bound both mailbox backlog and the event currently being handed to Cowboy.
  # The byte budget is an application-side estimate, not a TCP send-queue metric.
  @max_pending_messages 256

  @impl Phoenix.Socket.Transport
  def child_spec(_opts), do: :ignore

  # This only prepares the connection and is not in the process yet
  @impl Phoenix.Socket.Transport
  def connect(%{params: params} = transport_info) do
    with access_token <- find_access_token(transport_info),
         {:ok, user, oauth_token} <- authenticate_request(access_token),
         {:ok, topic} <-
           Streamer.get_topic(params["stream"], user, oauth_token, params) do
      topics =
        if topic do
          [topic]
        else
          []
        end

      state = %{
        user: user,
        topics: topics,
        oauth_token: oauth_token,
        count: 0,
        timer: nil
      }

      {:ok, state}
    else
      {:error, :bad_topic} ->
        Logger.debug("#{__MODULE__} bad topic #{inspect(params["stream"], printable_limit: 64)}")

        {:error, :bad_topic}

      {:error, :unauthorized} ->
        Logger.debug("#{__MODULE__} authentication error")
        {:error, :unauthorized}
    end
  end

  # All subscriptions/links and messages cannot be created
  # until the processed is launched with init/1
  @impl Phoenix.Socket.Transport
  def init(state) do
    Enum.each(state.topics, fn topic -> Streamer.add_socket(topic, state.oauth_token) end)

    timer = Process.send_after(self(), :ping, @tick)

    {:ok, Map.put(state, :timer, timer)}
  end

  @impl Phoenix.Socket.Transport
  def handle_in({text, [opcode: :text]}, state) do
    case Jason.decode(text) do
      {:ok, %{} = event} ->
        handle_client_event(event, state)

      _ ->
        Logger.error("#{__MODULE__} received non-JSON event (#{byte_size(text)} bytes)")
        {:ok, state}
    end
  end

  def handle_in(_frame, state) do
    Logger.error("#{__MODULE__} received unsupported websocket frame")
    {:ok, state}
  end

  @impl Phoenix.Socket.Transport
  def handle_info(message, state) do
    case Process.info(self(), :message_queue_len) do
      {:message_queue_len, queued} when queued > @max_pending_messages ->
        Logger.warning(
          "#{__MODULE__} closing slow websocket client with #{queued} queued messages"
        )

        {:stop, {:closed, ~c"stream client fell behind"}, state}

      {:message_queue_len, queued} when queued >= 0 ->
        case pending_queue_limit(message) do
          :ok ->
            dispatch_info(message, state)

          {:error, {:pending_bytes_exceeded, bytes, maximum}} ->
            Logger.warning(
              "#{__MODULE__} closing slow websocket client with #{queued} queued messages " <>
                "and #{bytes} pending bytes including the active event (limit #{maximum})"
            )

            {:stop, {:closed, ~c"stream client fell behind"}, state}

          {:error, :mailbox_unavailable} ->
            Logger.warning(
              "#{__MODULE__} closing websocket client because its mailbox is unavailable"
            )

            {:stop, {:closed, ~c"stream client fell behind"}, state}
        end

      _ ->
        dispatch_info(message, state)
    end
  end

  defp pending_queue_limit(current_message) do
    case Process.info(self(), :messages) do
      {:messages, messages} ->
        Pleroma.Web.MastodonAPI.WebsocketQueueLimit.validate(messages, current_message)

      _ ->
        {:error, :mailbox_unavailable}
    end
  end

  defp dispatch_info({:render_with_user, view, template, item, topic}, state) do
    case User.get_cached_by_ap_id(state.user.ap_id) do
      %User{is_active: true} = user ->
        if Streamer.filtered_by_user?(user, item) do
          {:ok, state}
        else
          push_rendered(view.render(template, item, user, topic), %{state | user: user})
        end

      _ ->
        {:stop, {:closed, ~c"account is inactive"}, state}
    end
  end

  defp dispatch_info({:text, nil}, state), do: {:ok, state}

  defp dispatch_info({:text, text}, state) do
    {:push, {:text, text}, state}
  end

  defp dispatch_info(:ping, state) do
    if active_session?(state) do
      timer = Process.send_after(self(), :ping, @tick)
      {:push, {:ping, ""}, Map.put(state, :timer, timer)}
    else
      {:stop, {:closed, ~c"authentication expired"}, state}
    end
  end

  defp dispatch_info(:close, state) do
    {:stop, {:closed, ~c"connection closed by server"}, state}
  end

  defp dispatch_info(msg, state) do
    Logger.debug("#{__MODULE__} received info: #{inspect(msg)}")

    {:ok, state}
  end

  defp push_rendered(nil, state), do: {:ok, state}

  defp push_rendered(message, state) do
    case Pleroma.Web.MastodonAPI.WebsocketFrameLimit.validate(message) do
      :ok ->
        {:push, {:text, message}, state}

      {:error, {:frame_too_large, frame_bytes, max_frame_bytes}} ->
        Logger.warning(
          "Dropping oversized websocket frame (#{frame_bytes} bytes; limit #{max_frame_bytes} bytes)"
        )

        {:ok, state}

      {:error, :not_binary} ->
        {:ok, state}
    end
  end

  @impl Phoenix.Socket.Transport
  def terminate(reason, state) do
    if is_reference(state[:timer]), do: Process.cancel_timer(state.timer)

    Logger.debug(
      "#{__MODULE__} terminating websocket connection for user #{(state.user || %{id: "anonymous"}).id}, topics #{state.topics || "?"}: #{inspect(reason)})"
    )

    Enum.each(state.topics, fn topic -> Streamer.remove_socket(topic) end)
    :ok
  end

  # Public streams without authentication.
  defp authenticate_request(nil) do
    {:ok, nil, nil}
  end

  # Authenticated streams.
  defp authenticate_request(access_token) do
    with {:ok, %Token{user_id: user_id} = oauth_token} <- Token.get_by_token(access_token),
         false <- Token.is_expired?(oauth_token),
         user = %User{is_active: true} <- User.get_cached_by_id(user_id) do
      {:ok, user, oauth_token}
    else
      _ -> {:error, :unauthorized}
    end
  end

  @doc false
  def active_session?(%{user: nil, oauth_token: nil}), do: true

  def active_session?(%{user: %User{id: user_id}, oauth_token: %Token{id: token_id}}) do
    case Repo.get(Token, token_id) do
      %Token{user_id: ^user_id} = token ->
        not Token.is_expired?(token) and
          match?(%User{is_active: true}, User.get_cached_by_id(user_id))

      _ ->
        false
    end
  end

  def active_session?(_state), do: false

  defp handle_client_event(%{"type" => "subscribe", "stream" => _topic} = params, state) do
    with {_, {:ok, topic}} <-
           {:topic, Streamer.get_topic(params["stream"], state.user, state.oauth_token, params)},
         {_, true} <- {:valid_topic, is_binary(topic) and topic != ""},
         {_, false} <- {:subscribed, topic in state.topics},
         {_, true} <- {:capacity, length(state.topics) < @max_topics} do
      Streamer.add_socket(topic, state.oauth_token)

      message =
        StreamerView.render("pleroma_respond.json", %{type: "subscribe", result: "success"})

      {:reply, :ok, {:text, message}, %{state | topics: [topic | state.topics]}}
    else
      {:subscribed, true} ->
        message =
          StreamerView.render("pleroma_respond.json", %{type: "subscribe", result: "ignored"})

        {:reply, :error, {:text, message}, state}

      {:topic, {:error, error}} ->
        subscription_error(error, state)

      {:valid_topic, false} ->
        subscription_error(:bad_topic, state)

      {:capacity, false} ->
        subscription_error(:too_many_subscriptions, state)
    end
  end

  defp handle_client_event(%{"type" => "unsubscribe", "stream" => _topic} = params, state) do
    with {_, {:ok, topic}} <-
           {:topic, Streamer.get_topic(params["stream"], state.user, state.oauth_token, params)},
         {_, true} <- {:subscribed, topic in state.topics} do
      Streamer.remove_socket(topic)

      message =
        StreamerView.render("pleroma_respond.json", %{type: "unsubscribe", result: "success"})

      {:reply, :ok, {:text, message}, %{state | topics: List.delete(state.topics, topic)}}
    else
      {:subscribed, false} ->
        message =
          StreamerView.render("pleroma_respond.json", %{type: "unsubscribe", result: "ignored"})

        {:reply, :error, {:text, message}, state}

      {:topic, {:error, error}} ->
        message =
          StreamerView.render("pleroma_respond.json", %{
            type: "unsubscribe",
            result: "error",
            error: error
          })

        {:reply, :error, {:text, message}, state}
    end
  end

  defp handle_client_event(
         %{"type" => "pleroma:authenticate", "token" => access_token} = _params,
         state
       ) do
    with {:auth, nil, nil} <- {:auth, state.user, state.oauth_token},
         {:ok, user, oauth_token} <- authenticate_request(access_token) do
      message =
        StreamerView.render("pleroma_respond.json", %{
          type: "pleroma:authenticate",
          result: "success"
        })

      {:reply, :ok, {:text, message}, %{state | user: user, oauth_token: oauth_token}}
    else
      {:auth, _, _} ->
        message =
          StreamerView.render("pleroma_respond.json", %{
            type: "pleroma:authenticate",
            result: "error",
            error: :already_authenticated
          })

        {:reply, :error, {:text, message}, state}

      _ ->
        message =
          StreamerView.render("pleroma_respond.json", %{
            type: "pleroma:authenticate",
            result: "error",
            error: :unauthorized
          })

        {:reply, :error, {:text, message}, state}
    end
  end

  defp handle_client_event(params, state) do
    Logger.error("#{__MODULE__} received unknown event type: #{diagnostic_type(params["type"])}")

    {:ok, state}
  end

  defp diagnostic_type(type) when is_binary(type), do: inspect(type, printable_limit: 64)
  defp diagnostic_type(_type), do: "invalid"

  defp subscription_error(error, state) do
    message =
      StreamerView.render("pleroma_respond.json", %{
        type: "subscribe",
        result: "error",
        error: error
      })

    {:reply, :error, {:text, message}, state}
  end

  def handle_error(conn, :unauthorized) do
    Plug.Conn.send_resp(conn, 401, "Unauthorized")
  end

  def handle_error(conn, _reason) do
    Plug.Conn.send_resp(conn, 404, "Not Found")
  end

  defp find_access_token(%{connect_info: %{sec_websocket_headers: sec_headers}} = transport_info) do
    find_sec_websocket_protocol(sec_headers) || find_access_token_from_params(transport_info)
  end

  defp find_access_token(transport_info), do: find_access_token_from_params(transport_info)

  defp find_sec_websocket_protocol(sec_headers) do
    Enum.find_value(sec_headers, fn
      {"sec-websocket-protocol", protocols} -> protocols |> Plug.Conn.Utils.list() |> List.first()
      _ -> nil
    end)
  end

  defp find_access_token_from_params(%{params: %{"access_token" => token}}), do: token

  # Preserve existing subprotocol/query precedence. A header is a fallback
  # only when no explicit query credential owns the request, just as in REST.
  defp find_access_token_from_params(%{connect_info: %{authorization: [header]}}) do
    case OAuthPlug.fetch_token_from_header(header) do
      {:ok, token} -> token
      :no_token_found -> nil
    end
  end

  defp find_access_token_from_params(_), do: nil
end

# End of websocket_handler.ex
