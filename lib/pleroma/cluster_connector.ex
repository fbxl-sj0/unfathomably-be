# Unfathomably static cluster connector
#
# This process reconnects a bounded, operator-configured set of trusted BEAM
# peers. It does not perform service discovery or accept peer names from users.

defmodule Pleroma.ClusterConnector do
  @moduledoc """
  Maintains Erlang distribution links to configured application peers.

  PostgreSQL and media failover are deliberately outside this process. The
  connector exists so Phoenix PubSub can carry streaming events between
  application nodes after Erlang distribution has been configured securely.
  """

  use GenServer

  alias Pleroma.Config

  require Logger

  @default_interval 10_000
  @max_peers 16
  @max_peer_name_bytes 255

  def start_link(options \\ []) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    peers = configured_nodes()

    if peers != [] do
      :net_kernel.monitor_nodes(true)
      send(self(), :connect)
    end

    {:ok, %{peers: peers, states: %{}}}
  end

  @impl true
  def handle_info(:connect, state) do
    # A node-down event also requests an immediate connection attempt. Retire
    # the previous poll so each event cannot start another permanent timer loop.
    if timer = Map.get(state, :poll_timer), do: Process.cancel_timer(timer)

    states = connect_peers(state.peers, state.states)
    timer = Process.send_after(self(), :connect, reconnect_interval())
    {:noreply, state |> Map.put(:states, states) |> Map.put(:poll_timer, timer)}
  end

  def handle_info({:nodeup, peer}, state) do
    if peer in state.peers do
      previous = Map.get(state.states, peer)
      recovered = recover_peer_cache(previous)
      log_transition(peer, previous, recovered)
      {:noreply, %{state | states: Map.put(state.states, peer, recovered)}}
    else
      {:noreply, state}
    end
  end

  def handle_info({:nodedown, peer}, state) do
    if peer in state.peers do
      log_transition(peer, Map.get(state.states, peer), false)
      send(self(), :connect)
      {:noreply, %{state | states: Map.put(state.states, peer, false)}}
    else
      {:noreply, state}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  @spec configured_nodes() :: [node()]
  def configured_nodes do
    nodes = Config.get([__MODULE__, :nodes], [])

    nodes
    |> List.wrap()
    |> Enum.take(@max_peers)
    |> Enum.map(&normalize_peer/1)
    |> Enum.reject(&(is_nil(&1) or &1 == node()))
    |> Enum.uniq()
  end

  defp connect_peers(peers, previous_states) do
    if peers != [] and not Node.alive?() do
      Logger.error("Cluster peers are configured, but Erlang distribution is not started")
    end

    Enum.reduce(peers, previous_states, fn peer, states ->
      connected = peer in Node.list() or Node.connect(peer) == true
      previous = Map.get(states, peer)
      recovered = connected and recover_peer_cache(previous)
      log_transition(peer, previous, recovered)
      Map.put(states, peer, recovered)
    end)
  end

  defp recover_peer_cache(true), do: Pleroma.CacheRecovery.ready?()

  defp recover_peer_cache(_previous) do
    case Pleroma.CacheRecovery.recover() do
      :ok ->
        true

      error ->
        Logger.warning("Application peer cache recovery failed: #{inspect(error)}")
        false
    end
  end

  defp log_transition(_peer, state, state), do: :ok

  defp log_transition(peer, _previous, true) do
    Logger.info("Connected application cluster peer #{peer}")
  end

  defp log_transition(peer, _previous, false) do
    # Planned drains can briefly disconnect a peer. ClusterHealthMonitor owns
    # the warning and administrator alert if a configured peer stays down.
    Logger.info("Application cluster peer #{peer} is unavailable")
  end

  defp normalize_peer(peer) when is_atom(peer), do: peer

  defp normalize_peer(peer) when is_binary(peer) do
    if valid_peer_name?(peer) do
      String.to_atom(peer)
    else
      Logger.error("Ignoring invalid configured application cluster peer")
      nil
    end
  end

  defp normalize_peer(_peer) do
    Logger.error("Ignoring non-string application cluster peer")
    nil
  end

  defp valid_peer_name?(peer) do
    byte_size(peer) <= @max_peer_name_bytes and
      String.valid?(peer) and
      String.contains?(peer, "@") and
      not String.contains?(peer, [<<0>>, "\n", "\r"])
  end

  defp reconnect_interval do
    case Config.get([__MODULE__, :reconnect_interval], @default_interval) do
      value when is_integer(value) and value >= 1_000 -> value
      _ -> @default_interval
    end
  end
end

# end of lib/pleroma/cluster_connector.ex
