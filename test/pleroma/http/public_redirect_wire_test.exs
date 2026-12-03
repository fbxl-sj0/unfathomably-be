# Project: Unfathomably outbound transport qualification
# File: public_redirect_wire_test.exs
# Purpose: Verify redirect admission and budgets through actual adapter sockets.
# Responsibilities: Owned CONNECT peers, real DNS and finite redirect chains.
# Does not route Internet traffic, replace adapters or publish social activities.
defmodule Pleroma.HTTP.PublicRedirectWireTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP
  alias Pleroma.NativeDNSFixture, as: DNS
  alias Pleroma.NativeHTTPWireFixture, as: Wire

  setup %{adapter: adapter} do
    clear_config(:env, :prod)
    clear_config([:rich_media, :additional_allowed_ports], [])
    clear_config([:http, :private_address_allowlist], [])
    clear_config([:http, :adapter], [])
    clear_config([:http, :proxy_url], nil)
    clear_config([Pleroma.Gun], Pleroma.Gun.API)
    original = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, adapter)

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

    Enum.each(variables, fn {key, _} -> System.delete_env(key) end)

    on_exit(fn ->
      Application.put_env(:tesla, :adapter, original)

      Enum.each(variables, fn {key, value} ->
        if value, do: System.put_env(key, value), else: System.delete_env(key)
      end)
    end)

    if match?({Tesla.Adapter.Finch, _}, adapter),
      do: start_supervised!({Finch, name: __MODULE__.Client})

    :ok
  end

  for adapter <- [
        Tesla.Adapter.Gun,
        Tesla.Adapter.Hackney,
        {Tesla.Adapter.Finch, name: __MODULE__.Client}
      ] do
    @tag adapter: adapter
    test "#{inspect(adapter)} rejects a redirect to an unapproved public port" do
      source = public_dns()

      wire =
        proxy(fn _request, _body ->
          response(302, "http://#{source.host}:9200/private")
        end)

      assert {:error, :disallowed_destination_port} =
               get(source, wire, rich_media_options())

      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      refute_receive {:wire_connect, _, _}, 50
      refute_receive {:wire_request, _, _, _}, 50
    end

    @tag adapter: adapter
    test "#{inspect(adapter)} follows a redirect to an explicitly allowed port" do
      clear_config([:rich_media, :additional_allowed_ports], [9200])
      source = public_dns()

      wire =
        proxy(
          fn request, _body ->
            if String.starts_with?(request, "GET /start "),
              do: response(302, "http://#{source.host}:9200/finished"),
              else: response(200)
          end,
          2
        )

      assert {:ok, %{status: 200}} = get(source, wire, rich_media_options())

      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      ref = wire.ref
      assert_receive {:wire_connect, ^ref, request}, 1_000
      assert String.starts_with?(request, "CONNECT 8.8.8.8:9200 ")
      assert_receive {:wire_request, ^ref, request, ""}, 1_000
      assert String.starts_with?(request, "GET /finished ")
      assert String.downcase(request) =~ "\r\nhost: #{source.host}:9200\r\n"
    end

    @tag adapter: adapter
    test "#{inspect(adapter)} rejects a private DNS redirect after receiving it on the wire" do
      source = public_dns()
      owner = self()

      wire =
        proxy(fn _request, _body ->
          before = length(DNS.requests(source))

          :ok =
            DNS.replace_responses(
              source,
              %{inet: {:addresses, [{127, 0, 0, 1}]}, inet6: :nxdomain}
            )

          send(owner, {:redirect_dns_replaced, before})
          response(302, "/private")
        end)

      assert {:error, :private_network_address} = get(source, wire)
      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      assert_receive {:redirect_dns_replaced, before}, 1_000
      assert length(DNS.requests(source)) > before
      refute_receive {:wire_request, _, _, _}, 50
      refute_receive {:wire_connect, _, _}, 50
    end

    @tag adapter: adapter
    test "#{inspect(adapter)} rejects IPv6 transition-address redirects on the wire" do
      source = public_dns()

      wire =
        proxy(fn _request, _body ->
          "HTTP/1.1 302 Found\r\n" <>
            "Location: http://[2002:7f00:1::]/private\r\n" <>
            "Content-Length: 0\r\n" <>
            "Connection: close\r\n\r\n"
        end)

      assert {:error, :private_network_address} = get(source, wire)
      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      refute_receive {:wire_connect, _, _}, 50
      refute_receive {:wire_request, _, _, _}, 50
    end

    @tag adapter: adapter
    test "#{inspect(adapter)} follows relative redirects using the original authority" do
      source = public_dns()

      wire =
        proxy(
          fn request, _body ->
            if String.starts_with?(request, "GET /start "),
              do: response(302, "/finished"),
              else: response(200)
          end,
          2
        )

      assert {:ok, %{status: 200, body: "owned redirect result"}} = get(source, wire)
      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      assert_request(wire, "/finished", source.host)
      refute_receive {:wire_request, _, _, _}, 50
    end

    @tag adapter: adapter
    @tag :native_redirect_budget
    test "#{inspect(adapter)} enforces the redirect budget on actual responses" do
      source = public_dns()
      wire = proxy(fn _request, _body -> response(302, "/again") end, 6)

      result = get(source, wire)

      assert result == {:error, {Tesla.Middleware.FollowRedirects, :too_many_redirects}},
             "redirect result=#{inspect(result)}; wire=#{inspect(wire_events())}"

      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      for _ <- 1..5, do: assert_request(wire, "/again", source.host)
      ref = wire.ref
      for _ <- 1..6, do: assert_receive({:wire_accepted, ^ref}, 1_000)
      refute_receive {:wire_request, _, _, _}, 50
    end

    @tag adapter: adapter
    test "#{inspect(adapter)} leaves redirects untouched when following is disabled" do
      source = public_dns()
      wire = proxy(fn _request, _body -> response(302, "/finished") end)

      assert {:ok, %{status: 302}} = get(source, wire, redirect_middleware: [])
      assert_connect(wire)
      assert_request(wire, "/start", source.host)
      refute_receive {:wire_request, _, _, _}, 50
    end
  end

  defp public_dns,
    do: DNS.start(%{inet: {:addresses, [{8, 8, 8, 8}]}, inet6: :nxdomain})

  defp proxy(reply, requests \\ 1) do
    # Each response closes its tunnel. Accept exactly the finite number of
    # hops under test rather than requiring an adapter to reuse a connection.
    Wire.start(
      mode: :connect,
      connections: requests,
      accept_timeout: 10_000,
      observe_accepts: true,
      reply: reply
    )
  end

  defp get(dns, wire, options \\ []) do
    HTTP.get(
      "http://#{dns.host}/start",
      [],
      Keyword.merge(
        [
          public_only: true,
          pool: :federation,
          proxy: {{127, 0, 0, 1}, wire.port},
          connect_timeout: 1_000,
          recv_timeout: 1_000,
          pool_timeout: 1_000
        ],
        options
      )
    )
  end

  defp rich_media_options do
    [
      pool: :rich_media,
      public_only: true,
      redirect_middleware: [
        Tesla.Middleware.FollowRedirects,
        {Pleroma.Tesla.Middleware.AllowedPorts,
         additional_ports: Pleroma.Config.get([:rich_media, :additional_allowed_ports], [])}
      ]
    ]
  end

  defp assert_request(wire, path, host) do
    ref = wire.ref
    assert_receive {:wire_request, ^ref, request, ""}, 1_000
    assert String.starts_with?(request, "GET #{path} ")
    assert String.downcase(request) =~ "\r\nhost: #{host}\r\n"
  end

  defp assert_connect(wire) do
    ref = wire.ref
    assert_receive {:wire_connect, ^ref, request}, 1_000
    assert String.starts_with?(request, "CONNECT 8.8.8.8:80 ")
  end

  defp wire_events do
    {:messages, messages} = Process.info(self(), :messages)

    %{
      counts: Enum.frequencies_by(messages, &elem(&1, 0)),
      paths:
        for(
          {:wire_request, _, request, _} <- messages,
          do: request |> String.split("\r\n", parts: 2) |> hd()
        ),
      failures: for({:wire_accept_failed, _, reason} <- messages, do: reason)
    }
  end

  defp response(200),
    do: "HTTP/1.1 200 OK\r\nContent-Length: 21\r\nConnection: close\r\n\r\nowned redirect result"

  defp response(302, location),
    do:
      "HTTP/1.1 302 Found\r\nLocation: #{location}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
end

# end of public_redirect_wire_test.exs
