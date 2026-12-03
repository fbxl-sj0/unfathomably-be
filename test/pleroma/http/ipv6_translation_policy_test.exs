# Project: Unfathomably HTTP destination safety
# File: ipv6_translation_policy_test.exs
# Purpose: Exercise translated and special IPv6 address policy without network I/O.
# Responsibilities: Public capability and private-address regression coverage.
# Excludes: DNS fixtures, transport interoperability and production access.
defmodule Pleroma.HTTP.Ipv6TranslationPolicyTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.PublicAddress

  defp address!(literal) do
    {:ok, address} = literal |> String.to_charlist() |> :inet.parse_address()
    address
  end

  @tag :nat64_compatibility
  test "standard NAT64 preserves public IPv4 destination capability" do
    for literal <- ["64:ff9b::808:808", "64:ff9b::101:101"] do
      assert PublicAddress.public_ip_address?(address!(literal)), literal
    end
  end

  test "standard NAT64 cannot hide private or special IPv4 destinations" do
    for literal <- [
          "64:ff9b::",
          "64:ff9b::a00:1",
          "64:ff9b::6440:1",
          "64:ff9b::7f00:1",
          "64:ff9b::a9fe:1",
          "64:ff9b::ac10:1",
          "64:ff9b::c000:201",
          "64:ff9b::c0a8:1",
          "64:ff9b::c612:1",
          "64:ff9b::c633:6401",
          "64:ff9b::cb00:7101",
          "64:ff9b::e000:1"
        ] do
      refute PublicAddress.public_ip_address?(address!(literal)), literal
    end
  end

  test "operator-local NAT64 mappings remain fail closed" do
    for literal <- ["64:ff9b:1::808:808", "64:ff9b:1:808:808::", "64:ff9b:1::7f00:1"] do
      refute PublicAddress.public_ip_address?(address!(literal)), literal
    end
  end

  @tag :ipv6_special_network
  test "dummy, benchmarking, SRv6 and unassigned protocol destinations are denied" do
    for literal <- ["100:0:0:1::1", "2001:2::1", "2001:5::1", "2001:1ff::1", "5f00::1"] do
      refute PublicAddress.public_ip_address?(address!(literal)), literal
    end
  end

  test "specific global protocol allocations remain available" do
    for literal <- [
          "2001:1::1",
          "2001:1::2",
          "2001:1::3",
          "2001:3::1",
          "2001:4:112::1",
          "2001:4860:4860::8888"
        ] do
      assert PublicAddress.public_ip_address?(address!(literal)), literal
    end
  end

  test "legacy tunnels and identifier-only allocations remain denied" do
    for literal <- ["::808:808", "2002:808:808::1", "2001::1", "2001:20::1", "2001:30::1"] do
      refute PublicAddress.public_ip_address?(address!(literal)), literal
    end
  end
end

# end of ipv6_translation_policy_test.exs
