# Project: Unfathomably outbound Gun transport
# File: transport_policy_test.exs
# Purpose: Keep origin protocol and address policy intact across direct/proxy hops.
# Responsibilities: Mock the Gun boundary and retain mandatory TLS/SSRF checks.
# This file does not make network connections or exercise production relays.

defmodule Pleroma.Gun.TransportPolicyTest do
  use Pleroma.DataCase, async: false

  import Mox

  alias Pleroma.Gun
  alias Pleroma.Gun.Conn
  alias Pleroma.GunMock
  alias Pleroma.NativeDNSFixture, as: DNSFixture

  @ipv4 {8, 8, 8, 8}
  @ipv6 {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}

  setup :verify_on_exit!

  setup do
    clear_config(Gun, GunMock)
    :ok
  end

  for {label, protocols, negotiated} <- [
        {"HTTP/1.1", [:http], :http},
        {"HTTP/2", [:http2], :http2},
        {"protocol-local settings", [{:http, %{keepalive: :infinity}}], :http},
        {"defaults", nil, :http2}
      ] do
    test "HTTP CONNECT preserves origin #{label}" do
      opts = unquote(Macro.escape(if(protocols, do: [protocols: protocols], else: [])))
      negotiated = unquote(negotiated)
      expected = unquote(Macro.escape(protocols || [:http2, :http]))
      connection = self()
      stream = make_ref()

      expect(GunMock, :open, fn ~c"proxy.example", 3128, open_opts ->
        assert open_opts.protocols == [:http]
        refute Map.has_key?(open_opts, :tls_opts)
        {:ok, connection}
      end)

      expect(GunMock, :await_up, fn ^connection, _timeout -> {:ok, :http} end)

      expect(GunMock, :connect, fn ^connection, destination ->
        assert destination.protocols == expected
        assert destination.host == ~c"origin.example"
        assert destination.port == 443
        assert destination.transport == :tls
        assert_verified_tls(destination.tls_opts, "origin.example")
        stream
      end)

      expect(GunMock, :await, fn ^connection, ^stream ->
        {:response, :fin, 200, []}
      end)

      expect(GunMock, :await_tunnel_up, fn ^connection, ^stream, _timeout ->
        {:ok, negotiated}
      end)

      opts =
        Keyword.merge(opts, proxy: {~c"proxy.example", 3128}, tls_opts: [verify: :verify_none])

      assert {:ok, ^connection, ^negotiated, ^stream} =
               Conn.open(URI.parse("https://origin.example/actor"), opts)
    end

    test "SOCKS preserves origin #{label}" do
      opts = unquote(Macro.escape(if(protocols, do: [protocols: protocols], else: [])))
      negotiated = unquote(negotiated)
      expected = unquote(Macro.escape(protocols || [:http2, :http]))
      connection = self()

      expect(GunMock, :open, fn ~c"proxy.example", 1080, open_opts ->
        assert open_opts.protocols == [:socks]
        assert open_opts.socks_opts.protocols == expected
        assert open_opts.socks_opts.host == ~c"origin.example"
        assert open_opts.socks_opts.version == 5
        assert open_opts.socks_opts.transport == :tls
        assert_verified_tls(open_opts.socks_opts.tls_opts, "origin.example")
        {:ok, connection}
      end)

      expect(GunMock, :await_up, fn ^connection, _timeout -> {:ok, :socks} end)

      expect(GunMock, :await_tunnel_up, fn ^connection, :undefined, _timeout ->
        {:ok, negotiated}
      end)

      opts = Keyword.merge(opts, proxy: {:socks5, ~c"proxy.example", 1080})

      assert {:ok, ^connection, ^negotiated, nil} =
               Conn.open(URI.parse("https://origin.example/actor"), opts)
    end
  end

  test "direct connections preserve existing explicit protocol and socket options" do
    connection = self()

    expect(GunMock, :open, fn ~c"origin.example", 443, opts ->
      assert opts.protocols == [:http]
      assert opts.tcp_opts == [:inet6]
      assert_verified_tls(opts.tls_opts, "origin.example")
      {:ok, connection}
    end)

    expect(GunMock, :await_up, fn ^connection, _timeout -> {:ok, :http} end)

    assert {:ok, ^connection, :http, nil} =
             Conn.open(URI.parse("https://origin.example/"),
               protocols: [:http],
               tcp_opts: [:inet6]
             )
  end

  test "public-only direct pinning selects IPv6 on a dual-stack host" do
    clear_config(:env, :prod)
    connection = self()

    # Exercise the configured resolver through owned DNS wire responses. The
    # bounded resolver deliberately no longer calls inet.getaddrs directly.
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [@ipv4]},
        inet6: {:addresses, [@ipv6]}
      })

    expect(GunMock, :open, fn host, 443, opts ->
      assert host == @ipv6
      assert opts.tcp_opts == [:inet6]
      refute Map.has_key?(opts, :resolved_address)
      assert_verified_tls(opts.tls_opts, fixture.host)
      {:ok, connection}
    end)

    expect(GunMock, :await_up, fn ^connection, _timeout -> {:ok, :http} end)

    assert {:ok, ^connection, :http, nil} =
             Conn.open(URI.parse("https://#{fixture.host}/"),
               public_only: true,
               tcp_opts: [:inet6]
             )

    assert Enum.map(DNSFixture.requests(fixture), & &1.family) == [:inet, :inet6]
  end

  test "a missing requested family fails before opening a socket" do
    assert {:error, :address_family_unavailable} =
             Conn.open(URI.parse("https://8.8.8.8/"), public_only: true, tcp_opts: [:inet6])
  end

  test "contradictory socket families return a normal configuration error" do
    assert {:error, :invalid_address_family} =
             Conn.open(URI.parse("https://8.8.8.8/"),
               public_only: true,
               tcp_opts: [:inet, :inet6]
             )
  end

  test "a proxy socket family does not filter the pinned origin family" do
    connection = self()

    expect(GunMock, :open, fn ~c"proxy.example", 1080, opts ->
      assert opts.tcp_opts == [:inet6]
      assert opts.socks_opts.host == @ipv4
      assert opts.socks_opts.protocols == [:http]
      {:ok, connection}
    end)

    expect(GunMock, :await_up, fn ^connection, _timeout -> {:ok, :socks} end)

    expect(GunMock, :await_tunnel_up, fn ^connection, :undefined, _timeout ->
      {:ok, :http}
    end)

    assert {:ok, ^connection, :http, nil} =
             Conn.open(URI.parse("https://8.8.8.8/"),
               public_only: true,
               protocols: [:http],
               tcp_opts: [:inet6],
               proxy: {:socks5, ~c"proxy.example", 1080}
             )
  end

  test "Tor onion destinations retain proxy-side DNS and explicit origin protocol" do
    connection = self()

    expect(GunMock, :open, fn {127, 0, 0, 1}, 9050, opts ->
      assert opts.socks_opts.host == ~c"peer.onion"
      assert opts.socks_opts.protocols == [:http]
      {:ok, connection}
    end)

    expect(GunMock, :await_up, fn ^connection, _timeout -> {:ok, :socks} end)

    expect(GunMock, :await_tunnel_up, fn ^connection, :undefined, _timeout ->
      {:ok, :http}
    end)

    assert {:ok, ^connection, :http, nil} =
             Conn.open(URI.parse("https://peer.onion/"),
               public_only: true,
               protocols: [:http],
               proxy: {:socks5, {127, 0, 0, 1}, 9050}
             )
  end

  defp assert_verified_tls(opts, host) do
    assert opts[:verify] == :verify_peer
    assert opts[:server_name_indication] == String.to_charlist(host)
    assert opts[:depth] == 20
    assert is_list(opts[:customize_hostname_check])
  end
end

# end of transport_policy_test.exs
