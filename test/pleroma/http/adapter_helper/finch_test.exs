# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: finch_test.exs
# Purpose: Verify Finch TLS and timeout options follow shared HTTP policy.
# Responsibilities: Check HTTPS trust filtering and preserve caller settings.
# Does not start Finch pools or make network requests.

defmodule Pleroma.HTTP.AdapterHelper.FinchTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers

  alias Pleroma.HTTP.AdapterHelper.Finch

  setup do
    clear_config([:http, :adapter], [])
    clear_config([:http, :proxy_url], nil)
    :ok
  end

  test "adds filtered peer-verifying options for HTTPS and keeps transport settings" do
    options =
      Finch.options(
        [transport_opts: [depth: 7, timeout: 1_500], recv_timeout: 2_000],
        URI.parse("https://example.test")
      )

    assert options[:transport_opts][:verify] == :verify_peer
    assert options[:transport_opts][:depth] == 7
    assert options[:transport_opts][:timeout] == 1_500
    assert is_list(options[:transport_opts][:cacerts])
    assert options[:receive_timeout] == 2_000
    refute Keyword.has_key?(options[:transport_opts], :cacertfile)
  end

  test "does not add TLS policy to a plain HTTP request" do
    options =
      Finch.options(
        [transport_opts: [verify: :verify_none]],
        URI.parse("http://example.test")
      )

    assert options[:transport_opts] == [verify: :verify_none]
  end
end

# end of finch_test.exs
