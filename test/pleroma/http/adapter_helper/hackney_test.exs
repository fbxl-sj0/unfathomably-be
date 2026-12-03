# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: hackney_test.exs
# Purpose: Verify Hackney adapter options follow shared request policy.
# Responsibilities: Cover proxy, redirect, connection and HTTPS TLS defaults.
# Does not open network connections or test Hackney response streaming.

defmodule Pleroma.HTTP.AdapterHelper.HackneyTest do
  use ExUnit.Case, async: true
  use Pleroma.Tests.Helpers

  alias Pleroma.HTTP.AdapterHelper.Hackney

  setup_all do
    uri = URI.parse("http://domain.com")
    {:ok, uri: uri}
  end

  describe "options/2" do
    setup do
      adapter_config = [a: 1, b: 2]

      clear_config([:http, :adapter], adapter_config)
    end

    test "add proxy and opts from config", %{uri: uri} do
      opts = Hackney.options([proxy: "localhost:8123"], uri)

      assert opts[:a] == 1
      assert opts[:b] == 2
      assert opts[:proxy] == "localhost:8123"
    end

    test "respect connection opts and no proxy", %{uri: uri} do
      opts = Hackney.options([a: 2, b: 1], uri)

      assert opts[:a] == 2
      assert opts[:b] == 1
      refute Keyword.has_key?(opts, :proxy)
    end

    test "ignore an empty proxy setting and keep an explicit request proxy", %{uri: uri} do
      clear_config([:http, :proxy_url], "")

      refute Keyword.has_key?(Hackney.options([], uri), :proxy)
      assert Hackney.options([proxy: "localhost:8123"], uri)[:proxy] == "localhost:8123"
    end

    test "public-only requests leave redirects to the validating middleware", %{uri: uri} do
      opts =
        Hackney.options([public_only: true, follow_redirect: true, force_redirect: true], uri)

      assert opts[:follow_redirect] == false
      assert opts[:force_redirect] == false
    end

    test "trusted requests keep their configured redirect behavior", %{uri: uri} do
      opts = Hackney.options([public_only: false, follow_redirect: true], uri)

      assert opts[:follow_redirect] == true
      assert opts[:force_redirect] == true
    end

    test "HTTPS uses filtered CAStore defaults and keeps configured TLS versions" do
      uri = URI.parse("https://domain.com")
      configured_tls = [versions: [:"tlsv1.3"], depth: 7]

      opts = Hackney.options([ssl_options: configured_tls], uri)

      assert opts[:ssl_options][:verify] == :verify_peer
      assert opts[:ssl_options][:versions] == [:"tlsv1.3"]
      assert opts[:ssl_options][:depth] == 7
      assert is_list(opts[:ssl_options][:cacerts])
      refute Keyword.has_key?(opts[:ssl_options], :cacertfile)
    end
  end
end

# end of hackney_test.exs
