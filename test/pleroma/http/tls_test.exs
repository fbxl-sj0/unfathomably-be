#
# Project: Unfathomably BE
#
# File: tls_test.exs
#
# Purpose:
#
#     Verify shared TLS defaults filter certificate trust without discarding
#     compatible caller options.
#
# Responsibilities:
#
#     - check CA list and CA file normalization
#     - keep peer verification and partial-chain rejection mandatory
#
# This file intentionally does not contain:
#
#     - network-dependent handshake tests
#     - adapter-specific hostname or routing tests
#

defmodule Pleroma.HTTP.TLSTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.TLS

  test "uses verified filtered trust defaults and a rejecting partial-chain callback" do
    options = TLS.ssl_options()

    assert options[:verify] == :verify_peer
    assert options[:depth] == 20
    assert is_list(options[:cacerts])
    partial_chain = options[:partial_chain]
    assert is_function(partial_chain, 1)
    assert partial_chain.([]) == :unknown_ca
    refute Keyword.has_key?(options, :cacertfile)
  end

  test "preserves compatible TLS options and normalizes an explicit CA file" do
    path = :certifi.cacertfile()

    options = TLS.ssl_options(cacertfile: path, versions: [:"tlsv1.3"], depth: 7)

    assert options[:cacerts] == Pleroma.HTTP.CAStore.cacerts(path)
    assert options[:versions] == [:"tlsv1.3"]
    assert options[:depth] == 7
    refute Keyword.has_key?(options, :cacertfile)
  end

  test "filters an explicit DER list and permits an empty explicit trust list" do
    source = :certifi.cacerts()

    assert TLS.ssl_options(cacerts: source)[:cacerts] ==
             Pleroma.HTTP.CAStore.filter_cacerts(source)

    assert TLS.ssl_options(cacerts: [])[:cacerts] == []
  end

  test "rejects ambiguous or malformed CA settings" do
    assert_raise ArgumentError, "configure either cacerts or cacertfile, not both", fn ->
      TLS.ssl_options(cacerts: [], cacertfile: :certifi.cacertfile())
    end

    assert_raise ArgumentError, "CA list must contain DER certificates", fn ->
      TLS.ssl_options(cacerts: [:invalid])
    end
  end
end

# end of tls_test.exs
