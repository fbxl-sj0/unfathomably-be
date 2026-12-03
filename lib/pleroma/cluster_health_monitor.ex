# Unfathomably BE
# ----------------
#
# File: cluster_health_monitor.ex
#
# Purpose:
#   Turn sustained application-peer loss into a recoverable OTP alarm.
#
# Responsibilities:
#   - observe only operator-configured BEAM peers
#   - distinguish planned drain state from an unexpected disappearance
#   - bound planned-maintenance silence so abandoned drains remain visible
#   - set and clear one alarm for each unavailable application peer
#
# This file intentionally does NOT reconnect peers, promote PostgreSQL, or
# remove an application node from the load balancer.

defmodule Pleroma.ClusterHealthMonitor do
  use GenServer

  require Logger

  alias Pleroma.ClusterConnector
  alias Pleroma.Config
  alias Pleroma.HighAvailability

  @default_check_interval :timer.seconds(10)
  @default_alarm_grace :timer.minutes(1)
  @default_maximum_planned_downtime :timer.hours(2)
  @default_rpc_timeout 2_000

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @spec broadcast_local_drain(boolean()) :: :ok
  def broadcast_local_drain(drained) when is_boolean(drained) do
    Enum.each(Node.list(), fn peer ->
      :rpc.cast(peer, __MODULE__, :peer_drain_changed, [node(), drained])
    end)

    :ok
  end

  @spec peer_drain_changed(node(), boolean()) :: :ok
  def peer_drain_changed(peer, drained) when is_atom(peer) and is_boolean(drained) do
    case Process.whereis(__MODULE__) do
      nil -> :ok
      pid -> GenServer.cast(pid, {:peer_drain_changed, peer, drained})
    end
  end

  @impl true
  def init(_opts) do
    peers = ClusterConnector.configured_nodes()

    if enabled?() and peers != [] do
      states =
        Map.new(peers, fn peer ->
          {peer,
           %{
             alarm_active: false,
             connected: nil,
             down_since: nil,
             drained: false,
             drained_since: nil
           }}
        end)

      send(self(), :check)
      {:ok, %{peers: peers, states: states}}
    else
      :ignore
    end
  end

  @impl true
  def handle_info(:check, state) do
    now = System.monotonic_time(:millisecond)

    states =
      Enum.reduce(state.peers, state.states, fn peer, states ->
        previous = Map.fetch!(states, peer)
        Map.put(states, peer, check_peer(peer, previous, now))
      end)

    Process.send_after(self(), :check, check_interval())
    {:noreply, %{state | states: states}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def handle_cast({:peer_drain_changed, peer, drained}, state) do
    if peer in state.peers do
      now = System.monotonic_time(:millisecond)
      previous = Map.fetch!(state.states, peer)

      current = %{
        previous
        | drained: drained,
          drained_since: if(drained, do: previous.drained_since || now, else: nil)
      }

      {:noreply, %{state | states: Map.put(state.states, peer, current)}}
    else
      {:noreply, state}
    end
  end

  def handle_cast(_message, state), do: {:noreply, state}

  defp check_peer(peer, previous, now) do
    if peer in Node.list() do
      drained = remote_drained?(peer, previous.drained)

      current = %{
        previous
        | connected: true,
          down_since: nil,
          drained: drained,
          drained_since: drain_start(previous, drained, now)
      }

      cond do
        drained and planned_downtime_expired?(current, now) ->
          activate_alarm(peer, current, "drained_too_long")

        true ->
          clear_alarm(peer, current)
      end
    else
      current = %{
        previous
        | connected: false,
          down_since: previous.down_since || now
      }

      cond do
        current.drained and not planned_downtime_expired?(current, now) ->
          clear_alarm(peer, current)

        now - current.down_since >= alarm_grace() ->
          reason = if current.drained, do: "drained_too_long", else: "peer_down"
          activate_alarm(peer, current, reason)

        true ->
          current
      end
    end
  end

  defp remote_drained?(peer, previous) do
    case :rpc.call(peer, HighAvailability, :drained?, [], rpc_timeout()) do
      value when is_boolean(value) -> value
      _result -> previous
    end
  end

  defp drain_start(previous, true, now), do: previous.drained_since || now
  defp drain_start(_previous, false, _now), do: nil

  defp planned_downtime_expired?(%{drained_since: nil}, _now), do: false

  defp planned_downtime_expired?(state, now) do
    now - state.drained_since >= maximum_planned_downtime()
  end

  defp activate_alarm(_peer, %{alarm_active: true} = state, _reason), do: state

  defp activate_alarm(peer, state, reason) do
    peer_name = Atom.to_string(peer)

    :alarm_handler.set_alarm(
      {{:application_instance_unavailable, peer_name},
       [observer: HighAvailability.node_id(), reason: reason]}
    )

    Logger.error("Application cluster peer #{peer_name} requires administrator attention")
    %{state | alarm_active: true}
  end

  defp clear_alarm(_peer, %{alarm_active: false} = state), do: state

  defp clear_alarm(peer, state) do
    peer_name = Atom.to_string(peer)
    :alarm_handler.clear_alarm({:application_instance_unavailable, peer_name})
    Logger.info("Application cluster peer #{peer_name} recovered")
    %{state | alarm_active: false}
  end

  defp enabled? do
    Config.get(
      [__MODULE__, :enabled],
      Config.get([HighAvailability, :enabled], false)
    )
  end

  defp check_interval, do: positive_config(:check_interval, @default_check_interval, 1_000)
  defp alarm_grace, do: positive_config(:alarm_grace, @default_alarm_grace, 10_000)

  defp maximum_planned_downtime do
    positive_config(
      :maximum_planned_downtime,
      @default_maximum_planned_downtime,
      :timer.minutes(5)
    )
  end

  defp rpc_timeout, do: positive_config(:rpc_timeout, @default_rpc_timeout, 250)

  defp positive_config(key, default, minimum) do
    case Config.get([__MODULE__, key], default) do
      value when is_integer(value) and value >= minimum -> value
      _value -> default
    end
  end
end

# end of cluster_health_monitor.ex
