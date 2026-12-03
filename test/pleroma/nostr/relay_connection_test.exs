# Unfathomably BE
# ----------------
#
# File: test/pleroma/nostr/relay_connection_test.exs
#
# Purpose:
#   Protect Nostr relay connection and subscription lifecycle behavior.
#
# This file intentionally does NOT open external relay connections.

defmodule Pleroma.Nostr.RelayConnectionTest do
  use ExUnit.Case, async: false

  alias Pleroma.Nostr.RelayConnection

  setup_all do
    unless Process.whereis(Pleroma.Nostr.ProcessRegistry) do
      start_supervised!({Registry, keys: :unique, name: Pleroma.Nostr.ProcessRegistry})
    end

    :ok
  end

  test "does not replace an unchanged subscription set" do
    filter = %{"authors" => ["pubkey"], "kinds" => [1]}
    state = relay_state()

    assert {:ok, refreshed} = RelayConnection.handle_cast({:refresh, [filter]}, state)
    assert refreshed.subscription_count == 1
    assert refreshed.subscription_filters == [filter]
    assert_receive {:subscribe_filter, "unfathomably-0", ^filter}

    assert {:ok, ^refreshed} = RelayConnection.handle_cast({:refresh, [filter]}, refreshed)
    refute_receive {:close_subscription, _subscription_id}
    refute_receive {:subscribe_filter, _subscription_id, _filter}
  end

  test "closes old subscriptions before installing changed filters" do
    old_filter = %{"authors" => ["old"], "kinds" => [1]}
    new_filter = %{"authors" => ["new"], "kinds" => [1]}

    state =
      relay_state()
      |> Map.put(:subscription_count, 1)
      |> Map.put(:subscription_filters, [old_filter])

    assert {:ok, refreshed} = RelayConnection.handle_cast({:refresh, [new_filter]}, state)
    assert refreshed.subscription_count == 1
    assert refreshed.subscription_filters == [new_filter]
    assert_receive {:close_subscription, "unfathomably-0"}
    assert_receive {:subscribe_filter, "unfathomably-0", ^new_filter}
  end

  test "does not let empty NIP-01 selector lists broaden relay filters" do
    invalid_filters = [
      %{"ids" => []},
      %{"authors" => []},
      %{"kinds" => []},
      %{"#e" => []},
      %{"#p" => []},
      %{authors: []},
      %{"limit" => 10, "#t" => []}
    ]

    valid_filter = %{"authors" => ["pubkey"], "kinds" => [1]}

    assert {:ok, refreshed} =
             RelayConnection.handle_cast(
               {:refresh, invalid_filters ++ [valid_filter]},
               relay_state()
             )

    assert refreshed.subscription_count == 1
    assert refreshed.subscription_filters == [valid_filter]
    assert_receive {:subscribe_filter, "unfathomably-0", ^valid_filter}
  end

  test "rejects one-shot requests when all selector lists are empty" do
    assert {:error, :empty_filters} =
             RelayConnection.request(
               "wss://relay.example",
               "empty-selectors",
               [%{"authors" => []}, %{"#e" => []}],
               self(),
               1_000
             )
  end

  test "closing refreshes after filtering every unsatisfiable selector" do
    old_filter = %{"authors" => ["old"], "kinds" => [1]}

    state =
      relay_state()
      |> Map.put(:subscription_count, 1)
      |> Map.put(:subscription_filters, [old_filter])

    assert {:ok, refreshed} = RelayConnection.handle_cast({:refresh, [%{"#e" => []}]}, state)
    assert refreshed.subscription_count == 0
    assert refreshed.subscription_filters == []
    assert_receive {:close_subscription, "unfathomably-0"}
    refute_receive {:subscribe_filter, _subscription_id, _filter}
  end

  test "schedules another keepalive after sending a ping" do
    assert {:reply, :ping, refreshed} =
             RelayConnection.handle_info(:keepalive_ping, relay_state())

    assert is_reference(refreshed.keepalive_timer)
    Process.cancel_timer(refreshed.keepalive_timer)
  end

  test "keeps one worker alive while an initial connection is unavailable" do
    relay_url = "ws://127.0.0.1:1/relay-#{System.unique_integer([:positive])}"
    pid = start_supervised!({RelayConnection, relay_url})
    monitor = Process.monitor(pid)

    refute_receive {:DOWN, ^monitor, :process, ^pid, _reason}, 750
    assert Process.alive?(pid)
  end

  defp relay_state do
    %{
      relay_url: "wss://relay.example",
      keepalive_timer: nil,
      subscription_count: 0,
      subscription_filters: nil,
      requests: %{}
    }
  end
end

# end of test/pleroma/nostr/relay_connection_test.exs
