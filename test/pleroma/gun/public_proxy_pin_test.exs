# Project: Unfathomably outbound proxy security
# File: public_proxy_pin_test.exs
# Purpose: Verify destination pinning on actual Gun and loopback proxy sockets.
# Responsibilities: Numeric CONNECT, origin authority, credentials and refusals.
# Does not contact Internet origins or run a production proxy.

defmodule Pleroma.Gun.PublicProxyPinTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Gun
  alias Pleroma.Gun.Conn
  alias Pleroma.NativeDNSFixture, as: DNSFixture

  @ipv4 {8, 8, 8, 8}
  @ipv6 {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}
  @body "private proxy fixture"

  setup do
    # Real Gun links its owner. Refusal closes the owned connection, which
    # must be observed as a transport result rather than killing the test.
    Process.flag(:trap_exit, true)
    clear_config(Gun, Pleroma.Gun.API)
    clear_config(:env, :prod)
    :ok
  end

  for {label, responses, authority} <- [
        {"IPv4", %{inet: {:addresses, [@ipv4]}}, "8.8.8.8:80"},
        {"IPv6", %{inet6: {:addresses, [@ipv6]}}, "[2001:4860:4860::8888]:80"}
      ] do
    test "protected HTTP pins #{label} while retaining origin headers" do
      fixture = DNSFixture.start(unquote(Macro.escape(responses)))
      proxy = start_proxy()
      uri = URI.parse("http://#{fixture.host}/actor?fixture=1")

      assert {:ok, connection, :http, tunnel} =
               Conn.open(uri,
                 public_only: true,
                 proxy: {{127, 0, 0, 1}, proxy.port},
                 proxy_auth: {"fixture-user", "fixture-password"},
                 retry: 0,
                 connect_timeout: 2_000
               )

      on_exit(fn -> Gun.close(connection) end)
      assert_request(connection, tunnel, uri)
      assert_receive {:proxy_exchange, first, origin}, 2_000

      assert first =~ "CONNECT #{unquote(authority)} HTTP/1.1\r\n"

      assert String.downcase(first) =~
               "proxy-authorization: basic " <>
                 String.downcase(Base.encode64("fixture-user:fixture-password"))

      assert is_reference(tunnel)
      assert origin =~ "GET /actor?fixture=1 HTTP/1.1\r\n"
      assert String.downcase(origin) =~ "host: #{fixture.host}\r\n"
      assert String.downcase(origin) =~ "signature: fixture-signature\r\n"
      refute String.downcase(origin) =~ "proxy-authorization:"
      assert Enum.map(DNSFixture.requests(fixture), & &1.family) == [:inet, :inet6]
    end
  end

  for status <- [403, 407] do
    test "protected HTTP refuses proxy #{status} without forward fallback" do
      proxy = start_proxy(unquote(status))

      expected =
        if unquote(status) == 407,
          do: :proxy_auth_failed,
          else: {:proxy_connect_failed, unquote(status)}

      assert {:error, ^expected} =
               Conn.open(URI.parse("http://8.8.8.8/actor"),
                 public_only: true,
                 proxy: {{127, 0, 0, 1}, proxy.port},
                 retry: 0,
                 connect_timeout: 2_000
               )

      assert_receive {:proxy_refused, request}, 2_000
      assert request =~ "CONNECT 8.8.8.8:80 HTTP/1.1\r\n"
      refute_receive {:proxy_exchange, _, _}, 50
    end
  end

  test "trusted HTTP retains the forward proxy contract" do
    proxy = start_proxy()
    uri = URI.parse("http://trusted.example/actor?fixture=1")

    assert {:ok, connection, :http, :forward_proxy} =
             Conn.open(uri,
               public_only: false,
               proxy: {{127, 0, 0, 1}, proxy.port},
               retry: 0,
               connect_timeout: 2_000
             )

    on_exit(fn -> Gun.close(connection) end)
    assert_request(connection, :forward_proxy, uri)
    assert_receive {:proxy_exchange, first, nil}, 2_000
    assert first =~ "GET http://trusted.example/actor?fixture=1 HTTP/1.1\r\n"
  end

  test "mixed public and private DNS answers fail before connecting to a proxy" do
    fixture =
      DNSFixture.start(%{
        inet: {:addresses, [@ipv4]},
        inet6: {:addresses, [{0, 0, 0, 0, 0, 0, 0, 1}]}
      })

    proxy = start_proxy()

    assert {:error, :private_network_address} =
             Conn.open(URI.parse("http://#{fixture.host}/actor"),
               public_only: true,
               proxy: {{127, 0, 0, 1}, proxy.port},
               retry: 0,
               connect_timeout: 2_000
             )

    refute_receive {:proxy_accepted, _}, 50
  end

  defp assert_request(connection, tunnel, uri) do
    # Only the preimage uses absolute-form. Keeping this branch lets the old
    # implementation finish a real proxy exchange before failing its numeric
    # CONNECT assertion, rather than failing on an unconfigured mock.
    target =
      if tunnel == :forward_proxy,
        do: URI.to_string(uri),
        else: "/actor?fixture=1"

    opts = if is_reference(tunnel), do: %{tunnel: tunnel}, else: %{}

    request =
      :gun.request(
        connection,
        "GET",
        target,
        [{"host", uri.host}, {"signature", "fixture-signature"}],
        "",
        opts
      )

    assert {:response, :nofin, 200, _headers} = :gun.await(connection, request, 2_000)
    assert {:ok, @body} = :gun.await_body(connection, request, 2_000)
  end

  defp start_proxy(status \\ 200) do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, reuseaddr: true])

    {:ok, {{127, 0, 0, 1}, port}} = :inet.sockname(listener)
    parent = self()

    server =
      spawn(fn ->
        case :gen_tcp.accept(listener, 5_000) do
          {:ok, socket} -> serve_proxy(socket, parent, status)
          {:error, :closed} -> :ok
        end
      end)

    on_exit(fn ->
      if Process.alive?(server), do: Process.exit(server, :kill)
      :gen_tcp.close(listener)
    end)

    %{server: server, port: port}
  end

  defp serve_proxy(socket, parent, status) do
    send(parent, {:proxy_accepted, self()})
    first = read_headers(socket)

    cond do
      first == :closed ->
        :ok

      status != 200 ->
        :ok =
          :gen_tcp.send(socket, "HTTP/1.1 #{status} Refused\r\nContent-Length: 0\r\n\r\n")

        send(parent, {:proxy_refused, first})

      String.starts_with?(first, "CONNECT ") ->
        :ok = :gen_tcp.send(socket, "HTTP/1.1 200 Connection Established\r\n\r\n")
        origin = read_headers(socket)
        respond(socket)
        send(parent, {:proxy_exchange, first, origin})

      true ->
        respond(socket)
        send(parent, {:proxy_exchange, first, nil})
    end

    :gen_tcp.close(socket)
  end

  defp read_headers(socket, bytes \\ "") do
    # The fixture consumes headers only, with a small finite byte/time budget.
    # No origin is dialled: successful CONNECT is terminated by this fixture.
    assert byte_size(bytes) <= 16_384

    if String.ends_with?(bytes, "\r\n\r\n") do
      bytes
    else
      case :gen_tcp.recv(socket, 0, 2_000) do
        {:ok, part} -> read_headers(socket, bytes <> part)
        {:error, :closed} -> :closed
      end
    end
  end

  defp respond(socket) do
    :ok =
      :gen_tcp.send(socket, [
        "HTTP/1.1 200 OK\r\nContent-Length: #{byte_size(@body)}\r\nConnection: close\r\n\r\n",
        @body
      ])
  end
end

# end of public_proxy_pin_test.exs
