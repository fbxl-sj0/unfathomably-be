# Unfathomably BE
#
# File: gun_socks_test.exs
#
# Purpose:
#   Cover the vendored Gun SOCKS teardown callback used for Tor requests.
#
# Responsibilities:
#   Confirm that disconnecting during SOCKS negotiation reports no streams.
#
# This file intentionally does not open a Tor connection or exercise HTTP.

defmodule Pleroma.HTTP.GunSocksTest do
  use ExUnit.Case, async: true

  test "SOCKS negotiation can be disconnected before a stream exists" do
    assert {:module, :gun_socks} = Code.ensure_loaded(:gun_socks)
    assert function_exported?(:gun_socks, :down, 1)
    assert :gun_socks.down(:negotiating) == []
  end
end

# end of gun_socks_test.exs
