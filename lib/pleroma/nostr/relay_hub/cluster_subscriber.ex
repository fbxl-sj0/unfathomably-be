# Unfathomably BE
# ----------------
#
# File: nostr/relay_hub/cluster_subscriber.ex
#
# Purpose:
#   Deliver Nostr events received by another active application node to relay
#   WebSocket clients connected to this node.
#
# Responsibilities:
#   - subscribe to the trusted BEAM-cluster Nostr PubSub topic
#   - ignore events originating on this node
#   - dispatch remote events only to local relay sockets
#
# This file intentionally does NOT validate, store, translate, or publish Nostr
# events. Those operations remain owned by the bridge and relay manager.

defmodule Pleroma.Nostr.RelayHub.ClusterSubscriber do
  @moduledoc false

  use GenServer

  alias Pleroma.Nostr.RelayHub

  def start_link(options \\ []) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    :ok = Phoenix.PubSub.subscribe(Pleroma.PubSub, RelayHub.cluster_topic())
    {:ok, %{}}
  end

  @impl true
  def handle_info({:nostr_relay_event, origin, event}, state) when origin != node() do
    RelayHub.broadcast_from_cluster(event)
    {:noreply, state}
  end

  def handle_info({:nostr_relay_event, origin, event, relay_url}, state) when origin != node() do
    RelayHub.broadcast_from_cluster(event, relay_url)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}
end

# end of nostr/relay_hub/cluster_subscriber.ex
