# Unfathomably outbound HTTP address policy tests
#
# File: public_address_test.exs
# Purpose: Guard special IPv6 forms before outbound requests are pinned.
# Responsibilities: Exercise translated, mapped, and compatible IP literals.
# This file does not make network requests or test HTTP redirect handling.

defmodule Pleroma.HTTP.PublicAddressTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.PublicAddress

  test "rejects IPv4-translated loopback and private destinations" do
    for address <- [
          "::ffff:0:127.0.0.1",
          "::ffff:0:a9fe:a9fe",
          "::ffff:0:c0a8:101"
        ] do
      assert {:error, :private_network_address} = PublicAddress.resolve_public_address(address)
    end

    assert {:error, :private_network_address} =
             PublicAddress.check_public_url("http://[::ffff:0:127.0.0.1]/")
  end

  test "rejects deprecated IPv4-compatible destinations even with public IPv4 bits" do
    for address <- ["::7f00:1", "::808:808"] do
      assert {:error, :private_network_address} = PublicAddress.resolve_public_address(address)
    end
  end

  test "keeps public IPv4-mapped and IPv4-translated destinations available" do
    assert {:ok, {0, 0, 0, 0, 0, 0xFFFF, 0x808, 0x808}} =
             PublicAddress.resolve_public_address("::ffff:8.8.8.8")

    assert {:ok, {0, 0, 0, 0, 0xFFFF, 0, 0x808, 0x808}} =
             PublicAddress.resolve_public_address("::ffff:0:8.8.8.8")
  end

  test "rejects private NAT64 and operator-local translation destinations" do
    for address <- [
          "64:ff9b::7f00:1",
          "64:ff9b::a9fe:a9fe",
          "64:ff9b:1::a9fe:a9fe",
          "64:ff9b:1::808:808"
        ] do
      assert {:error, :private_network_address} = PublicAddress.resolve_public_address(address)

      assert {:error, :private_network_address} =
               PublicAddress.check_public_url("https://[#{address}]/actor")
    end
  end

  test "rejects 6to4 and Teredo destinations regardless of embedded IPv4 bits" do
    # Transition ranges are intentionally denied, including public embedded
    # targets: their translation/tunnel route is not an ordinary IPv6 route.
    for address <- [
          "2002:7f00:1::",
          "2002:a9fe:a9fe::",
          "2002:808:808::",
          "2001:0:808:808:0:0:80ff:fffe",
          "2001:0:808:808:0:0:f7f7:f7f7"
        ] do
      assert {:error, :private_network_address} = PublicAddress.resolve_public_address(address)

      assert {:error, :private_network_address} =
               PublicAddress.check_public_url("https://[#{address}]/actor")
    end
  end

  test "native public IPv6 destinations remain available" do
    assert {:ok, {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}} =
             PublicAddress.resolve_public_address("2001:4860:4860::8888")

    assert :ok = PublicAddress.check_public_url("https://[2001:4860:4860::8888]/actor")
  end
end

# end of public_address_test.exs
