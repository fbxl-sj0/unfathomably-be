# Unfathomably BE
# ----------------
#
# File: nostr/relay_hub.ex
#
# Purpose:
#   Fan verified events to connected local relay subscribers.
#
# Responsibilities:
#   - provide unique and duplicate Registry child specifications
#   - dispatch event notifications without retaining protocol state
#
# This file intentionally does NOT match filters, persist events, or manage
# external relay connections.

defmodule Pleroma.Nostr.RelayHub do
  alias Pleroma.Nostr
  alias Pleroma.Nostr.RelayHub.ClusterSubscriber
  alias Pleroma.Nostr.RelayVisibility
  alias Pleroma.Nostr.Store

  @socket_registry Pleroma.Nostr.SocketRegistry
  @process_registry Pleroma.Nostr.ProcessRegistry
  @cluster_topic "unfathomably:nostr:relay"

  def child_specs do
    [
      {Registry, keys: :duplicate, name: @socket_registry},
      {Registry, keys: :unique, name: @process_registry},
      ClusterSubscriber
    ]
  end

  def cluster_topic, do: @cluster_topic

  def register_socket do
    Registry.register(@socket_registry, :relay_socket, nil)
  end

  def broadcast(event, relay_url \\ Nostr.relay_url())

  def broadcast(%{"kind" => 22_242}, _relay_url), do: :ok

  def broadcast(event, relay_url) do
    broadcast_local(event, relay_url)

    if Process.whereis(Pleroma.PubSub) do
      Phoenix.PubSub.broadcast(
        Pleroma.PubSub,
        @cluster_topic,
        cluster_message(event, relay_url)
      )
    end

    :ok
  end

  @doc false
  def broadcast_from_cluster(event) do
    relay_url =
      if RelayVisibility.group_event?(event) do
        case Store.get(event["id"]) do
          %{relay_url: relay_url} -> relay_url
          _ -> nil
        end
      end

    broadcast_from_cluster(event, relay_url)
  end

  def broadcast_from_cluster(%{"kind" => 22_242}, _relay_url), do: :ok

  def broadcast_from_cluster(event, relay_url) do
    broadcast_local(event, relay_url)
    :ok
  end

  # Relay provenance travels only on trusted BEAM messages, never in the
  # signed event JSON. Preserve legacy public fanout during rolling updates.
  defp cluster_message(event, relay_url) do
    if RelayVisibility.group_event?(event),
      do: {:nostr_relay_event, node(), event, relay_url},
      else: {:nostr_relay_event, node(), event}
  end

  defp broadcast_local(event, relay_url) do
    if Process.whereis(@socket_registry) do
      Registry.dispatch(@socket_registry, :relay_socket, fn entries ->
        message =
          if RelayVisibility.group_event?(event),
            do: {:nostr_event, event, relay_url},
            else: {:nostr_event, event}

        Enum.each(entries, fn {pid, _value} -> send(pid, message) end)
      end)
    end
  end

  def process_via(key), do: {:via, Registry, {@process_registry, key}}
end

# end of nostr/relay_hub.ex
