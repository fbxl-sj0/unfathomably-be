# Unfathomably BE - local_origin_authority_test.exs
# Tests exact host authorities shared by discovery and object trust checks.
# Covers prefixes, ports and malformed WebFinger authorities without DNS,
# HTTP requests, configured production domains or automatic IDNA rewriting.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.LocalOriginAuthorityTest do
  use ExUnit.Case, async: true

  alias Pleroma.Helpers.UriHelper
  alias Pleroma.Object.Containment
  alias Pleroma.Web.LocalOrigin

  test "www and lookalike prefixes never confer another host's authority" do
    base = "https://example.com"

    for host <- ["www.example.com", "w.example.com", "ww.example.com", "wwww.example.com"] do
      candidate = "https://#{host}/users/alice"
      refute LocalOrigin.local_url?(candidate, [base])
      refute LocalOrigin.local_webfinger_host?(host, [base])
      refute Containment.same_origin?(candidate, base)
      refute UriHelper.equivalent?(candidate, base <> "/users/alice")
    end

    refute Containment.same_origin?("https://wwworld.victim.com/a", "https://orld.victim.com/b")
  end

  test "a www origin is local only when explicitly configured" do
    origins = ["https://example.com", "https://www.example.com"]
    assert LocalOrigin.local_url?("https://www.example.com/users/alice", origins)
    assert LocalOrigin.local_webfinger_host?("www.example.com", origins)
    refute Containment.same_origin?(hd(origins), List.last(origins))
  end

  test "host case and explicit default ports retain their ordinary origin meaning" do
    base = "https://example.com"
    candidate = "https://EXAMPLE.COM:443/users/alice"
    assert LocalOrigin.local_url?(candidate, [base])
    assert LocalOrigin.local_webfinger_host?("EXAMPLE.COM:443", [base])
    assert Containment.same_origin?(candidate, base)
    assert UriHelper.equivalent?(candidate, base <> "/users/alice")
    refute LocalOrigin.local_url?("https://example.com:444/users/alice", [base])
    refute Containment.same_origin?("http://example.com/a", base)
  end

  test "WebFinger host detection rejects path, query, fragment and credentials" do
    for authority <- [
          "example.com/actor",
          "example.com/",
          "example.com?actor=alice",
          "example.com#actor",
          "alice@example.com",
          "example.com:0",
          "example.com:65536"
        ] do
      refute LocalOrigin.local_webfinger_host?(authority, ["https://example.com"])
    end
  end

  test "a nonstandard configured port does not make an unqualified host local" do
    origins = ["https://example.com:8443"]
    assert LocalOrigin.local_webfinger_host?("example.com:8443", origins)
    refute LocalOrigin.local_webfinger_host?("example.com", origins)
    refute LocalOrigin.local_webfinger_host?("example.com:443", origins)
  end

  test "bracketed IPv6 authorities retain their explicit port" do
    origins = ["https://[2001:db8::1]:8443"]
    assert LocalOrigin.local_webfinger_host?("[2001:db8::1]:8443", origins)
    refute LocalOrigin.local_webfinger_host?("[2001:db8::1]", origins)
    refute LocalOrigin.local_webfinger_host?("[2001:db8::1]:8443/actor", origins)
  end
end

# end of local_origin_authority_test.exs
