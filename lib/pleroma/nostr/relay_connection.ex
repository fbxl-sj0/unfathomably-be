# Unfathomably BE
# ----------------
#
# File: nostr/relay_connection.ex
#
# Purpose:
#   Maintain a bounded client WebSocket to one approved external Nostr relay.
#
# Responsibilities:
#   - subscribe only to mapped profiles and NIP-29 groups
#   - enqueue verified-size relay events for normal bridge ingestion
#   - publish bridge-signed events to the selected relay
#   - keep idle connections alive and reconnect with bounded backoff
#
# This file intentionally does NOT decide which relays are approved, translate
# events, or expose a local relay endpoint.

defmodule Pleroma.Nostr.RelayConnection do
  use WebSockex

  require Logger

  alias Pleroma.Config
  alias Pleroma.Nostr.RelayHub
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Workers.NostrIngestWorker

  def child_spec(relay_url) do
    %{
      id: {__MODULE__, relay_url},
      start: {__MODULE__, :start_link, [relay_url]},
      restart: :permanent
    }
  end

  def start_link(relay_url) do
    WebSockex.start_link(
      relay_url,
      __MODULE__,
      %{
        relay_url: relay_url,
        keepalive_timer: nil,
        subscription_count: 0,
        subscription_filters: nil,
        requests: %{}
      },
      name: via(relay_url),
      async: true,
      handle_initial_conn_failure: true
    )
  end

  def publish(relay_url, event), do: WebSockex.cast(via(relay_url), {:publish, event})

  def refresh(relay_url, filters) when is_list(filters),
    do: WebSockex.cast(via(relay_url), {:refresh, Enum.filter(filters, &is_map/1)})

  def request(relay_url, subscription_id, filters, recipient, timeout_ms)
      when is_binary(subscription_id) and is_list(filters) and is_pid(recipient) and
             is_integer(timeout_ms) do
    filters = Enum.filter(filters, &is_map/1)

    if filters == [] do
      {:error, :empty_filters}
    else
      WebSockex.cast(
        via(relay_url),
        {:request, subscription_id, filters, recipient, timeout_ms}
      )
    end
  rescue
    _ -> {:error, :not_connected}
  catch
    :exit, _reason -> {:error, :not_connected}
  end

  def request(_relay_url, _subscription_id, _filters, _recipient, _timeout_ms),
    do: {:error, :bad_request}

  @impl true
  def handle_connect(_connection_status, state) do
    Logger.info("Nostr relay connected to #{state.relay_url} as #{inspect(self())}",
      relay: state.relay_url
    )

    RelayManager.refresh_connection(state.relay_url)

    state =
      state
      |> cancel_keepalive()
      |> Map.merge(%{subscription_count: 0, subscription_filters: nil, requests: %{}})
      |> schedule_keepalive()

    {:ok, state}
  end

  @impl true
  def handle_frame({:text, payload}, state) when is_binary(payload) do
    if byte_size(payload) <= max_event_bytes() do
      case Jason.decode(payload) do
        {:ok, message} -> handle_message(message, state)
        _error -> :ok
      end
    end

    {:ok, state}
  end

  def handle_frame(_frame, state), do: {:ok, state}

  defp handle_message(["EVENT", subscription_id, event], state)
       when is_binary(subscription_id) and is_map(event) do
    case Map.get(state.requests, subscription_id) do
      %{recipient: recipient} ->
        send(recipient, {:nostr_relay_event, state.relay_url, subscription_id, event})

      nil ->
        NostrIngestWorker.enqueue_event(event, state.relay_url)
    end
  end

  defp handle_message(["EOSE", subscription_id], state) when is_binary(subscription_id) do
    case Map.get(state.requests, subscription_id) do
      %{recipient: recipient} ->
        send(recipient, {:nostr_relay_eose, state.relay_url, subscription_id, :complete})
        send(self(), {:close_request, subscription_id, :complete})

      nil ->
        :ok
    end
  end

  defp handle_message(["CLOSED", subscription_id, reason], state)
       when is_binary(subscription_id) and is_binary(reason) do
    case Map.get(state.requests, subscription_id) do
      %{recipient: recipient} ->
        send(
          recipient,
          {:nostr_relay_eose, state.relay_url, subscription_id, {:closed, reason}}
        )

        send(self(), {:drop_request, subscription_id})

      nil ->
        Logger.debug("Nostr relay subscription closed",
          relay: state.relay_url,
          subscription: subscription_id,
          reason: reason
        )
    end
  end

  defp handle_message(["OK", event_id, true, message], state)
       when is_binary(event_id) and is_binary(message) do
    Logger.debug("Nostr relay accepted event",
      relay: state.relay_url,
      event_id: event_id,
      reason: message
    )
  end

  defp handle_message(["OK", event_id, false, message], state)
       when is_binary(event_id) and is_binary(message) do
    Logger.warning("Nostr relay rejected event",
      relay: state.relay_url,
      event_id: event_id,
      reason: message
    )
  end

  defp handle_message(["AUTH", challenge], state) when is_binary(challenge) do
    Logger.debug("Nostr relay offered optional client authentication", relay: state.relay_url)
  end

  defp handle_message(["NOTICE", message], state) when is_binary(message) do
    Logger.debug("Nostr relay notice", relay: state.relay_url, reason: message)
  end

  defp handle_message(_message, _state), do: :ok

  @impl true
  def handle_cast({:publish, event}, state) do
    {:reply, {:text, Jason.encode!(["EVENT", event])}, state}
  end

  def handle_cast({:request, subscription_id, filters, recipient, timeout_ms}, state) do
    state = drop_request(state, subscription_id)
    timeout_ms = timeout_ms |> max(250) |> min(10_000)
    timer = Process.send_after(self(), {:close_request, subscription_id, :timeout}, timeout_ms)

    request = %{recipient: recipient, timer: timer}
    requests = Map.put(state.requests, subscription_id, request)
    frame = Jason.encode!(["REQ", subscription_id] ++ filters)

    {:reply, {:text, frame}, %{state | requests: requests}}
  end

  def handle_cast({:refresh, filters}, state) when is_list(filters) do
    if state.subscription_filters == filters do
      {:ok, state}
    else
      {:ok, schedule_subscriptions(state, filters)}
    end
  end

  @impl true
  def handle_info(:keepalive_ping, state) do
    {:reply, :ping, schedule_keepalive(state)}
  end

  def handle_info({:close_subscription, subscription_id}, state) do
    {:reply, {:text, Jason.encode!(["CLOSE", subscription_id])}, state}
  end

  def handle_info({:subscribe_filter, subscription_id, filter}, state) do
    {:reply, {:text, Jason.encode!(["REQ", subscription_id, filter])}, state}
  end

  def handle_info({:close_request, subscription_id, reason}, state) do
    case Map.pop(state.requests, subscription_id) do
      {nil, _requests} ->
        {:ok, state}

      {%{recipient: recipient, timer: timer}, requests} ->
        Process.cancel_timer(timer)

        if reason == :timeout do
          send(
            recipient,
            {:nostr_relay_eose, state.relay_url, subscription_id, :timeout}
          )
        end

        {:reply, {:text, Jason.encode!(["CLOSE", subscription_id])},
         %{state | requests: requests}}
    end
  end

  def handle_info({:drop_request, subscription_id}, state) do
    {:ok, drop_request(state, subscription_id)}
  end

  @impl true
  def handle_disconnect(status, state) do
    state = cancel_keepalive(state)

    Enum.each(state.requests, fn {subscription_id, %{recipient: recipient, timer: timer}} ->
      Process.cancel_timer(timer)

      send(
        recipient,
        {:nostr_relay_eose, state.relay_url, subscription_id, :disconnected}
      )
    end)

    reconnect_delay = reconnect_delay_ms(status)

    Logger.info(
      "Nostr relay #{inspect(self())} disconnected; reconnecting in #{reconnect_delay}ms",
      relay: state.relay_url,
      reason: inspect(Map.get(status, :reason), limit: 20, printable_limit: 500)
    )

    Process.sleep(reconnect_delay)

    {:reconnect, %{state | subscription_count: 0, subscription_filters: nil, requests: %{}}}
  end

  @impl true
  def terminate(reason, state) do
    Logger.info("Nostr relay process #{inspect(self())} terminating",
      relay: state.relay_url,
      reason: inspect(reason, limit: 20, printable_limit: 500)
    )
  end

  defp schedule_subscriptions(state, filters) do
    if state.subscription_count > 0 do
      Enum.each(0..(state.subscription_count - 1), fn index ->
        send(self(), {:close_subscription, subscription_id(index)})
      end)
    end

    filters
    |> Enum.with_index()
    |> Enum.each(fn {filter, index} ->
      send(self(), {:subscribe_filter, subscription_id(index), filter})
    end)

    %{
      state
      | subscription_count: length(filters),
        subscription_filters: filters
    }
  end

  defp subscription_id(index), do: "unfathomably-#{index}"

  defp drop_request(state, subscription_id) do
    case Map.pop(state.requests, subscription_id) do
      {nil, _requests} ->
        state

      {%{timer: timer}, requests} ->
        Process.cancel_timer(timer)
        %{state | requests: requests}
    end
  end

  defp schedule_keepalive(state) do
    state = cancel_keepalive(state)
    timer = Process.send_after(self(), :keepalive_ping, keepalive_interval_ms())
    %{state | keepalive_timer: timer}
  end

  defp cancel_keepalive(%{keepalive_timer: timer} = state) when is_reference(timer) do
    Process.cancel_timer(timer)
    %{state | keepalive_timer: nil}
  end

  defp cancel_keepalive(state), do: Map.put(state, :keepalive_timer, nil)

  defp reconnect_delay_ms(status) do
    attempt = status |> Map.get(:attempt_number, 1) |> max(1) |> min(7)
    base = bounded_config(:relay_reconnect_base_ms, 500, 100, 5_000)
    maximum = bounded_config(:relay_reconnect_max_ms, 30_000, base, 60_000)
    delay = min(base * Integer.pow(2, attempt - 1), maximum)
    jitter = :rand.uniform(max(div(delay, 5), 1)) - 1

    min(delay + jitter, maximum)
  end

  defp keepalive_interval_ms do
    bounded_config(:relay_keepalive_interval_ms, 25_000, 5_000, 60_000)
  end

  defp bounded_config(key, default, minimum, maximum) do
    case Config.get([Pleroma.Nostr, key], default) do
      value when is_integer(value) and value >= minimum and value <= maximum -> value
      _other -> default
    end
  end

  defp via(relay_url), do: RelayHub.process_via({:relay, relay_url})

  defp max_event_bytes do
    case Config.get([Pleroma.Nostr, :max_event_bytes], 65_536) do
      value when is_integer(value) and value > 0 -> value
      _ -> 65_536
    end
  end
end

# end of nostr/relay_connection.ex
