# Unfathomably clustered streaming subscriber
#
# This process receives trusted BEAM-cluster PubSub messages and dispatches
# them only to sockets registered on the local application node.

defmodule Pleroma.Web.Streamer.ClusterSubscriber do
  @moduledoc false

  use GenServer

  alias Pleroma.Web.Streamer

  def start_link(options \\ []) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    :ok = Phoenix.PubSub.subscribe(Pleroma.PubSub, Streamer.cluster_topic())
    {:ok, %{}}
  end

  @impl true
  def handle_info({:streamer_stream, origin, topics, items}, state) when origin != node() do
    Streamer.stream_from_cluster(topics, items)
    {:noreply, state}
  end

  def handle_info({:streamer_status_update, origin, user, activity}, state)
      when origin != node() do
    Streamer.stream_status_update_from_cluster(user, activity)
    {:noreply, state}
  end

  def handle_info({:streamer_close_token, origin, oauth_token}, state) when origin != node() do
    Streamer.close_streams_from_cluster(oauth_token)
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}
end

# end of lib/pleroma/web/streamer/cluster_subscriber.ex
