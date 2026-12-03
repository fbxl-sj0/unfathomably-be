# Unfathomably BE
# File: test/pleroma/nostr/mostr_native_lookup_test.exs
# Purpose: Verify isolation and failure classification of native Nostr lookups.
# Responsibilities: Preserve other subscriptions and require authorized bridge ingestion.
# This file does not open network connections or bypass production signature checks.

defmodule Pleroma.Nostr.MostrNativeLookupTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Nostr
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Community
  alias Pleroma.Nostr.MostrCompat
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelayConnection
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Nostr.Store
  alias Pleroma.Object

  @relay "wss://nostr.example"

  setup do
    clear_config([Nostr, :enabled], true)
    clear_config([Nostr, :mostr_native_lookup_timeout_ms], 250)
    {:ok, event} = Protocol.sign_event(1, [], "lookup target", String.duplicate("1", 64))
    %{event: event, url: "https://mostr.pub/objects/#{event["id"]}"}
  end

  test "only a completed empty subscription is reported as not found", %{url: url} do
    with_relay_request(eose_request(:complete), fn ->
      assert {:error, :native_nostr_not_found} = MostrCompat.fetch_native_object(url)
    end)
  end

  test "relay failures are retryable lookup failures, not evidence of absence", %{url: url} do
    for reason <- [:timeout, :disconnected, {:closed, "rate limited"}] do
      with_relay_request(eose_request(reason), fn ->
        assert {:error, :native_nostr_lookup_failed} = MostrCompat.fetch_native_object(url)
      end)
    end
  end

  test "a request that cannot start is a lookup failure", %{url: url} do
    with_relay_request(fn _, _, _, _, _ -> {:error, :not_connected} end, fn ->
      assert {:error, :native_nostr_lookup_failed} = MostrCompat.fetch_native_object(url)
    end)
  end

  test "the bounded deadline is a lookup failure", %{url: url} do
    with_relay_request(fn _, _, _, _, _ -> :ok end, fn ->
      assert {:error, :native_nostr_lookup_failed} = MostrCompat.fetch_native_object(url)
    end)
  end

  test "foreign replies and control messages survive a successful lookup", context do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    event = context.event
    marker = make_ref()

    request = fn relay, subscription, _, recipient, _ ->
      send(recipient, {:control, marker})
      send(recipient, {:nostr_relay_event, relay, "outer", event})
      send(recipient, {:nostr_relay_eose, relay, "outer", :complete})
      send(recipient, {:nostr_relay_event, relay, subscription, event})
      :ok
    end

    ingest = fn ^event, @relay, {:thread_hydration, [event_id]} ->
      assert event_id == event["id"]
      {:ok, stored, true} = Store.put(event, relay_url: @relay)
      :ok = Store.map_activity(stored.id, activity.id, object.data["id"])
      {:ok, event}
    end

    with_mock Bridge, [], ingest_event: ingest do
      with_relay_request(request, fn ->
        assert {:ok, %Object{id: id}} = MostrCompat.fetch_native_object(context.url)
        assert id == object.id
        assert_received {:control, ^marker}
        assert_received {:nostr_relay_event, @relay, "outer", ^event}
        assert_received {:nostr_relay_eose, @relay, "outer", :complete}
      end)
    end
  end

  test "exact-ID lookups can import an unknown writer without opening general relay ingestion", %{
    event: event
  } do
    assert {:error, "restricted", "writer is not known to this relay"} =
             Community.authorize(event, @relay, :relay)

    assert :ok = Community.authorize(event, @relay, {:thread_hydration, [event["id"]]})

    assert {:error, "restricted", "event is outside the requested thread neighborhood"} =
             Community.authorize(
               event,
               @relay,
               {:thread_hydration, [String.duplicate("f", 64)]}
             )
  end

  test "exact-ID lookups still refuse an unmapped Nostr group" do
    {:ok, event} =
      Protocol.sign_event(1, [["h", "unknown-group"]], "group lookup", String.duplicate("2", 64))

    assert {:error, "restricted", "group is not mapped on this relay"} =
             Community.authorize(event, @relay, {:thread_hydration, [event["id"]]})
  end

  test "a matching event rejected by the bridge cannot satisfy a lookup", context do
    request = fn relay, subscription, _, recipient, _ ->
      send(recipient, {:nostr_relay_event, relay, subscription, context.event})
      send(recipient, {:nostr_relay_eose, relay, subscription, :complete})
      :ok
    end

    with_mock Bridge, [], ingest_event: fn _, _, _ -> {:error, :invalid_signature} end do
      with_relay_request(request, fn ->
        assert {:error, :native_nostr_lookup_failed} =
                 MostrCompat.fetch_native_object(context.url)
      end)
    end
  end

  defp eose_request(reason) do
    fn relay, subscription, _, recipient, _ ->
      send(recipient, {:nostr_relay_eose, relay, subscription, reason})
      :ok
    end
  end

  defp with_relay_request(request, fun) do
    with_mocks([
      {Nostr, [:passthrough], [profile_discovery_relays: fn -> [@relay] end]},
      {RelayManager, [], [ensure_connection: fn _ -> :ok end]},
      {RelayConnection, [], [request: request]}
    ]) do
      fun.()
    end
  end
end

# end of test/pleroma/nostr/mostr_native_lookup_test.exs
