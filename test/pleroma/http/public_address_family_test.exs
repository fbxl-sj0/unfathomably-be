# Project: Unfathomably outbound HTTP policy
# File: public_address_family_test.exs
# Purpose: Qualify family selection without weakening whole-answer validation.
# Responsibilities: Literal, dual-stack, allowlist and rejected DNS contracts.
# This file does not contact external hosts or configure production networking.

defmodule Pleroma.HTTP.PublicAddressFamilyTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP.PublicAddress
  alias Pleroma.NativeDNSFixture, as: DNSFixture

  @ipv4 {8, 8, 8, 8}
  @ipv6 {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}

  setup do
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    :ok
  end

  test "selects matching public IPv4 literals" do
    assert {:ok, @ipv4} = PublicAddress.resolve_public_address("8.8.8.8", :inet)
  end

  test "selects matching public IPv6 literals" do
    assert {:ok, @ipv6} =
             PublicAddress.resolve_public_address("2001:4860:4860::8888", :inet6)
  end

  test "does not silently fall back to a different requested family" do
    assert {:error, :address_family_unavailable} =
             PublicAddress.resolve_public_address("8.8.8.8", :inet6)

    assert {:error, :address_family_unavailable} =
             PublicAddress.resolve_public_address("2001:4860:4860::8888", :inet)
  end

  test "invalid family and host values return ordinary errors" do
    assert {:error, :invalid_address_family} =
             PublicAddress.resolve_public_address("8.8.8.8", :invalid)

    assert {:error, :invalid_address} = PublicAddress.resolve_public_address(nil, :inet6)
  end

  test "chooses IPv6 after checking both DNS families" do
    fixture = dual_stack_fixture()
    assert {:ok, @ipv6} = PublicAddress.resolve_public_address(fixture.host, :inet6)
    assert Enum.map(DNSFixture.requests(fixture), & &1.family) == [:inet, :inet6]
  end

  test "a private answer in the unselected family still rejects the host" do
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [{127, 0, 0, 1}]},
        inet6: {:addresses, [@ipv6]}
      })

    assert {:error, :private_network_address} =
             PublicAddress.resolve_public_address(fixture.host, :inet6)
  end

  test "default callers retain the validated first answer" do
    fixture = dual_stack_fixture()
    assert {:ok, @ipv4} = PublicAddress.resolve_public_address(fixture.host)
  end

  test "private literals remain blocked even when their family is requested" do
    assert {:error, :private_network_address} =
             PublicAddress.resolve_public_address("127.0.0.1", :inet)

    assert {:error, :private_network_address} =
             PublicAddress.resolve_public_address("::1", :inet6)
  end

  test "an exact operator allowlist remains explicit and family-aware" do
    clear_config([:http, :private_address_allowlist], ["::1"])

    assert {:ok, {0, 0, 0, 0, 0, 0, 0, 1}} =
             PublicAddress.resolve_public_address("::1", :inet6)

    assert {:error, :address_family_unavailable} =
             PublicAddress.resolve_public_address("::1", :inet)
  end

  test "failed DNS remains an unresolvable destination" do
    fixture = DNSFixture.start()

    assert {:error, :unresolvable_address} =
             PublicAddress.resolve_public_address(fixture.host, :inet6)
  end

  defp dual_stack_fixture do
    DNSFixture.start(%{
      inet: {:addresses, [@ipv4]},
      inet6: {:addresses, [@ipv6]}
    })
  end
end

# end of public_address_family_test.exs
