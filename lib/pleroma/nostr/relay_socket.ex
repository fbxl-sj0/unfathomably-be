# Unfathomably BE
# ----------------
#
# File: nostr/relay_socket.ex
#
# Purpose:
#   Implement bounded NIP-01 relay framing for local Nostr clients.
#
# Responsibilities:
#   - manage per-connection subscriptions and CLOSE requests
#   - accept signed events through the bridge authorization boundary
#   - answer REQ and COUNT from the verified event store
#   - push newly accepted events to matching subscriptions
#
# This file intentionally does NOT perform cryptography directly, open
# outbound relay connections, or retain global subscription state.

defmodule Pleroma.Nostr.RelaySocket do
  @behaviour WebSock

  alias Pleroma.Config
  alias Pleroma.Nostr
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelayAuth
  alias Pleroma.Nostr.RelayHub
  alias Pleroma.Nostr.RelayPublisher
  alias Pleroma.Nostr.RelayVisibility
  alias Pleroma.Nostr.Store

  @impl true
  def init(_state) do
    RelayHub.register_socket()
    challenge = RelayAuth.challenge()
    send(self(), {:nostr_auth_challenge, challenge})

    {:ok,
     %{
       subscriptions: %{},
       auth_challenge: challenge,
       authenticated_pubkeys: MapSet.new(),
       event_count: 0,
       event_window_started_at: System.monotonic_time(:millisecond)
     }}
  end

  @impl true
  def handle_in({payload, opcode: :text}, state) when is_binary(payload) do
    if byte_size(payload) <= max_event_bytes() do
      handle_message(Jason.decode(payload), state)
    else
      push_notice("error: message is too large", state)
    end
  end

  def handle_in({_payload, opcode: :binary}, state),
    do: push_notice("error: binary frames are not supported", state)

  @impl true
  def handle_info({:nostr_auth_challenge, challenge}, %{auth_challenge: challenge} = state),
    do: push(["AUTH", challenge], state)

  def handle_info({:nostr_event, event}, state) do
    relay_url =
      if RelayVisibility.group_event?(event) do
        case Store.get(event["id"]) do
          %{relay_url: relay_url} -> relay_url
          _ -> nil
        end
      end

    deliver_event(event, relay_url, state)
  end

  def handle_info({:nostr_event, event, relay_url}, state),
    do: deliver_event(event, relay_url, state)

  def handle_info(_message, state), do: {:ok, state}

  defp deliver_event(event, relay_url, state) do
    if RelayVisibility.allowed?(event, readers(state), relay_url) do
      messages =
        state.subscriptions
        |> Enum.filter(fn {_id, filters} -> Enum.any?(filters, &Protocol.matches?(event, &1)) end)
        |> Enum.map(fn {id, _filters} -> {:text, Jason.encode!(["EVENT", id, event])} end)

      if messages == [], do: {:ok, state}, else: {:push, messages, state}
    else
      {:ok, state}
    end
  end

  @impl true
  def terminate(_reason, _state), do: :ok

  defp handle_message({:ok, ["AUTH", event]}, state) when is_map(event) do
    case take_event_slot(state) do
      {:ok, state} ->
        authenticate(event, state)

      {:error, state} ->
        push(["OK", event["id"] || "", false, "rate-limited: too many events"], state)
    end
  end

  defp handle_message({:ok, ["EVENT", event]}, state) when is_map(event) do
    event_id = event["id"] || ""

    case take_event_slot(state) do
      {:ok, state} ->
        case Bridge.ingest_event(event, Nostr.relay_url(), :client) do
          {:ok, _event} ->
            RelayPublisher.publish(event)
            push(["OK", event_id, true, ""], state)

          {:error, prefix, reason} ->
            push(["OK", event_id, false, "#{prefix}: #{reason}"], state)
        end

      {:error, state} ->
        push(["OK", event_id, false, "rate-limited: too many events"], state)
    end
  end

  defp handle_message({:ok, ["REQ", subscription_id | filters]}, state)
       when is_binary(subscription_id) and byte_size(subscription_id) in 1..64 do
    cond do
      map_size(state.subscriptions) >= max_subscriptions() and
          not Map.has_key?(state.subscriptions, subscription_id) ->
        push(["CLOSED", subscription_id, "restricted: too many subscriptions"], state)

      true ->
        request_history(subscription_id, filters, state)
    end
  end

  defp handle_message({:ok, ["COUNT", subscription_id | filters]}, state)
       when is_binary(subscription_id) and byte_size(subscription_id) in 1..64 do
    case take_event_slot(state) do
      {:ok, state} ->
        count_history(subscription_id, filters, state)

      {:error, state} ->
        push(["CLOSED", subscription_id, "rate-limited: too many requests"], state)
    end
  end

  defp handle_message({:ok, ["CLOSE", subscription_id]}, state)
       when is_binary(subscription_id) do
    {:ok, %{state | subscriptions: Map.delete(state.subscriptions, subscription_id)}}
  end

  defp handle_message(_message, state), do: push_notice("error: invalid message", state)

  defp request_history(subscription_id, filters, state) do
    case take_event_slot(state) do
      {:ok, state} ->
        case Protocol.validate_filters(filters) do
          {:ok, filters} ->
            request_authorized_history(subscription_id, filters, state)

          _ ->
            close_subscription(subscription_id, "error: invalid filter", state)
        end

      {:error, state} ->
        close_subscription(subscription_id, "rate-limited: too many requests", state)
    end
  end

  defp request_authorized_history(subscription_id, filters, state) do
    if authentication_required?(filters, state) do
      close_subscription(
        subscription_id,
        "auth-required: authenticate to read private events",
        state
      )
    else
      events = Store.query(filters, readers(state))

      messages =
        Enum.map(events, fn event ->
          {:text, Jason.encode!(["EVENT", subscription_id, event.data])}
        end) ++ [{:text, Jason.encode!(["EOSE", subscription_id])}]

      {:push, messages,
       %{state | subscriptions: Map.put(state.subscriptions, subscription_id, filters)}}
    end
  end

  defp count_history(subscription_id, filters, state) do
    case Protocol.validate_filters(filters) do
      {:ok, filters} ->
        if authentication_required?(filters, state) do
          push(
            ["CLOSED", subscription_id, "auth-required: authenticate to read private events"],
            state
          )
        else
          events = Store.query(filters, readers(state))
          push(["COUNT", subscription_id, %{"count" => length(events)}], state)
        end

      _invalid ->
        push(["CLOSED", subscription_id, "error: invalid filter"], state)
    end
  end

  defp authenticate(event, state) do
    case RelayAuth.authenticate(event, state.auth_challenge, Nostr.relay_url()) do
      {:ok, pubkey} ->
        keys = readers(state)

        # Retain every accepted NIP-42 key. Reject excess keys instead of
        # silently replacing an identity that already owns subscriptions.
        if MapSet.size(keys) < 16 or MapSet.member?(keys, pubkey) do
          state = %{state | authenticated_pubkeys: MapSet.put(keys, pubkey)}
          push(["OK", event["id"], true, ""], state)
        else
          push(["OK", event["id"], false, "restricted: too many authenticated keys"], state)
        end

      _invalid ->
        push(
          ["OK", event["id"] || "", false, "invalid: connection-bound authentication failed"],
          state
        )
    end
  end

  defp readers(state), do: Map.get(state, :authenticated_pubkeys, MapSet.new())

  defp authentication_required?(filters, state) do
    MapSet.size(readers(state)) == 0 and RelayVisibility.private_only?(filters)
  end

  defp close_subscription(id, reason, state) do
    state = %{state | subscriptions: Map.delete(state.subscriptions, id)}
    push(["CLOSED", id, reason], state)
  end

  defp push_notice(message, state), do: push(["NOTICE", message], state)
  defp push(message, state), do: {:push, {:text, Jason.encode!(message)}, state}

  defp take_event_slot(state) do
    now = System.monotonic_time(:millisecond)

    state =
      if now - state.event_window_started_at >= 60_000 do
        %{state | event_count: 0, event_window_started_at: now}
      else
        state
      end

    if state.event_count < max_events_per_minute() do
      {:ok, %{state | event_count: state.event_count + 1}}
    else
      {:error, state}
    end
  end

  defp max_events_per_minute do
    case Config.get([Nostr, :max_events_per_minute], 120) do
      value when is_integer(value) and value in 1..10_000 -> value
      _ -> 120
    end
  end

  defp max_subscriptions do
    case Config.get([Nostr, :max_subscriptions], 20) do
      value when is_integer(value) and value > 0 -> value
      _ -> 20
    end
  end

  defp max_event_bytes do
    case Config.get([Nostr, :max_event_bytes], 65_536) do
      value when is_integer(value) and value > 0 -> value
      _ -> 65_536
    end
  end
end

# end of nostr/relay_socket.ex
