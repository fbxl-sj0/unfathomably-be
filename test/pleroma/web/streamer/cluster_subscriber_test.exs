# Unfathomably clustered streaming subscriber tests
#
# This test proves that a token revocation received from another BEAM node is
# applied to sockets registered on the local node without a rebroadcast loop.

defmodule Pleroma.Web.Streamer.ClusterSubscriberTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Streamer
  alias Pleroma.Web.Streamer.ClusterSubscriber

  @moduletag needs_streamer: true

  test "remote token closure reaches sockets on this node" do
    token = %Token{id: Ecto.UUID.generate()}
    assert {:ok, "user:test"} = Streamer.add_socket("user:test", token)

    assert {:noreply, %{}} =
             ClusterSubscriber.handle_info(
               {:streamer_close_token, :remote@cluster, token},
               %{}
             )

    assert_receive :close
  end

  test "events originating on this node are ignored by the subscriber" do
    token = %Token{id: Ecto.UUID.generate()}
    assert {:ok, "user:test"} = Streamer.add_socket("user:test", token)

    assert {:noreply, %{}} =
             ClusterSubscriber.handle_info({:streamer_close_token, node(), token}, %{})

    refute_receive :close
  end
end

# end of test/pleroma/web/streamer/cluster_subscriber_test.exs
