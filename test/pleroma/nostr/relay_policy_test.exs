# Unfathomably BE
# File: test/pleroma/nostr/relay_policy_test.exs
# Purpose: Verify policy snapshots used by batched relay reconciliation.
# Responsibilities: Preserve relay admission and observe configuration changes.
# Does not connect to public relays or publish events.

defmodule Pleroma.Nostr.RelayPolicyTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Nostr
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.RelayManager

  test "snapshots preserve admission and the next snapshot sees policy changes" do
    clear_config([Nostr, :external_relays], ["wss://allowed.example"])
    clear_config([Nostr, :discovery_relays], [])
    clear_config([Nostr, :response_relays], [])
    clear_config([Nostr, :allow_user_relays], false)

    policy = Nostr.relay_policy()
    assert Nostr.allowed_relay?("wss://allowed.example/", policy)
    assert Nostr.allowed_relay?(Nostr.relay_url(), policy)
    refute Nostr.allowed_relay?("wss://unlisted.example", policy)
    refute Nostr.allowed_relay?("https://allowed.example", policy)
    refute Nostr.allowed_relay?(nil, policy)

    Pleroma.Config.put([Nostr, :external_relays], ["wss://new.example"])
    refute Nostr.allowed_relay?("wss://allowed.example", Nostr.relay_policy())
    assert Nostr.allowed_relay?("wss://new.example", Nostr.relay_policy())

    Pleroma.Config.put([Nostr, :allow_user_relays], true)
    assert Nostr.allowed_relay?("wss://unlisted.example", Nostr.relay_policy())
    refute Nostr.allowed_relay?("https://unlisted.example", Nostr.relay_policy())
  end

  test "a reconciliation constructs its policy once for all candidate relays" do
    policy = %{local: "wss://local.example", allowed: MapSet.new(), user_relays: false}
    relays = Enum.map(1..50, &"wss://relay#{&1}.example")

    with_mocks [
      {Identity, [], all_relay_urls: fn -> relays end},
      {Nostr, [:passthrough], relay_policy: fn -> policy end, configured_relays: fn -> relays end}
    ] do
      state = %{refresh_timer: nil, refreshing: MapSet.new()}
      assert {:noreply, ^state} = RelayManager.handle_info(:sync, state)
      assert_called_exactly(Nostr.relay_policy(), 1)
      assert_called_exactly(Nostr.configured_relays(), 1)
    end
  end
end

# end of test/pleroma/nostr/relay_policy_test.exs
