# Unfathomably BE: clustered Nostr relay delivery regressions.
# File: relay_hub_test.exs
# Verifies local socket delivery and remote-node PubSub fanout.

defmodule Pleroma.Nostr.RelayHubTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Nostr.RelayHub

  setup do
    Enum.each(RelayHub.child_specs(), fn child_spec ->
      case start_supervised(child_spec) do
        {:ok, _pid} -> :ok
        {:error, {:already_started, _pid}} -> :ok
        {:error, {{:already_started, _pid}, _child}} -> :ok
      end
    end)

    assert {:ok, _owner} = RelayHub.register_socket()
    :ok
  end

  test "broadcast delivers an event to sockets on the local node" do
    event = %{"id" => "local-event"}

    assert :ok = RelayHub.broadcast(event)
    assert_receive {:nostr_event, ^event}
    refute_receive {:nostr_event, ^event}
  end

  test "cluster subscriber delivers a remote node event exactly once" do
    event = %{"id" => "remote-event"}

    Phoenix.PubSub.broadcast(
      Pleroma.PubSub,
      RelayHub.cluster_topic(),
      {:nostr_relay_event, :remote_test_node, event}
    )

    assert_receive {:nostr_event, ^event}
    refute_receive {:nostr_event, ^event}
  end
end

# end of relay_hub_test.exs
