# Project: Unfathomably outbound HTTP policy tests
# File: production_policy_test.exs
# Purpose: Exercise destination guards with the actual production environment.
# Responsibilities: Cover Hackney, redirect hops and intentional private peers.
# Does not open sockets, publish activities or modify production configuration.
defmodule Pleroma.HTTP.ProductionPolicyTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers

  alias Pleroma.HTTP

  import Mock

  setup do
    missing = make_ref()
    original = Application.get_env(:tesla, :adapter, missing)

    on_exit(fn ->
      case original do
        ^missing -> Application.delete_env(:tesla, :adapter)
        adapter -> Application.put_env(:tesla, :adapter, adapter)
      end
    end)

    Application.put_env(:tesla, :adapter, Tesla.Adapter.Hackney)
    clear_config(:env, :prod)
    clear_config([:http, :proxy_url], nil)
    clear_config([:http, :adapter], [])
    clear_config([:http, :private_address_allowlist], [])

    :ok
  end

  for url <- [
        "http://127.0.0.1/admin",
        "http://169.254.169.254/latest/meta-data",
        "http://[::1]/admin",
        "http://sub.localhost/admin",
        "http://[::ffff:0:127.0.0.1]/admin"
      ] do
    @url url
    test "production blocks #{url} before the adapter runs" do
      with_adapter_probe(fn ->
        assert {:error, :private_network_address} = HTTP.get(@url)
        refute_received {:adapter_called, _, _, _}
      end)
    end
  end

  test "untrusted pools cannot disable the production guard" do
    with_adapter_probe(fn ->
      for pool <- [:federation, :media, :rich_media] do
        assert {:error, :private_network_address} =
                 HTTP.get("http://127.0.0.1/admin", [], pool: pool, public_only: false)
      end

      refute_received {:adapter_called, _, _, _}
    end)
  end

  test "production checks private redirect targets before a second request" do
    with_adapter_probe(fn ->
      assert {:error, :private_network_address} = HTTP.get("http://8.8.8.8/private-redirect")
      assert_received {:adapter_called, "http://8.8.8.8/private-redirect", _, options}
      assert options[:follow_redirect] == false
      assert options[:force_redirect] == false
      refute_received {:adapter_called, "http://127.0.0.1/private-target", _, _}
    end)
  end

  test "production follows legitimate public redirects through the same guard" do
    with_adapter_probe(fn ->
      assert {:ok, %Tesla.Env{status: 200}} = HTTP.get("http://8.8.8.8/public-redirect")
      assert_received {:adapter_called, "http://8.8.8.8/public-redirect", first_headers, _}
      assert_received {:adapter_called, "http://8.8.4.4/public-target", second_headers, _}
      assert {"host", "8.8.8.8"} in first_headers
      assert {"host", "8.8.4.4"} in second_headers
    end)
  end

  test "disabling redirect following does not disable the initial guard" do
    with_adapter_probe(fn ->
      assert {:error, :private_network_address} =
               HTTP.get("http://127.0.0.1/admin", [], redirect_middleware: [])

      refute_received {:adapter_called, _, _, _}
    end)
  end

  test "preserves an operator's exact private-peer allowlist" do
    clear_config([:http, :private_address_allowlist], ["127.0.0.1"])

    with_adapter_probe(fn ->
      assert {:ok, %Tesla.Env{status: 200}} = HTTP.get("http://127.0.0.1/private-peer")
      assert_received {:adapter_called, "http://127.0.0.1/private-peer", _, _}
    end)
  end

  test "preserves explicitly trusted pools" do
    with_adapter_probe(fn ->
      assert {:ok, %Tesla.Env{status: 200}} =
               HTTP.get("http://127.0.0.1/operator-service", [], pool: :default)

      assert_received {:adapter_called, "http://127.0.0.1/operator-service", _, _}
    end)
  end

  test "preserves caller middleware on guarded public requests" do
    with_adapter_probe(fn ->
      middleware = [{Tesla.Middleware.Headers, [{"x-policy-test", "kept"}]}]

      assert {:ok, %Tesla.Env{status: 200}} =
               HTTP.get("http://8.8.8.8/public-target", [], tesla_middleware: middleware)

      assert_received {:adapter_called, "http://8.8.8.8/public-target", headers, _}
      assert {"x-policy-test", "kept"} in headers
    end)
  end

  defp with_adapter_probe(fun) do
    owner = self()

    with_mock Tesla.Adapter.Hackney,
      call: fn env, options ->
        # Match Hackney's option merge so the probe observes per-request policy,
        # rather than only the adapter defaults supplied by Tesla's client.
        options = Tesla.Adapter.opts(env, options)
        send(owner, {:adapter_called, env.url, env.headers, options})

        case URI.parse(env.url).path do
          "/private-redirect" ->
            {:ok,
             %{env | status: 302, headers: [{"location", "http://127.0.0.1/private-target"}]}}

          "/public-redirect" ->
            {:ok, %{env | status: 302, headers: [{"location", "http://8.8.4.4/public-target"}]}}

          _ ->
            {:ok, %{env | status: 200, body: "test response", headers: []}}
        end
      end do
      fun.()
    end
  end
end

# end of production_policy_test.exs
