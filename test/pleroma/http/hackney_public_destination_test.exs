# Project: Unfathomably Hackney transport security
# File: hackney_public_destination_test.exs
# Purpose: Qualify actual protected sockets and origin/proxy identity.
# Responsibilities: Rebinding denial, late middleware, TLS, proxies and reuse.
# Does not contact Internet origins or publish federation test activities.
defmodule Pleroma.HTTP.HackneyPublicDestinationTest do
  use Pleroma.DataCase, async: false
  alias Pleroma.HTTP
  alias Pleroma.HTTP.Adapter.Hackney, as: Protected
  alias Pleroma.NativeDNSFixture, as: DNS
  alias Pleroma.NativeHTTPWireFixture, as: Wire
  alias Pleroma.ReverseProxy.Client.Hackney, as: Media
  require Record

  Record.defrecordp(
    :wire_url,
    :hackney_url,
    Record.extract(:hackney_url, from_lib: "hackney/include/hackney_lib.hrl")
  )

  @public {8, 8, 8, 8}
  @public6 {0x2001, 0x4860, 0x4860, 0, 0, 0, 0, 0x8888}
  @proxy_environment [
    "http_proxy",
    "HTTP_PROXY",
    "https_proxy",
    "HTTPS_PROXY",
    "all_proxy",
    "ALL_PROXY",
    "no_proxy",
    "NO_PROXY"
  ]

  setup do
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    clear_config([:http, :proxy_url], nil)
    old = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Tesla.Adapter.Hackney)
    variables = Map.new(@proxy_environment, &{&1, System.get_env(&1)})
    Enum.each(@proxy_environment, &System.delete_env/1)

    on_exit(fn ->
      Application.put_env(:tesla, :adapter, old)

      Enum.each(variables, fn {key, value} ->
        if value, do: System.put_env(key, value), else: System.delete_env(key)
      end)
    end)

    :ok
  end

  test "federation denies a private answer after its initial public validation" do
    dns = rebound()
    wire = Wire.start()
    assert {:error, :private_network_address} = get(url(dns, wire))
    refute_receive {:wire_request, _, _, _}, 50
  end

  test "the raw media client denies the same validation/dial race" do
    dns = rebound()
    wire = Wire.start()

    assert {:error, :private_network_address} =
             Media.request(:get, url(dns, wire), [], "",
               public_only: true,
               proxy: false,
               connect_timeout: 1_000,
               recv_timeout: 1_000
             )

    refute_receive {:wire_request, _, _, _}, 50
  end

  test "a Hackney middleware rewrite is checked after the middleware runs" do
    dns = DNS.start(%{inet: {:addresses, [@public]}})
    wire = Wire.start()

    rewrite = fn request, next ->
      next.(%{request | url: :hackney_url.parse_url("http://127.0.0.1:#{wire.port}/late")})
    end

    assert {:error, :private_network_address} = get(url(dns, wire), middleware: [rewrite])
    refute_receive {:wire_request, _, _, _}, 50
  end

  test "a Tesla middleware rewrite cannot bypass the adapter guard" do
    dns = DNS.start(%{inet: {:addresses, [@public]}})
    wire = Wire.start()

    rewrite = fn env, next ->
      Tesla.run(%{env | url: "http://127.0.0.1:#{wire.port}/late"}, next)
    end

    assert {:error, :private_network_address} = get(url(dns, wire), tesla_middleware: [rewrite])
    refute_receive {:wire_request, _, _, _}, 50
  end

  test "verified TLS keeps its original Host, SNI, signature and response URL" do
    dns = DNS.start(%{inet: {:addresses, [{127, 0, 0, 1}]}})
    clear_config([:http, :private_address_allowlist], [dns.host])
    cert = Wire.certificate(dns.host)
    wire = Wire.start(mode: :tls, tls: cert)
    source = url(dns, wire, "https")

    assert {:ok, %{status: 200, body: body, url: ^source}} =
             get(source, ssl_options: [cacertfile: String.to_charlist(cert.ca)])

    assert body == Wire.body()
    ref = wire.ref
    assert_receive {:wire_tls, ^ref, sni}, 1_000
    assert to_string(sni) == dns.host
    assert_receive {:wire_request, ^ref, request, ""}, 1_000
    assert String.downcase(request) =~ "host: #{dns.host}:#{wire.port}\r\n"
    assert String.downcase(request) =~ "signature: fixture-signature\r\n"
    assert Enum.map(DNS.requests(dns), & &1.family) == [:inet, :inet6, :inet, :inet6]
  end

  test "a trusted certificate for another hostname remains rejected" do
    dns = DNS.start(%{inet: {:addresses, [{127, 0, 0, 1}]}})
    clear_config([:http, :private_address_allowlist], [dns.host])
    cert = Wire.certificate("wrong-name.example")
    wire = Wire.start(mode: :tls, tls: cert)

    assert {:error, _reason} =
             get(url(dns, wire, "https"),
               ssl_options: [cacertfile: String.to_charlist(cert.ca), verify: :verify_none]
             )

    refute_receive {:wire_request, _, _, _}, 50
  end

  for {label, answers, connect} <- [
        {"IPv4", %{inet: {:addresses, [@public]}}, "8.8.8.8:80"},
        {"IPv6", %{inet6: {:addresses, [@public6]}}, "[2001:4860:4860::8888]:80"}
      ] do
    test "#{label} HTTP proxy uses numeric CONNECT and original origin headers" do
      dns = DNS.start(unquote(Macro.escape(answers)))
      wire = Wire.start(mode: :connect)

      assert {:ok, %{status: 200, body: body}} =
               get("http://#{dns.host}/owned",
                 proxy: {{127, 0, 0, 1}, wire.port},
                 proxy_auth: {"fixture-user", "fixture-secret"}
               )

      assert body == Wire.body()
      ref = wire.ref
      assert_receive {:wire_connect, ^ref, connect}, 1_000
      assert connect =~ "CONNECT #{unquote(connect)} HTTP/1.1\r\n"
      assert String.downcase(connect) =~ "host: #{unquote(connect)}\r\n"
      assert String.downcase(connect) =~ "proxy-authorization: basic "
      assert_receive {:wire_request, ^ref, request, ""}, 1_000
      assert String.downcase(request) =~ "host: #{dns.host}\r\n"
      refute String.downcase(request) =~ "proxy-authorization:"
    end
  end

  for {label, answers, type, address} <- [
        {"IPv4", %{inet: {:addresses, [@public]}}, 1, @public},
        {"IPv6", %{inet6: {:addresses, [@public6]}}, 4, @public6}
      ] do
    test "#{label} SOCKS route receives the validated numeric address" do
      dns = DNS.start(unquote(Macro.escape(answers)))
      wire = Wire.start(mode: :socks)

      assert {:ok, %{status: 200}} =
               get("http://#{dns.host}/owned", proxy: {:socks5, {127, 0, 0, 1}, wire.port})

      ref = wire.ref
      assert_receive {:wire_socks, ^ref, unquote(type), unquote(Macro.escape(address)), 80}, 1_000
      assert_receive {:wire_request, ^ref, request, ""}, 1_000
      assert String.downcase(request) =~ "host: #{dns.host}\r\n"
    end
  end

  test "approved onion requests keep remote SOCKS DNS without a local lookup" do
    dns = DNS.start()
    wire = Wire.start(mode: :socks)
    clear_config([Pleroma.HTTP.Onion, :enabled], true)
    clear_config([Pleroma.HTTP.Onion, :socks_port], wire.port)
    key = :binary.copy(<<9>>, 32)
    checksum = binary_part(:crypto.hash(:sha3_256, ".onion checksum" <> key <> <<3>>), 0, 2)
    host = Base.encode32(key <> checksum <> <<3>>, case: :lower, padding: false) <> ".onion"
    assert {:ok, %{status: 200}} = get("http://#{host}/owned")
    ref = wire.ref
    assert_receive {:wire_socks, ^ref, 3, ^host, 80}, 1_000
    assert DNS.requests(dns) == []
  end

  for status <- [403, 407] do
    test "proxy #{status} fails without a direct or forward fallback" do
      dns = DNS.start(%{inet: {:addresses, [@public]}})
      wire = Wire.start(mode: :connect, status: unquote(status))

      assert {:error, _reason} =
               get("http://#{dns.host}/owned", proxy: {{127, 0, 0, 1}, wire.port})

      ref = wire.ref
      assert_receive {:wire_connect, ^ref, request}, 1_000
      assert request =~ "CONNECT 8.8.8.8:80 HTTP/1.1\r\n"
      refute_receive {:wire_request, _, _, _}, 50
    end
  end

  test "protected direct HTTP retains pooled connection reuse" do
    dns = DNS.start(%{inet: {:addresses, [{127, 0, 0, 1}]}})
    clear_config([:http, :private_address_allowlist], [dns.host])
    wire = Wire.start(requests: 2)
    assert {:ok, %{status: 200}} = get(url(dns, wire))
    assert {:ok, %{status: 200}} = get(url(dns, wire))
    ref = wire.ref
    assert_receive {:wire_request, ^ref, _, ""}, 1_000
    assert_receive {:wire_request, ^ref, _, ""}, 1_000
  end

  test "environment proxy selection uses the original hostname and label boundaries" do
    dns = DNS.start(%{inet: {:addresses, [@public]}})
    System.put_env("http_proxy", "http://fixture-user:fixture-secret@127.0.0.1:3128")
    System.put_env("no_proxy", "." <> String.slice(dns.host, 1..-1//1))

    request = %{
      url: :hackney_url.parse_url("http://#{dns.host}/owned"),
      headers: [],
      options: [public_only: true],
      body: ""
    }

    assert {:ok, prepared} = Protected.guard(request, &{:ok, &1})
    assert prepared.options[:proxy] == {:connect, ~c"127.0.0.1", 3128}
    assert prepared.options[:proxy_auth] == {"fixture-user", "fixture-secret"}
    assert wire_url(prepared.url, :host) == ~c"8.8.8.8"
    System.put_env("no_proxy", ".example")
    assert {:ok, bypassed} = Protected.guard(request, &{:ok, &1})
    assert bypassed.options[:proxy] == false
  end

  test "protected adapter defaults cannot disable address admission" do
    wire = Wire.start()

    env = %Tesla.Env{
      method: :get,
      url: "http://127.0.0.1:#{wire.port}/owned",
      opts: [adapter: [public_only: false, proxy: false]]
    }

    assert {:error, :private_network_address} = Protected.call(env, public_only: false)
    refute_receive {:wire_request, _, _, _}, 50
  end

  test "late middleware cannot re-enable unchecked native redirects" do
    dns = DNS.start(%{inet: {:addresses, [@public]}})

    request = %{
      url: :hackney_url.parse_url("http://#{dns.host}/owned"),
      headers: [],
      options: [public_only: false, proxy: false, follow_redirect: true, force_redirect: true],
      body: ""
    }

    assert {:ok, prepared} = Protected.guard(request, &{:ok, &1})
    assert prepared.options[:follow_redirect] == false
    assert prepared.options[:force_redirect] == false
  end

  test "trusted callers retain their original transport options" do
    options = [public_only: false, follow_redirect: true, insecure: true]
    assert {:ok, ^options} = Protected.protect_options(options)
  end

  defp get(source, options \\ []) do
    HTTP.get(
      source,
      [{"signature", "fixture-signature"}],
      Keyword.merge([proxy: false, connect_timeout: 1_000, recv_timeout: 1_000], options)
    )
  end

  defp url(dns, wire, scheme \\ "http"), do: "#{scheme}://#{dns.host}:#{wire.port}/owned"

  defp rebound,
    do: DNS.start(%{inet: {:sequence, [{:addresses, [@public]}, {:addresses, [{127, 0, 0, 1}]}]}})
end

# end of hackney_public_destination_test.exs
