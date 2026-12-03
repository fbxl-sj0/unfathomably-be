# Project: Unfathomably BE
# File: nostr/relay_reconnect_test.exs
# Prove reconnect pacing without a live relay, sleeping, or publishing events.

defmodule Pleroma.Nostr.RelayReconnectTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Nostr.RelayConnection

  setup_with_mocks([{Pleroma.Config, [], [get: fn _path, default -> default end]}]) do
    :ok
  end

  test "short successful handshakes preserve increasing backoff" do
    {first_delay, state} = RelayConnection.next_reconnect(%{attempt_number: 1}, %{}, 0)
    assert first_delay in 500..599

    state = Map.put(state, :connected_at, 1_000)
    {second_delay, state} = RelayConnection.next_reconnect(%{attempt_number: 1}, state, 2_000)
    assert second_delay in 1_000..1_199
    assert state.reconnect_attempt == 2
    assert state.connected_at == nil

    state = Map.put(state, :connected_at, 3_000)
    {third_delay, _state} = RelayConnection.next_reconnect(%{attempt_number: 1}, state, 4_000)
    assert third_delay in 2_000..2_399
  end

  test "only sustained connection uptime resets the delay" do
    state = %{connected_at: -60_000, reconnect_attempt: 7}
    {delay, state} = RelayConnection.next_reconnect(%{}, state, 0)
    assert delay in 500..599
    assert state.reconnect_attempt == 1

    {delay, _state} = RelayConnection.next_reconnect(%{}, state, 120_000)
    assert delay in 1_000..1_199
  end

  test "failed handshakes remain capped even across many reconnects" do
    state = %{connected_at: nil, reconnect_attempt: 7}

    assert {900_000, %{reconnect_attempt: 12}} =
             RelayConnection.next_reconnect(%{attempt_number: 100}, state, 0)
  end
end

# end of nostr/relay_reconnect_test.exs
