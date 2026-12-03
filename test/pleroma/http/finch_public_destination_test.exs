# Project: Unfathomably public Finch transport
# File: finch_public_destination_test.exs
# Purpose: Exercise dial policy, origin identity and stream lifetime on sockets.
# Responsibilities: Real DNS negatives and transport-injected positive wire tests.
# Does not contact Internet origins or publish production activities.
defmodule Pleroma.HTTP.FinchPublicDestinationTest do
  use Pleroma.DataCase, async: false
  import Mock

  alias Pleroma.HTTP
  alias Pleroma.HTTP.Adapter.FinchPools
  alias Pleroma.NativeDNSFixture, as: DNS
  alias Pleroma.NativeHTTPWireFixture, as: Wire

  defmodule HTTP2Peer do
    def init(owner), do: owner

    def call(conn, owner) do
      {_adapter, request} = conn.adapter
      send(owner, {:http2_peer, conn.host, request.version})
      Plug.Conn.send_resp(conn, 200, "owned HTTP/2 fixture")
    end
  end

  defmodule HTTP2BodyPeer do
    def init(options), do: options

    def call(conn, {owner, body}) do
      {_adapter, request} = conn.adapter
      send(owner, {:http2_body_peer, conn.host, request.version})
      Plug.Conn.send_resp(conn, 200, body)
    end
  end

  setup do
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    original = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, {Tesla.Adapter.Finch, name: __MODULE__.Client})

    variables =
      Map.new(
        [
          "http_proxy",
          "HTTP_PROXY",
          "https_proxy",
          "HTTPS_PROXY",
          "all_proxy",
          "ALL_PROXY",
          "no_proxy",
          "NO_PROXY"
        ],
        &{&1, System.get_env(&1)}
      )

    Enum.each(variables, fn {key, _value} -> System.delete_env(key) end)

    on_exit(fn ->
      Application.put_env(:tesla, :adapter, original)

      Enum.each(variables, fn {key, value} ->
        if value, do: System.put_env(key, value), else: System.delete_env(key)
      end)
    end)

    clear_config([:http, :adapter], [])
    clear_config([:http, :proxy_url], nil)
    start_supervised!({Finch, name: __MODULE__.Client})
    :ok
  end

  test "a real public-first private-second DNS answer cannot reach the socket" do
    dns =
      DNS.start(%{
        inet: {:sequence, [{:addresses, [{8, 8, 8, 8}]}, {:addresses, [{127, 0, 0, 1}]}]},
        inet6: :nxdomain
      })

    wire = Wire.start()
    assert {:error, :private_network_address} = get(url(dns, wire))
    assert Enum.count(DNS.requests(dns), &(&1.family == :inet)) >= 2
    refute_receive {:wire_request, _, _, _}, 50
  end

  test "late Tesla rewrites are checked by the actual adapter" do
    dns = DNS.start(%{inet: {:addresses, [{8, 8, 8, 8}]}, inet6: :nxdomain})
    wire = Wire.start()
    rewrite = fn env, next -> Tesla.run(%{env | url: "http://127.0.0.1:#{wire.port}/"}, next) end
    assert {:error, :private_network_address} = get(url(dns, wire), tesla_middleware: [rewrite])
  end

  test "direct IPv4 preserves Host, signature, query and original response URL" do
    dns = public_dns()
    wire = Wire.start()
    source = url(dns, wire) <> "?kept=1"

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, response} = get(source, headers: [{"signature", "owned-signature"}])
      assert response.body == Wire.body()
      assert response.url == source
      assert_receive {:wire_request, _, request, _body}
      assert request =~ "GET /owned?kept=1 HTTP/1.1\r\n"
      assert String.downcase(request) =~ "host: #{dns.host}:#{wire.port}\r\n"
      assert String.downcase(request) =~ "signature: owned-signature\r\n"
    end)
  end

  test "direct IPv6 uses its admitted numeric family" do
    dns = public_dns({0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888})
    ip = {0, 0, 0, 0, 0, 0, 0, 1}
    wire = Wire.start(ip: ip)

    positive(ip, fn ->
      assert {:ok, %{body: body}} = get(url(dns, wire))
      assert body == Wire.body()
    end)
  end

  test "TLS verifies the original hostname against an issuing CA" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    wire = Wire.start(mode: :tls, tls: certificate)

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, %{body: body}} = get(url(dns, wire, "https"), ssl_options: ca(certificate))
      assert body == Wire.body()
    end)
  end

  test "verify_none cannot accept a certificate for another host" do
    dns = public_dns()
    certificate = Wire.certificate("other.invalid")
    wire = Wire.start(mode: :tls, tls: certificate)

    positive({127, 0, 0, 1}, fn ->
      assert {:error, reason} =
               get(url(dns, wire, "https"),
                 ssl_options: ca(certificate) ++ [verify: :verify_none]
               )

      assert tls_failure?(reason)
    end)
  end

  test "a pooled TLS connection cannot authenticate a different origin" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    wire = Wire.start(mode: :tls, tls: certificate, connections: 2)

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, _} = get(url(dns, wire, "https"), ssl_options: ca(certificate))

      assert {:error, reason} =
               get("https://8.8.8.8:#{wire.port}/owned", ssl_options: ca(certificate))

      assert tls_failure?(reason)
    end)
  end

  test "a trusted pooled connection cannot bypass a different CA policy" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    unrelated = Wire.certificate(dns.host)
    wire = Wire.start(mode: :tls, tls: certificate, connections: 2)

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, _} = get(url(dns, wire, "https"), ssl_options: ca(certificate))
      assert {:error, reason} = get(url(dns, wire, "https"), ssl_options: ca(unrelated))
      assert tls_failure?(reason)
    end)
  end

  test "direct connections can be reused within their origin profile" do
    dns = public_dns()
    wire = Wire.start(requests: 2)

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, _} = get(url(dns, wire))
      assert {:ok, _} = get(url(dns, wire))
      assert_receive {:wire_request, _, _, _}
      assert_receive {:wire_request, _, _, _}
    end)
  end

  test "direct streams retain a lease until consumption" do
    dns = public_dns()
    wire = Wire.start()

    positive({127, 0, 0, 1}, fn ->
      before = FinchPools.stats().leases
      assert {:ok, response} = get(url(dns, wire), stream: true)
      assert FinchPools.stats().leases == before + 1
      assert response.body |> Enum.to_list() |> IO.iodata_to_binary() == Wire.body()
      assert FinchPools.stats().leases == before
    end)
  end

  test "halting a direct stream releases its lease" do
    dns = public_dns()
    wire = Wire.start()

    positive({127, 0, 0, 1}, fn ->
      before = FinchPools.stats().leases
      assert {:ok, response} = get(url(dns, wire), stream: true)
      assert [_] = Enum.take(response.body, 1)
      assert FinchPools.stats().leases == before
    end)
  end

  test "a public call cannot replace the admitted destination with a Unix socket" do
    dns = public_dns()
    wire = Wire.start()

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, %{body: body}} = get(url(dns, wire), unix_socket: "/not-a-public-destination")
      assert body == Wire.body()
    end)
  end

  test "Finch proxy requests use numeric CONNECT rather than forward resolution" do
    dns = DNS.start(%{inet: {:addresses, [{8, 8, 8, 8}]}, inet6: :nxdomain})
    wire = Wire.start(mode: :connect)

    assert {:ok, %{body: body}} =
             get("http://#{dns.host}/owned", proxy: {{127, 0, 0, 1}, wire.port})

    assert body == Wire.body()
    assert_receive {:wire_connect, _, request}
    assert request =~ "CONNECT 8.8.8.8:80 HTTP/1.1\r\n"
  end

  @tag :proxy_stream_timing
  test "Finch proxy streams remain streams rather than buffered bodies" do
    dns = DNS.start(%{inet: {:addresses, [{8, 8, 8, 8}]}, inet6: :nxdomain})
    wire = paused_proxy()
    parent = self()
    ref = wire.ref

    {caller, monitor} =
      spawn_monitor(fn ->
        result = get("http://#{dns.host}/owned", proxy: {{127, 0, 0, 1}, wire.port}, stream: true)

        case result do
          {:ok, response} ->
            send(parent, {ref, :response_headers, response.status})

            receive do
              {^ref, :consume} ->
                body = response.body |> Enum.to_list() |> IO.iodata_to_binary()
                send(parent, {ref, :received_body, body})
            end

          error ->
            send(parent, {ref, :client_error, error})
        end
      end)

    on_exit(fn -> if Process.alive?(caller), do: Process.exit(caller, :kill) end)

    assert_receive {^ref, :body_held, server}, 1_000
    assert_receive {^ref, :response_headers, 200}, 500
    send(server, {ref, :send_body})
    send(caller, {ref, :consume})
    expected = Wire.body()
    assert_receive {^ref, :received_body, ^expected}, 1_000
    assert_receive {:DOWN, ^monitor, :process, ^caller, :normal}, 1_000
  end

  @tag :http2_wire
  test "default direct pools negotiate HTTP/2 with the original authority" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    wire = http2_peer(certificate)
    host = dns.host
    source = url(dns, wire, "https")

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, response} = get(source, ssl_options: ca(certificate))
      assert response.body == "owned HTTP/2 fixture"
      assert response.url == source
      assert_receive {:http2_peer, ^host, :"HTTP/2"}, 1_000
    end)
  end

  test "buffered federation responses stop at the configured body limit" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    wire = http2_body_peer(certificate, String.duplicate("x", 65))
    host = dns.host

    positive({127, 0, 0, 1}, fn ->
      assert {:error, :body_too_large} =
               get(url(dns, wire, "https"), ssl_options: ca(certificate), max_body: 64)

      assert_receive {:http2_body_peer, ^host, :"HTTP/2"}, 1_000
    end)
  end

  test "buffered federation responses at the configured body limit are accepted" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    body = String.duplicate("x", 64)
    wire = http2_body_peer(certificate, body)

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, response} =
               get(url(dns, wire, "https"), ssl_options: ca(certificate), max_body: 64)

      assert response.body == body
    end)
  end

  @tag :http2_wire
  test "dedicated HTTP/2 streams retain and release their lease" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    wire = http2_peer(certificate)
    host = dns.host

    positive({127, 0, 0, 1}, fn ->
      before = FinchPools.stats().leases

      assert {:ok, response} =
               get(url(dns, wire, "https"),
                 ssl_options: ca(certificate),
                 protocols: [:http2],
                 stream: true
               )

      assert FinchPools.stats().leases == before + 1
      assert response.body |> Enum.to_list() |> IO.iodata_to_binary() == "owned HTTP/2 fixture"
      assert FinchPools.stats().leases == before
      assert_receive {:http2_peer, ^host, :"HTTP/2"}, 1_000
    end)
  end

  @tag :http2_wire
  test "dedicated HTTP/2 pools cannot reuse another origin or CA authority" do
    dns = public_dns()
    certificate = Wire.certificate(dns.host)
    unrelated = Wire.certificate(dns.host)
    wire = http2_peer(certificate)
    host = dns.host

    positive({127, 0, 0, 1}, fn ->
      assert {:ok, %{status: 200}} =
               get(url(dns, wire, "https"), ssl_options: ca(certificate), protocols: [:http2])

      assert_receive {:http2_peer, ^host, :"HTTP/2"}, 1_000

      assert {:error, origin_error} =
               get("https://8.8.8.8:#{wire.port}/owned",
                 ssl_options: ca(certificate),
                 protocols: [:http2]
               )

      assert_http2_tls_failure(origin_error)

      assert {:error, trust_error} =
               get(url(dns, wire, "https"), ssl_options: ca(unrelated), protocols: [:http2])

      assert_http2_tls_failure(trust_error)
    end)
  end

  test "Finch SOCKS routing preserves numeric IPv6 destinations" do
    address = {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}
    dns = DNS.start(%{inet: :nxdomain, inet6: {:addresses, [address]}})
    wire = Wire.start(mode: :socks)

    assert {:ok, %{body: body}} =
             get("http://#{dns.host}/owned", proxy: {:socks5, {127, 0, 0, 1}, wire.port})

    assert body == Wire.body()
    assert_receive {:wire_socks, _, 4, ^address, 80}
  end

  test "approved Tor requests keep SOCKS remote DNS through the Finch entrypoint" do
    dns = public_dns()
    wire = Wire.start(mode: :socks)
    clear_config([Pleroma.HTTP.Onion, :enabled], true)
    clear_config([Pleroma.HTTP.Onion, :socks_port], wire.port)
    key = :binary.copy(<<9>>, 32)
    checksum = binary_part(:crypto.hash(:sha3_256, ".onion checksum" <> key <> <<3>>), 0, 2)
    host = Base.encode32(key <> checksum <> <<3>>, case: :lower, padding: false) <> ".onion"
    assert {:ok, %{status: 200}} = get("http://#{host}/owned")
    assert_receive {:wire_socks, _, 3, ^host, 80}, 1_000
    assert DNS.requests(dns) == []
  end

  for status <- [403, 407] do
    test "proxy #{status} cannot fall back to direct Finch" do
      dns = DNS.start(%{inet: {:addresses, [{8, 8, 8, 8}]}, inet6: :nxdomain})
      wire = Wire.start(mode: :connect, status: unquote(status))
      assert {:error, _} = get("http://#{dns.host}/owned", proxy: {{127, 0, 0, 1}, wire.port})
      assert_receive {:wire_connect, _, _}
      refute_receive {:wire_request, _, _, _}, 50
    end
  end

  defp positive(address, function) do
    owner = self()

    connect = fn target, port, options ->
      expected =
        if tuple_size(address) == 8,
          do: {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888},
          else: {8, 8, 8, 8}

      actual =
        if is_tuple(target), do: {:ok, target}, else: :inet.parse_address(to_charlist(target))

      assert {:ok, ^expected} = actual
      result = :meck.passthrough([address, port, options])

      if match?({:error, _}, result), do: send(owner, {:owned_transport_failure, result})
      result
    end

    with_mocks [
      {Mint.Core.Transport.TCP, [:passthrough], [connect: connect]},
      {Mint.Core.Transport.SSL, [:passthrough], [connect: connect]}
    ] do
      try do
        function.()
      after
        # Failed HTTP/2 connections may reconnect in the background. Retire
        # this fixture's idle pools before removing its transport injection.
        Enum.each(:sys.get_state(FinchPools).entries, fn {_key, entry} ->
          if entry.name == __MODULE__.Client and entry.active == 0,
            do: Finch.stop_pool(entry.name, entry.pool)
        end)
      end
    end
  end

  defp assert_http2_tls_failure(error) do
    # Dedicated HTTP/2 pools report readiness failure instead of forwarding
    # the TLS handshake error. Require the actual transport rejection too.
    assert %Finch.Error{reason: :pool_not_available} = error
    assert_receive {:owned_transport_failure, {:error, reason}}, 1_000
    assert tls_failure?(reason)
  end

  defp public_dns(address \\ {8, 8, 8, 8}) do
    if tuple_size(address) == 8,
      do: DNS.start(%{inet: :nxdomain, inet6: {:addresses, [address]}}),
      else: DNS.start(%{inet: {:addresses, [address]}, inet6: :nxdomain})
  end

  defp get(url, options \\ []) do
    {headers, options} = Keyword.pop(options, :headers, [])

    HTTP.get(
      url,
      headers,
      Keyword.merge(
        [
          public_only: true,
          proxy: false,
          connect_timeout: 1_000,
          recv_timeout: 1_000,
          pool_timeout: 1_000
        ],
        options
      )
    )
  end

  defp url(dns, wire, scheme \\ "http"), do: "#{scheme}://#{dns.host}:#{wire.port}/owned"
  defp ca(certificate), do: [cacertfile: String.to_charlist(certificate.ca)]
  defp tls_failure?({:tls_alert, _reason}), do: true
  defp tls_failure?(%{reason: reason}), do: tls_failure?(reason)
  defp tls_failure?(%{source: source}), do: tls_failure?(source)
  defp tls_failure?(_reason), do: false

  defp paused_proxy do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, reuseaddr: true])

    {:ok, {_, port}} = :inet.sockname(listener)
    parent = self()
    ref = make_ref()

    server =
      spawn(fn ->
        case :gen_tcp.accept(listener, 2_000) do
          {:ok, socket} ->
            try do
              assert proxy_headers(socket) =~ "CONNECT "
              :ok = :gen_tcp.send(socket, "HTTP/1.1 200 Connection Established\r\n\r\n")
              assert proxy_headers(socket) =~ "GET /owned HTTP/1.1"

              :ok =
                :gen_tcp.send(socket, [
                  "HTTP/1.1 200 OK\r\ncontent-length: ",
                  Integer.to_string(byte_size(Wire.body())),
                  "\r\nconnection: close\r\n\r\n"
                ])

              send(parent, {ref, :body_held, self()})

              receive do
                {^ref, :send_body} -> :gen_tcp.send(socket, Wire.body())
              after
                2_000 -> :ok
              end
            after
              :gen_tcp.close(socket)
            end

          {:error, _reason} ->
            :ok
        end
      end)

    on_exit(fn ->
      :gen_tcp.close(listener)
      if Process.alive?(server), do: Process.exit(server, :kill)
    end)

    %{port: port, ref: ref}
  end

  defp http2_peer(certificate) do
    reference = __MODULE__.HTTP2Listener

    start_supervised!(
      Plug.Cowboy.child_spec(
        scheme: :https,
        plug: {HTTP2Peer, self()},
        options: [
          ref: reference,
          ip: {127, 0, 0, 1},
          port: 0,
          certfile: certificate.cert,
          keyfile: certificate.key,
          transport_options: [num_acceptors: 1, max_connections: 4]
        ]
      )
    )

    %{port: :ranch.get_port(reference)}
  end

  defp http2_body_peer(certificate, body) do
    reference = __MODULE__.HTTP2BodyListener

    start_supervised!(
      Plug.Cowboy.child_spec(
        scheme: :https,
        plug: {HTTP2BodyPeer, {self(), body}},
        options: [
          ref: reference,
          ip: {127, 0, 0, 1},
          port: 0,
          certfile: certificate.cert,
          keyfile: certificate.key,
          transport_options: [num_acceptors: 1, max_connections: 4]
        ]
      )
    )

    %{port: :ranch.get_port(reference)}
  end

  defp proxy_headers(socket, bytes \\ <<>>) do
    assert byte_size(bytes) <= 16_384

    if String.contains?(bytes, "\r\n\r\n") do
      bytes
    else
      {:ok, chunk} = :gen_tcp.recv(socket, 0, 1_000)
      proxy_headers(socket, bytes <> chunk)
    end
  end
end

# end of finch_public_destination_test.exs
