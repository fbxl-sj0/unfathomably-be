# Project: Unfathomably BE
# File: streamer_registry_restart_test.exs
# Purpose: Exercise delivery after a registry disappears and is replaced.
# Responsibilities: Prove the replacement receives a bounded retry.
# This file does not restart production services or send federated activities.

defmodule Pleroma.Web.StreamerRegistryRestartTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Web.Streamer

  @moduletag needs_streamer: true, capture_log: true

  test "a replacement registry receives delivery after the teardown race" do
    activity = insert(:note_activity)
    counter = :atomics.new(1, [])
    assert {:ok, "public"} = Streamer.add_socket("public", nil)

    with_mock Registry, [:passthrough],
      dispatch: fn registry, topic, callback ->
        dispatch_after_restart(counter, registry, topic, callback)
      end do
      Streamer.stream_from_cluster("public", activity)
      Streamer.wait_for_test_streams(self())

      assert :atomics.get(counter, 1) == 2
      assert_receive {:text, rendered}
      assert Jason.decode!(rendered)["event"] == "update"
    end
  end

  defp dispatch_after_restart(counter, registry, topic, callback) do
    if registry == Pleroma.Web.StreamerRegistry and :atomics.add_get(counter, 1, 1) == 1 do
      raise ArgumentError, "unknown registry: Pleroma.Web.StreamerRegistry"
    else
      passthrough([registry, topic, callback])
    end
  end
end

# end of streamer_registry_restart_test.exs
