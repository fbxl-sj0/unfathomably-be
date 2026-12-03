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
  @moduledoc """
  Maintains subscriptions and bounded reconnects to one approved Nostr relay.
  """

  use WebSockex

  require Logger

  alias Pleroma.Config
  alias Pleroma.Nostr.RelayClientAuth
  alias Pleroma.Nostr.RelayHub
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Workers.NostrIngestWorker

  # A completed handshake is not evidence that a flapping relay recovered.
  # Require one minute of uninterrupted service before forgetting failures.
  @stable_connection_ms 60_000
  @max_reconnect_attempt 12
  # A missing challenge or acknowledgement must not strand a live inbox.
  @private_auth_timeout_ms 10_000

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
        connected_at: nil,
        reconnect_attempt: 0,
        keepalive_timer: nil,
        subscription_count: 0,
        subscription_filters: nil,
        requests: %{},
        auth: RelayClientAuth.new()
      },
      name: via(relay_url),
      async: true,
      handle_initial_conn_failure: true
    )
  end

  def publish(relay_url, event), do: WebSockex.cast(via(relay_url), {:publish, event})

  def refresh(relay_url, filters) when is_list(filters),
    do: WebSockex.cast(via(relay_url), {:refresh, normalize_filters(filters)})

  def request(relay_url, subscription_id, filters, recipient, timeout_ms)
      when is_binary(subscription_id) and is_list(filters) and is_pid(recipient) and
             is_integer(timeout_ms) do
    filters = normalize_filters(filters)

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

  defp normalize_filters(filters) do
    filters
    |> Enum.filter(&is_map/1)
    |> Enum.reject(fn filter -> Enum.any?(filter, &empty_selector_list?/1) end)
  end

  defp empty_selector_list?({key, []})
       when key in ["ids", "authors", "kinds", :ids, :authors, :kinds],
       do: true

  defp empty_selector_list?({key, []}) when is_binary(key), do: String.starts_with?(key, "#")

  defp empty_selector_list?({key, []}) when is_atom(key),
    do: String.starts_with?(Atom.to_string(key), "#")

  defp empty_selector_list?(_), do: false

  @impl true
  def handle_connect(_connection_status, state) do
    Logger.info("Nostr relay connected to #{state.relay_url} as #{inspect(self())}",
      relay: state.relay_url
    )

    RelayManager.refresh_connection(state.relay_url)

    state =
      state
      |> cancel_keepalive()
      |> Map.put(:connected_at, System.monotonic_time(:millisecond))
      |> Map.merge(%{
        subscription_count: 0,
        subscription_filters: nil,
        requests: %{},
        auth: RelayClientAuth.new()
      })
      |> schedule_keepalive()

    {:ok, state}
  end

  @impl true
  def handle_frame({:text, payload}, state) when is_binary(payload) do
    result =
      if byte_size(payload) <= max_event_bytes() do
        case Jason.decode(payload) do
          {:ok, message} -> handle_message(message, state)
          _error -> :ok
        end
      end

    case result do
      {:ok, next_state} -> {:ok, next_state}
      _effect -> {:ok, state}
    end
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
    if String.starts_with?(reason, "auth-required:") do
      request_private_auth(state, subscription_id, reason)
    else
      subscription_closed(state, subscription_id, reason)
    end
  end

  defp handle_message(["OK", event_id, accepted, message], state)
       when is_binary(event_id) and is_boolean(accepted) and is_binary(message) do
    case RelayClientAuth.acknowledge(auth_state(state), event_id, accepted) do
      {:ok, auth, ready, failed} ->
        Enum.each(ready, fn {id, waiter} ->
          send(self(), {:replay_private_subscription, id, waiter.filters, auth.challenge})
        end)

        state = Map.put(state, :auth, auth)
        {:ok, fail_private_waiters(state, failed, "auth-required: authentication rejected")}

      :unknown ->
        log_event_ack(state, event_id, accepted, message)
    end
  end

  defp handle_message(["AUTH", challenge], state) when is_binary(challenge) do
    with {:ok, auth} <- RelayClientAuth.challenge(auth_state(state), challenge),
         {:ok, auth, events} <- RelayClientAuth.prepare(auth, state.relay_url) do
      queue_auth_events(events, auth.challenge)
      {:ok, Map.put(state, :auth, auth)}
    else
      {:error, reason} ->
        Logger.warning("Nostr private relay authentication unavailable",
          relay: state.relay_url,
          reason: reason
        )

        auth = auth_state(state)
        state = Map.put(state, :auth, RelayClientAuth.invalidate(auth))

        {:ok,
         fail_private_waiters(
           state,
           Map.to_list(auth.waiting),
           "auth-required: authentication unavailable"
         )}
    end
  end

  defp handle_message(["NOTICE", message], state) when is_binary(message) do
    Logger.debug("Nostr relay notice", relay: state.relay_url, reason: message)
  end

  defp handle_message(_message, _state), do: :ok

  defp subscription_closed(state, subscription_id, reason) do
    case Map.get(state.requests, subscription_id) do
      %{recipient: recipient} ->
        send(recipient, {:nostr_relay_eose, state.relay_url, subscription_id, {:closed, reason}})
        send(self(), {:drop_request, subscription_id})

      nil ->
        Logger.debug("Nostr relay subscription closed",
          relay: state.relay_url,
          subscription: subscription_id,
          reason: reason
        )
    end
  end

  @impl true
  def handle_cast({:publish, event}, state) do
    {:reply, {:text, Jason.encode!(["EVENT", event])}, state}
  end

  def handle_cast({:request, subscription_id, filters, recipient, timeout_ms}, state) do
    state = drop_request(state, subscription_id)
    timeout_ms = timeout_ms |> max(250) |> min(10_000)
    timer = Process.send_after(self(), {:close_request, subscription_id, :timeout}, timeout_ms)

    request = %{recipient: recipient, timer: timer, filters: filters}
    requests = Map.put(state.requests, subscription_id, request)
    frame = Jason.encode!(["REQ", subscription_id] ++ filters)

    {:reply, {:text, frame}, %{state | requests: requests}}
  end

  def handle_cast({:refresh, filters}, state) when is_list(filters) do
    filters = normalize_filters(filters)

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
         Map.put(
           %{state | requests: requests},
           :auth,
           RelayClientAuth.drop(auth_state(state), subscription_id)
         )}
    end
  end

  def handle_info({:drop_request, subscription_id}, state) do
    {:ok, drop_request(state, subscription_id)}
  end

  def handle_info({:send_private_auth, event, challenge}, state) do
    auth = auth_state(state)

    filter = %{"kinds" => [1_059], "#p" => [event["pubkey"]]}

    if auth.challenge == challenge and Map.has_key?(auth.pending, event["id"]) and
         RelayClientAuth.readable?([filter]) do
      {:reply, {:text, Jason.encode!(["AUTH", event])}, state}
    else
      {:ok, state}
    end
  end

  def handle_info({:replay_private_subscription, id, filters, challenge}, state) do
    auth = auth_state(state)

    if auth.challenge == challenge and MapSet.member?(auth.replayed, id) and
         subscription_filters(state, id) == filters and RelayClientAuth.readable?(filters) do
      {:reply, {:text, Jason.encode!(["REQ", id] ++ filters)}, state}
    else
      {:ok, state}
    end
  end

  def handle_info({:private_auth_timeout, id, token}, state) do
    auth = auth_state(state)

    case Map.get(auth.waiting, id) do
      %{token: ^token} = waiter ->
        auth = %{auth | waiting: Map.delete(auth.waiting, id)}
        state = Map.put(state, :auth, auth)

        {:ok,
         fail_private_waiters(state, [{id, waiter}], "auth-required: authentication timed out")}

      _stale ->
        {:ok, state}
    end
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

    {reconnect_delay, state} = next_reconnect(status, state)

    Logger.info(
      "Nostr relay #{inspect(self())} disconnected; reconnecting in #{reconnect_delay}ms",
      relay: state.relay_url,
      reason: inspect(Map.get(status, :reason), limit: 20, printable_limit: 500)
    )

    Process.sleep(reconnect_delay)

    {:reconnect,
     Map.merge(state, %{
       subscription_count: 0,
       subscription_filters: nil,
       requests: %{},
       auth: RelayClientAuth.new()
     })}
  end

  @impl true
  def terminate(reason, state) do
    Logger.info("Nostr relay process #{inspect(self())} terminating",
      relay: state.relay_url,
      reason: inspect(reason, limit: 20, printable_limit: 500)
    )
  end

  defp schedule_subscriptions(state, filters) do
    auth = auth_state(state)

    auth =
      Enum.reduce(0..max(state.subscription_count - 1, 0), auth, fn index, auth ->
        RelayClientAuth.drop(auth, subscription_id(index))
      end)

    state = Map.put(state, :auth, auth)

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
    state = Map.put(state, :auth, RelayClientAuth.drop(auth_state(state), subscription_id))

    case Map.pop(state.requests, subscription_id) do
      {nil, _requests} ->
        state

      {%{timer: timer}, requests} ->
        Process.cancel_timer(timer)
        %{state | requests: requests}
    end
  end

  defp auth_state(state), do: Map.get(state, :auth, RelayClientAuth.new())

  # A remote challenge never selects an actor. Only a subscription already
  # installed by the bridge may name active local private-message recipients.
  defp request_private_auth(state, id, reason) do
    filters = subscription_filters(state, id)
    auth = auth_state(state)

    if match?(%{filters: ^filters}, Map.get(auth.waiting, id)) do
      {:ok, state}
    else
      prepare_private_auth(state, auth, id, filters, reason)
    end
  end

  defp prepare_private_auth(state, auth, id, filters, reason) do
    case RelayClientAuth.request(auth, state.relay_url, id, filters) do
      {:ready, auth, waiter} ->
        send(self(), {:replay_private_subscription, id, waiter.filters, auth.challenge})
        {:ok, Map.put(state, :auth, auth)}

      {:ok, auth, events} ->
        waiter = Map.fetch!(auth.waiting, id)

        Process.send_after(
          self(),
          {:private_auth_timeout, id, waiter.token},
          @private_auth_timeout_ms
        )

        queue_auth_events(events, auth.challenge)
        {:ok, Map.put(state, :auth, auth)}

      {:error, _unavailable} ->
        subscription_closed(state, id, reason)
    end
  end

  defp subscription_filters(state, id) do
    case Map.get(state.requests, id) do
      %{filters: filters} -> filters
      _other -> live_subscription_filters(state.subscription_filters, id)
    end
  end

  defp live_subscription_filters(filters, id) when is_list(filters) do
    case Enum.find(Enum.with_index(filters), fn {_filter, index} ->
           subscription_id(index) == id
         end) do
      {filter, _index} -> [filter]
      nil -> nil
    end
  end

  defp live_subscription_filters(_filters, _id), do: nil

  defp queue_auth_events(events, challenge) do
    Enum.each(events, &send(self(), {:send_private_auth, &1, challenge}))
  end

  defp fail_private_waiters(state, waiters, reason) do
    Enum.each(waiters, fn {id, _waiter} -> subscription_closed(state, id, reason) end)
    state
  end

  defp log_event_ack(state, id, true, message) do
    Logger.debug("Nostr relay accepted event",
      relay: state.relay_url,
      event_id: id,
      reason: message
    )
  end

  defp log_event_ack(state, id, false, message) do
    Logger.warning("Nostr relay rejected event",
      relay: state.relay_url,
      event_id: id,
      reason: message
    )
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

  @doc false
  def next_reconnect(status, state, now \\ System.monotonic_time(:millisecond)) do
    connected_at = Map.get(state, :connected_at)
    stable? = is_integer(connected_at) and now - connected_at >= @stable_connection_ms

    attempt =
      if stable? do
        1
      else
        max(Map.get(state, :reconnect_attempt, 0) + 1, Map.get(status, :attempt_number, 1))
      end
      |> max(1)
      |> min(@max_reconnect_attempt)

    base = bounded_config(:relay_reconnect_base_ms, 500, 100, 5_000)
    maximum = bounded_config(:relay_reconnect_max_ms, 900_000, base, 3_600_000)
    delay = min(base * Integer.pow(2, attempt - 1), maximum)
    jitter = :rand.uniform(max(div(delay, 5), 1)) - 1

    state = Map.merge(state, %{connected_at: nil, reconnect_attempt: attempt})
    {min(delay + jitter, maximum), state}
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
