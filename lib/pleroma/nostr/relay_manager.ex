# Unfathomably BE
# ----------------
#
# File: nostr/relay_manager.ex
#
# Purpose:
#   Keep outbound relay subscriptions aligned with followed bridge identities.
#
# Responsibilities:
#   - discover administrator-approved relay URLs from configuration and mappings
#   - start one bounded WebSocket connection per approved relay
#   - refresh subscriptions after identity or follow changes
#   - route signed events to their destination relay processes
#
# This file intentionally does NOT parse events, authorize relay clients, or
# implement reconnect transport details.

defmodule Pleroma.Nostr.RelayManager do
  use GenServer

  require Logger

  alias Pleroma.Config
  alias Pleroma.Nostr
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelayConnection
  alias Pleroma.Repo

  @supervisor Pleroma.Nostr.RelayConnectionSupervisor

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  def sync_now do
    # Subscriptions are a derived view of committed identities and follows.
    # An inner transaction returning is not enough: the manager's independent
    # SQL pool cannot see its rows yet. Coalesce this refresh until outer commit;
    # periodic reconciliation recovers a lost request, not an event publication.
    if Process.whereis(__MODULE__) do
      Repo.after_commit_cache({__MODULE__, :subscriptions}, fn ->
        if Process.whereis(__MODULE__), do: GenServer.cast(__MODULE__, :sync)
        :ok
      end)
    end

    :ok
  end

  def refresh_connection(relay_url) when is_binary(relay_url) do
    if Process.whereis(__MODULE__) do
      GenServer.cast(__MODULE__, {:refresh_connection, relay_url})
    end

    :ok
  end

  def publish(event, relays) when is_list(relays) do
    policy = Nostr.relay_policy()

    relays
    |> Enum.map(&Protocol.normalize_relay_url/1)
    |> Enum.filter(&Nostr.allowed_relay?(&1, policy))
    |> Enum.reject(&(&1 == policy.local))
    |> Enum.uniq()
    |> Enum.reduce_while(:ok, fn relay_url, :ok ->
      case Pleroma.Workers.NostrRelayPublishWorker.enqueue_delivery(event, relay_url) do
        {:ok, _job} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  def publish(_event, _relays), do: :ok

  @impl true
  def init(_opts) do
    send(self(), :sync)
    {:ok, %{refresh_timer: nil, refreshing: MapSet.new()}}
  end

  @impl true
  def handle_cast(:sync, %{refresh_timer: nil} = state) do
    timer = Process.send_after(self(), :refresh_subscriptions, refresh_debounce())
    {:noreply, %{state | refresh_timer: timer}}
  end

  def handle_cast(:sync, state), do: {:noreply, state}

  def handle_cast({:refresh_connection, relay_url}, state) do
    {:noreply, start_subscription_refresh(relay_url, state)}
  end

  @impl true
  def handle_info(:sync, state) do
    state = sync_relays(false, state)
    Process.send_after(self(), :sync, refresh_interval())
    {:noreply, state}
  end

  def handle_info(:refresh_subscriptions, state) do
    state = sync_relays(true, state)
    {:noreply, %{state | refresh_timer: nil}}
  end

  def handle_info({:subscription_filters, relay_url, result}, state) do
    state = %{state | refreshing: MapSet.delete(state.refreshing, relay_url)}

    case result do
      {:ok, filters} when is_list(filters) ->
        refresh_if_connected(relay_url, filters)

      {:error, reason} ->
        Logger.warning("Could not refresh Nostr relay subscriptions",
          relay: relay_url,
          reason: inspect(reason)
        )
    end

    {:noreply, state}
  end

  def ensure_connection(relay_url) do
    if Nostr.allowed_relay?(relay_url) and relay_url != Nostr.relay_url() do
      ensure_allowed_connection(relay_url)
    end

    :ok
  rescue
    _ -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp sync_relays(refresh_subscriptions?, state) do
    # Build one policy snapshot per reconciliation, rather than rebuilding and
    # normalizing every configured list for every relay. Do not cache across
    # reconciliations: administrator policy changes must take effect promptly.
    policy = Nostr.relay_policy()

    relays =
      Identity.all_relay_urls()
      |> Kernel.++(Nostr.configured_relays())
      |> Enum.map(&Protocol.normalize_relay_url/1)
      |> Enum.filter(&Nostr.allowed_relay?(&1, policy))
      |> Enum.reject(&(&1 == policy.local))
      |> Enum.uniq()

    Enum.reduce(relays, state, fn relay_url, state ->
      ensure_allowed_connection(relay_url)

      if refresh_subscriptions? do
        start_subscription_refresh(relay_url, state)
      else
        state
      end
    end)
  rescue
    _ -> state
  end

  defp ensure_allowed_connection(relay_url) do
    case Registry.lookup(Pleroma.Nostr.ProcessRegistry, {:relay, relay_url}) do
      [{_pid, _value}] ->
        :ok

      [] ->
        Logger.info("Starting missing Nostr relay connection", relay: relay_url)
        DynamicSupervisor.start_child(@supervisor, {RelayConnection, relay_url})
    end
  end

  defp start_subscription_refresh(relay_url, state) do
    if relay_connected?(relay_url) and not MapSet.member?(state.refreshing, relay_url) do
      manager = self()

      case Task.Supervisor.start_child(
             Pleroma.TaskSupervisor,
             subscription_refresh_task(manager, relay_url)
           ) do
        {:ok, _pid} ->
          %{state | refreshing: MapSet.put(state.refreshing, relay_url)}

        {:error, reason} ->
          Logger.warning("Could not start Nostr subscription refresh",
            relay: relay_url,
            reason: inspect(reason)
          )

          state
      end
    else
      state
    end
  end

  defp subscription_refresh_task(manager, relay_url) do
    fn -> refresh_subscription_filters(manager, relay_url) end
  end

  defp refresh_subscription_filters(manager, relay_url) do
    result =
      try do
        {:ok, Bridge.filters_for_relay(relay_url)}
      rescue
        exception -> {:error, Exception.message(exception)}
      catch
        kind, reason -> {:error, {kind, reason}}
      end

    send(manager, {:subscription_filters, relay_url, result})
  end

  defp relay_connected?(relay_url) do
    Registry.lookup(Pleroma.Nostr.ProcessRegistry, {:relay, relay_url}) != []
  rescue
    _ -> false
  catch
    :exit, _reason -> false
  end

  defp refresh_if_connected(relay_url, filters) do
    case Registry.lookup(Pleroma.Nostr.ProcessRegistry, {:relay, relay_url}) do
      [{_pid, _value}] -> RelayConnection.refresh(relay_url, filters)
      [] -> :ok
    end
  rescue
    _ -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp refresh_interval do
    case Config.get([Nostr, :relay_refresh_interval_ms], 60_000) do
      value when is_integer(value) and value >= 5_000 -> value
      _ -> 60_000
    end
  end

  defp refresh_debounce do
    case Config.get([Nostr, :relay_refresh_debounce_ms], 1_000) do
      value when is_integer(value) and value >= 250 and value <= 10_000 -> value
      _ -> 1_000
    end
  end
end

# end of nostr/relay_manager.ex
