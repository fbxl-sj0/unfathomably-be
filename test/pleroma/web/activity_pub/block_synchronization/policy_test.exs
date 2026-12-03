# Project: Unfathomably block synchronization qualification
# File: policy_test.exs
# Purpose: Prove disclosure requires explicit, authority-scoped operator consent.
# Responsibilities: Fail-closed configuration, federation policy and work limits.
# This file does not prove request authentication or disclose production blocks.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.PolicyTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.Endpoint

  @peer "https://peer.example"

  setup do
    clear_config(Policy, [])
    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])
    :ok
  end

  defp configure(overrides \\ []) do
    clear_config(
      Policy,
      Keyword.merge(
        [enabled: true, disclose: true, managed_origin: Endpoint.url(), peer_allowlist: [@peer]],
        overrides
      )
    )
  end

  test "default configuration never enables or discloses blocks" do
    refute Policy.enabled?()
    refute Policy.disclosing_to?(@peer)
    assert Policy.max_items() == {:ok, 10_000}
  end

  test "requires independent feature and disclosure opt-ins" do
    configure(enabled: false)
    refute Policy.enabled?()
    refute Policy.disclosing_to?(@peer)
    configure(disclose: false)
    assert Policy.enabled?()
    refute Policy.disclosing_to?(@peer)
  end

  test "truthy strings cannot enable privacy-sensitive switches" do
    configure(enabled: "true")
    refute Policy.enabled?()
    configure(disclose: "true")
    refute Policy.disclosing_to?(@peer)
  end

  test "disabled instance federation overrides disclosure consent" do
    configure()
    clear_config([:instance, :federating], false)
    refute Policy.enabled?()
    refute Policy.disclosing_to?(@peer)
  end

  test "requires managed origin to equal the endpoint origin" do
    for value <- [nil, @peer, Endpoint.url() <> "/users/admin", Endpoint.url() <> "?x=1"] do
      configure(managed_origin: value)
      refute Policy.enabled?()
      refute Policy.disclosing_to?(@peer)
    end
  end

  test "explicit consent permits only the selected destination" do
    configure()
    assert Policy.enabled?()
    assert Policy.disclosing_to?(@peer)
    refute Policy.disclosing_to?("https://other.example")
    refute Policy.disclosing_to?("https://peer.example.attacker.example")
  end

  test "scheme and nondefault port are separate destinations" do
    configure()
    refute Policy.disclosing_to?("http://peer.example")
    refute Policy.disclosing_to?("https://peer.example:8443")
    configure(peer_allowlist: ["https://peer.example:8443"])
    assert Policy.disclosing_to?("https://peer.example:8443")
    refute Policy.disclosing_to?(@peer)
  end

  test "DNS case and explicit default ports share the same destination" do
    configure(peer_allowlist: ["https://PEER.example:443/"])
    assert Policy.disclosing_to?(@peer)
    assert Policy.disclosing_to?("https://peer.EXAMPLE:443/")
  end

  test "actor paths, credentials, queries and fragments do not grant an origin" do
    configure()

    for value <- [
          @peer <> "/users/alice",
          @peer <> "?x=1",
          @peer <> "#key",
          "https://alice@peer.example",
          "peer.example",
          nil,
          %{},
          "*"
        ] do
      refute Policy.disclosing_to?(value)
    end
  end

  test "a malformed allowlist fails closed even alongside an allowed peer" do
    for peers <- [
          nil,
          "*",
          %{},
          [@peer, nil],
          [@peer, @peer <> "/users/alice"],
          ["*", "invalid"],
          List.duplicate(@peer, 257)
        ] do
      configure(peer_allowlist: peers)
      refute Policy.disclosing_to?(@peer)
    end
  end

  test "an empty allowlist discloses nothing" do
    configure(peer_allowlist: [])
    refute Policy.disclosing_to?(@peer)
  end

  test "wildcard consent still excludes the local authority" do
    configure(peer_allowlist: ["*"])
    assert Policy.disclosing_to?(@peer)
    refute Policy.disclosing_to?(Endpoint.url())
  end

  test "rejected and quarantined peers cannot override policy with a wildcard" do
    configure(peer_allowlist: ["*"])
    clear_config([:mrf_simple, :reject], [{"peer.example", "blocked"}])
    refute Policy.disclosing_to?(@peer)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:instance, :quarantined_instances], [{"peer.example", "quarantined"}])
    refute Policy.disclosing_to?(@peer)
  end

  test "federation accept-list misses cannot receive block disclosures" do
    configure()
    clear_config([:mrf_simple, :accept], [{"other.example", ""}])
    refute Policy.disclosing_to?(@peer)
    clear_config([:mrf_simple, :accept], [{"peer.example", ""}])
    assert Policy.disclosing_to?(@peer)
  end

  test "malformed and ambiguous module configuration stays disabled" do
    for value <- [nil, true, %{}, [true], [enabled: false, enabled: true]] do
      clear_config(Policy, value)
      refute Policy.enabled?()
      refute Policy.disclosing_to?(@peer)
    end
  end

  test "item budget accepts only bounded positive integers" do
    for limit <- [1, 10_000, 50_000] do
      configure(max_items: limit)
      assert Policy.max_items() == {:ok, limit}
    end

    for limit <- [nil, 0, -1, 50_001, "10000", 1.0, true] do
      configure(max_items: limit)
      assert Policy.max_items() == {:error, :invalid_item_limit}
    end
  end

  test "receiving is disabled unless independently enabled" do
    configure()
    refute Policy.receiving_from?(@peer)
    configure(receive: true, disclose: false)
    assert Policy.receiving_from?(@peer)
    refute Policy.disclosing_to?(@peer)
  end

  test "a truthy string cannot enable receiving" do
    configure(receive: "true")
    refute Policy.receiving_from?(@peer)
  end

  test "receiving uses the exact selected peer authority" do
    configure(receive: true)
    assert Policy.receiving_from?(@peer)
    refute Policy.receiving_from?(@peer <> ":8443")
    refute Policy.receiving_from?("http://peer.example")
    refute Policy.receiving_from?(@peer <> "/users/reader")
  end

  test "receiving cannot override quarantine or rejection" do
    configure(receive: true)
    clear_config([:mrf_simple, :reject], [{"peer.example", "blocked"}])
    refute Policy.receiving_from?(@peer)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:instance, :quarantined_instances], [{"peer.example", "paused"}])
    refute Policy.receiving_from?(@peer)
  end

  test "wildcard receiving never accepts the local origin" do
    configure(receive: true, peer_allowlist: ["*"])
    refute Policy.receiving_from?(Endpoint.url())
  end

  test "receiving stops when federation or managed origin is disabled" do
    configure(receive: true, managed_origin: "https://other.example")
    refute Policy.receiving_from?(@peer)
    configure(receive: true)
    clear_config([:instance, :federating], false)
    refute Policy.receiving_from?(@peer)
  end
end

# end of policy_test.exs
