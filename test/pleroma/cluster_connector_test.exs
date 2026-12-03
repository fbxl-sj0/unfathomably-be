# Unfathomably static cluster connector tests
#
# File: test/pleroma/cluster_connector_test.exs
# Purpose: Keep transient BEAM audit nodes out of configured peer state.
# Responsibilities: Exercise configured and unconfigured node transitions.
# This file intentionally does NOT open real distribution connections.

defmodule Pleroma.ClusterConnectorTest do
  # CaptureLog also receives other test processes' logs. Run after async tests
  # so unrelated database queries cannot invalidate the silence assertion.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Pleroma.ClusterConnector

  @peer :"unfathomably@social-b.internal"
  @audit :"audit-123@social-b.internal"

  test "ignores node events from unconfigured audit connections" do
    state = %{peers: [@peer], states: %{@peer => true}}

    assert capture_log(fn ->
             assert {:noreply, ^state} = ClusterConnector.handle_info({:nodeup, @audit}, state)
             assert {:noreply, ^state} = ClusterConnector.handle_info({:nodedown, @audit}, state)
           end) == ""

    refute_received :connect
  end

  test "tracks configured peers while leaving sustained outage alerts to the monitor" do
    state = %{peers: [@peer], states: %{@peer => true}}

    log =
      capture_log([level: :info], fn ->
        assert {:noreply, %{states: %{@peer => false}}} =
                 ClusterConnector.handle_info({:nodedown, @peer}, state)
      end)

    assert log =~ "Application cluster peer #{@peer} is unavailable"
    assert_received :connect
  end
end

# end of test/pleroma/cluster_connector_test.exs
