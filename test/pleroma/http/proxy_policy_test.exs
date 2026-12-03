# Project: Unfathomably outbound proxy policy
# File: proxy_policy_test.exs
# Purpose: Prove malformed routing fails before a connection is attempted.
# Responsibilities: Legacy forms, capability boundaries and secret-safe errors.
# Does not open sockets, publish activities or change production configuration.
defmodule Pleroma.HTTP.ProxyPolicyTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Gun.Conn
  alias Pleroma.HTTP
  alias Pleroma.HTTP.AdapterHelper
  alias Pleroma.HTTP.ProxyPolicy

  setup do
    original = Application.get_env(:tesla, :adapter)
    on_exit(fn -> Application.put_env(:tesla, :adapter, original) end)
    Application.put_env(:tesla, :adapter, Tesla.Adapter.Gun)
    clear_config(:env, :prod)
    clear_config([:http, :private_address_allowlist], [])
    clear_config([:http, :proxy_url], nil)
    clear_config([:http, :adapter], [])
    :ok
  end

  for {name, proxy} <- [
        {"missing port", "not-a-proxy"},
        {"unsupported URI configuration", "http://user:fixture-secret@proxy.invalid:3128"},
        {"unknown transport", {:unsupported, "localhost", 3128}},
        {"zero SOCKS port", {:socks5, "localhost", 0}},
        {"overflowing port", "127.0.0.1:65536"},
        {"invalid address", {:socks5, {127, 0, 0, 999}, 9050}}
      ] do
    @proxy proxy
    @tag :proxy_policy_boundary
    test "#{name} never becomes a direct request" do
      clear_config([:http, :proxy_url], @proxy)

      with_open_probe(fn ->
        for pool <- [:federation, :media, :rich_media, :default] do
          assert {:error, :invalid_proxy_configuration} =
                   HTTP.get("http://8.8.8.8/proxy-policy", [],
                     pool: pool,
                     redirect_middleware: []
                   )
        end

        refute_received {:owned_connection_attempt, _}
      end)
    end
  end

  test "preserves supported socket proxy representations without resolving them" do
    for proxy <- [
          nil,
          false,
          {{127, 0, 0, 1}, 3128},
          {{0, 0, 0, 0, 0, 0, 0, 1}, 9050},
          {~c"localhost", 3128},
          {:socks5, "localhost", 9050},
          {:socks4, :localhost, 9050},
          {:socks, {127, 0, 0, 1}, 9050}
        ] do
      assert :ok = ProxyPolicy.check(env(proxy))
    end
  end

  test "rejects malformed effective routes with normal error tuples" do
    for proxy <- [
          :unknown,
          {"", 3128},
          {"localhost", 0},
          {"localhost", 65_536},
          {{127, 0, 0, 256}, 3128},
          {:socks5, [?a, -1], 9050},
          {"proxy.invalid\r\nhost: other", 3128},
          {<<255>>, 3128},
          {:unknown, "localhost", 3128},
          {:http, "localhost", 3128, []}
        ] do
      assert {:error, :invalid_proxy_configuration} = ProxyPolicy.check(env(proxy))
    end
  end

  test "legacy parser validates tuple types, IP hosts and port bounds" do
    assert AdapterHelper.format_proxy(false) == nil

    assert {:ok, :socks5, {127, 0, 0, 1}, 9050} =
             AdapterHelper.parse_proxy({:socks5, {127, 0, 0, 1}, 9050})

    assert {:ok, ~c"localhost", 3128} = AdapterHelper.parse_proxy("localhost:3128")
    assert {:error, :invalid_proxy_port} = AdapterHelper.parse_proxy("localhost:0")
    assert {:error, :invalid_proxy_port} = AdapterHelper.parse_proxy("localhost:65536")
    assert {:error, :invalid_proxy} = AdapterHelper.parse_proxy({:unknown, :localhost, 9050})
    assert {:error, :invalid_proxy} = AdapterHelper.parse_proxy(42)
  end

  test "URL proxy options retain capable adapters but cannot bypass Gun routing" do
    proxy = "http://user:fixture-secret@proxy.invalid:3128"
    assert {:error, :invalid_proxy_configuration} = ProxyPolicy.check(env(proxy))

    for adapter <- [Tesla.Adapter.Hackney, {Tesla.Adapter.Finch, name: MyFinch}] do
      Application.put_env(:tesla, :adapter, adapter)
      assert :ok = ProxyPolicy.check(env(proxy))
      assert :ok = ProxyPolicy.check(env("https://proxy.invalid"))
      assert :ok = ProxyPolicy.check(env("proxy.invalid:3128"))

      assert {:error, :invalid_proxy_configuration} =
               ProxyPolicy.check(env("ftp://proxy.invalid"))
    end
  end

  test "a cleared global setting allows the default direct route" do
    clear_config([:http, :proxy_url], "")
    assert :ok = ProxyPolicy.check(%Tesla.Env{})
    assert {:error, :invalid_proxy_configuration} = ProxyPolicy.check(env(""))
  end

  test "explicit caller overrides remain explicit despite invalid global configuration" do
    clear_config([:http, :proxy_url], "invalid")
    assert {:error, :invalid_proxy_configuration} = ProxyPolicy.check(%Tesla.Env{})

    for proxy <- [nil, false, {{127, 0, 0, 1}, 3128}] do
      assert :ok = ProxyPolicy.check(env(proxy))
    end
  end

  test "invalid proxy diagnostics never include supplied credentials" do
    clear_config([:http, :proxy_url], "http://user:fixture-secret@proxy.invalid:3128")

    log =
      capture_log(fn ->
        with_open_probe(fn ->
          assert {:error, :invalid_proxy_configuration} =
                   HTTP.get("http://8.8.8.8/proxy-policy")

          refute_received {:owned_connection_attempt, _}
        end)
      end)

    refute log =~ "fixture-secret"
    refute log =~ "user:"
    assert log =~ "Invalid outbound proxy configuration"
  end

  @tag :proxy_policy_boundary
  test "unsupported caller proxy options are rejected before route selection" do
    with_open_probe(fn ->
      for proxy <- [{:unknown, "localhost", 3128}, "http://proxy.invalid:3128"] do
        assert {:error, :invalid_proxy_configuration} =
                 HTTP.get("http://8.8.8.8/proxy-policy", [], proxy: proxy)
      end

      refute_received {:owned_connection_attempt, _}
    end)
  end

  test "a valid explicit proxy keeps its original options at the connection boundary" do
    clear_config([:http, :proxy_url], "invalid")
    proxy = {{127, 0, 0, 1}, 3128}

    with_open_probe(fn ->
      assert {:error, :owned_connection_refusal} =
               HTTP.get("http://8.8.8.8/proxy-policy", [], proxy: proxy)

      assert_received {:owned_connection_attempt, options}
      assert options[:proxy] == proxy
      assert options[:public_only]
    end)
  end

  defp env(proxy), do: %Tesla.Env{opts: [adapter: [proxy: proxy]]}

  defp with_open_probe(function) do
    owner = self()

    with_mock Conn,
      open: fn _uri, options ->
        send(owner, {:owned_connection_attempt, options})
        {:error, :owned_connection_refusal}
      end do
      function.()
    end
  end
end

# end of proxy_policy_test.exs
