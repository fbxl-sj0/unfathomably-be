# Project: Unfathomably transport qualification
# File: dns_rebinding_fixture_test.exs
# Purpose: Prove deterministic DNS changes without public DNS or shared-cache resets.
# Responsibilities: Per-family sequence order, exhaustion and bounded input.
# Does not claim that an HTTP adapter prevents rebinding or open Internet sockets.

defmodule Pleroma.HTTP.DNSRebindingFixtureTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP.PublicAddress
  alias Pleroma.NativeDNSFixture, as: DNSFixture

  @public {8, 8, 8, 8}
  @private {127, 0, 0, 1}
  @public6 {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}

  setup do
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    :ok
  end

  test "a public answer changes to private without clearing DNS caches" do
    fixture =
      DNSFixture.start(%{
        inet: {:sequence, [{:addresses, [@public]}, {:addresses, [@private]}]}
      })

    assert {:ok, @public} = PublicAddress.resolve_public_address(fixture.host)
    assert {:error, :private_network_address} = PublicAddress.resolve_public_address(fixture.host)
    assert Enum.map(DNSFixture.requests(fixture), & &1.family) == [:inet, :inet6, :inet, :inet6]
  end

  test "an exhausted sequence retains its final private answer" do
    fixture =
      DNSFixture.start(%{
        inet: {:sequence, [{:addresses, [@public]}, {:addresses, [@private]}]}
      })

    assert {:ok, @public} = PublicAddress.resolve_public_address(fixture.host)

    for _ <- 1..3 do
      assert {:error, :private_network_address} =
               PublicAddress.resolve_public_address(fixture.host)
    end

    assert length(DNSFixture.requests(fixture)) == 8
  end

  test "AAAA changes independently from A query count" do
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [@public]},
        inet6: {:sequence, [{:addresses, [@public6]}, {:addresses, [{0, 0, 0, 0, 0, 0, 0, 1}]}]}
      })

    assert {:ok, @public} = PublicAddress.resolve_public_address(fixture.host)
    assert {:error, :private_network_address} = PublicAddress.resolve_public_address(fixture.host)
    assert Enum.map(DNSFixture.requests(fixture), & &1.family) == [:inet, :inet6, :inet, :inet6]
  end

  for {label, actions} <- [
        {"empty", []},
        {"over budget", List.duplicate(:nxdomain, 65)},
        {"nested", [{:sequence, [:nxdomain]}]}
      ] do
    test "#{label} sequences fail before changing resolver configuration" do
      original = DNSFixture.snapshot_options()

      assert_raise ArgumentError, fn ->
        DNSFixture.start(%{inet: {:sequence, unquote(Macro.escape(actions))}})
      end

      assert DNSFixture.snapshot_options() == original
    end
  end
end

# end of dns_rebinding_fixture_test.exs
