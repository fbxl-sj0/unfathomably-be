# Project: Unfathomably cluster recovery
# File: cluster_connector_timer_test.exs
# Purpose: Prove recovery requests do not multiply periodic reconnect loops.
# Responsibilities: Count actual timer deliveries after a bounded request burst.
# Does not open distribution connections, modify peers, or use production data.

defmodule Pleroma.ClusterConnectorTimerTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.ClusterConnector

  test "a reconnect request burst leaves only one periodic poll" do
    clear_config([ClusterConnector, :reconnect_interval], 1_000)

    # Invoke the real callback with no peers to isolate timer ownership from
    # distribution and SQL/cache recovery. Timers target this test process.
    state =
      Enum.reduce(1..50, %{peers: [], states: %{}}, fn _request, state ->
        assert {:noreply, next} = ClusterConnector.handle_info(:connect, state)
        next
      end)

    assert_receive :connect, 1_500
    refute_receive :connect, 200

    # A later immediate request must replace its outstanding timer too, rather
    # than allowing one surviving chain per burst over the node's lifetime.
    assert {:noreply, state} = ClusterConnector.handle_info(:connect, state)
    assert {:noreply, _state} = ClusterConnector.handle_info(:connect, state)
    assert_receive :connect, 1_500
    refute_receive :connect, 200
  end
end

# end of cluster_connector_timer_test.exs
