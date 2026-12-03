# Unfathomably BE: Nostr live-only subscription regressions.
# File: live_subscription_test.exs
# Exercises local history selection and socket delivery, without external relays.

defmodule Pleroma.Nostr.LiveSubscriptionTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelaySocket
  alias Pleroma.Nostr.Store

  setup do
    # Socket registration is part of the real connection lifecycle. Own only
    # this registry when the test application has external Nostr work disabled.
    unless Process.whereis(Pleroma.Nostr.SocketRegistry) do
      start_supervised!({Registry, keys: :duplicate, name: Pleroma.Nostr.SocketRegistry})
    end

    :ok
  end

  test "limit zero sends EOSE without history and continues receiving live events" do
    event = event("history")
    assert {:ok, _, _} = Store.put(event)
    filter = %{"authors" => [event["pubkey"]], "limit" => 0}
    assert {:ok, ^filter} = Protocol.validate_filter(filter)
    assert Store.query([filter]) == []

    # Use the real connection lifecycle so authentication and rate-limit state
    # remain mandatory when a live-only subscription skips historical events.
    assert {:ok, state} = RelaySocket.init(%{})

    assert {:push, [{:text, eose}], state} =
             RelaySocket.handle_in({Jason.encode!(["REQ", "live", filter]), opcode: :text}, state)

    assert Jason.decode!(eose) == ["EOSE", "live"]
    live = event("new event")
    assert {:push, [{:text, payload}], _} = RelaySocket.handle_info({:nostr_event, live}, state)
    assert Jason.decode!(payload) == ["EVENT", "live", live]
  end

  test "zero-limit filters do not suppress another filter's history" do
    event = event("stored event")
    assert {:ok, _, _} = Store.put(event)

    assert [%{id: id}] =
             Store.query([
               %{"kinds" => [1], "limit" => 0},
               %{"ids" => [event["id"]], "limit" => 1}
             ])

    assert id == event["id"]
    assert {:error, :invalid_filter} = Protocol.validate_filter(%{"limit" => -1})
  end

  test "equal timestamps select the lexically lowest event ID first" do
    events = Enum.map(["first", "second", "third"], &event/1)
    Enum.each(Enum.reverse(events), &Store.put/1)
    ids = events |> Enum.map(& &1["id"]) |> Enum.sort()
    assert Enum.map(Store.query([%{"ids" => ids, "limit" => 2}]), & &1.id) == Enum.take(ids, 2)
  end

  defp event(content) do
    {:ok, event} =
      Protocol.sign_event(1, [], content, String.duplicate("1", 64), created_at: 1_700_000_000)

    event
  end
end

# end of live_subscription_test.exs
