# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: http_test.exs
# Purpose: Verify the HTTP wrapper's request and transport contracts.
# Responsibilities: Exercise result handling, adapter policy and redirects.
# Does not rely on live remote responses.

defmodule Pleroma.HTTPTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers
  import Tesla.Mock
  alias Pleroma.HTTP

  setup do
    mock(fn
      %{method: :head, url: "http://example.com/hello"} ->
        %Tesla.Env{status: 200, body: ""}

      %{method: :get, url: "http://example.com/hello", headers: headers} ->
        if {"content-type", "application/json"} in headers do
          json(%{"my" => "data"})
        else
          %Tesla.Env{status: 200, body: "hello"}
        end

      %{method: :post, url: "http://example.com/world"} ->
        %Tesla.Env{status: 200, body: "world"}
    end)

    :ok
  end

  test "Gun requests return a normal error when HTTP pool supervision is absent" do
    missing = make_ref()
    original_adapter = Application.get_env(:tesla, :adapter, missing)
    limiter_key = Module.concat(ConcurrentLimiter, :"Pleroma.Gun.ConnectionPool.federation")
    original_limiter = :persistent_term.get(limiter_key, missing)

    on_exit(fn ->
      case original_adapter do
        ^missing -> Application.delete_env(:tesla, :adapter)
        adapter -> Application.put_env(:tesla, :adapter, adapter)
      end

      case original_limiter do
        ^missing -> :persistent_term.erase(limiter_key)
        limiter -> :persistent_term.put(limiter_key, limiter)
      end
    end)

    Application.put_env(:tesla, :adapter, Tesla.Adapter.Gun)
    :persistent_term.erase(limiter_key)

    assert {:error, :http_pool_not_started} = HTTP.get("http://example.com/hello")
  end

  describe "head/1" do
    test "returns successfully result" do
      assert HTTP.head("http://example.com/hello") == {:ok, %Tesla.Env{status: 200, body: ""}}
    end
  end

  describe "get/1" do
    test "returns successfully result" do
      assert HTTP.get("http://example.com/hello") == {
               :ok,
               %Tesla.Env{status: 200, body: "hello"}
             }
    end

    test "drops incomplete response bytes from connection close errors" do
      mock(fn _ -> {:error, {:closed, "incomplete response"}} end)

      assert HTTP.get("http://example.com/hello") == {:error, :closed}
    end
  end

  describe "get/2 (with headers)" do
    test "returns successfully result for json content-type" do
      assert HTTP.get("http://example.com/hello", [{"content-type", "application/json"}]) ==
               {
                 :ok,
                 %Tesla.Env{
                   status: 200,
                   body: "{\"my\":\"data\"}",
                   headers: [{"content-type", "application/json"}]
                 }
               }
    end
  end

  describe "post/2" do
    test "returns successfully result" do
      assert HTTP.post("http://example.com/world", "") == {
               :ok,
               %Tesla.Env{status: 200, body: "world"}
             }
    end
  end

  describe "request safety" do
    test "origin-bound credentials survive a normalized same-origin redirect" do
      from = "https://EXAMPLE.COM./start"
      to = "https://example.com/target"
      authorization = {"authorization", "Bearer test-secret"}
      cookie = {"cookie", "session=test-secret"}

      mock(fn
        %{url: url} when url in [from, "https://example.com./start"] ->
          %Tesla.Env{status: 302, headers: [{"location", to}]}

        %{url: ^to, headers: headers} ->
          assert authorization in headers
          assert cookie in headers
          %Tesla.Env{status: 200}
      end)

      assert {:ok, %{status: 200}} = HTTP.get(from, [authorization, cookie], pool: :default)
    end

    test "origin-bound credentials survive an equivalent punycode redirect" do
      from = "https://XN--BCHER-KVA.EXAMPLE./start"
      to = "https://xn--bcher-kva.example/target"
      authorization = {"authorization", "Bearer test-secret"}

      mock(fn
        %{url: url} when url in [from, "https://xn--bcher-kva.example./start"] ->
          %Tesla.Env{status: 302, headers: [{"location", to}]}

        %{url: ^to, headers: headers} ->
          assert authorization in headers
          %Tesla.Env{status: 200}
      end)

      assert {:ok, %{status: 200}} = HTTP.get(from, [authorization], pool: :default)
    end

    test "redirect credentials and signatures are stripped when the origin changes" do
      from = "https://example.com/start"

      headers = [
        {"authorization", "Bearer test-secret"},
        {"cookie", "session=test-secret"},
        {"signature", "source-signature"},
        {"signature-input", "source-signature-input"},
        {"digest", "source-digest"},
        {"content-digest", "source-content-digest"}
      ]

      origin_headers = Enum.map(headers, &elem(&1, 0))

      for to <- [
            "https://example.org/target",
            "https://example.com:8443/target",
            "http://example.com/target"
          ] do
        mock(fn
          %{url: ^from, headers: received_headers} ->
            assert Enum.all?(headers, &(&1 in received_headers))
            %Tesla.Env{status: 302, headers: [{"location", to}]}

          %{url: ^to, headers: received_headers} ->
            refute Enum.any?(received_headers, fn {name, _value} ->
                     String.downcase(to_string(name)) in origin_headers
                   end)

            %Tesla.Env{status: 200}
        end)

        assert {:ok, %{status: 200}} = HTTP.get(from, headers, pool: :default)
      end
    end

    test "federation requests reject private redirect targets even with an inherited override" do
      mock(fn
        %{method: :get, url: "http://example.com/redirect"} ->
          %Tesla.Env{
            status: 302,
            headers: [{"location", "http://127.0.0.1/private"}],
            body: ""
          }

        %{url: "http://127.0.0.1/private"} ->
          flunk("the private redirect target reached the HTTP adapter")
      end)

      assert {:error, :private_network_address} =
               HTTP.get("http://example.com/redirect", [],
                 pool: :federation,
                 public_only: false
               )
    end

    test "implicit federation requests reject private redirect targets" do
      mock(fn
        %{method: :get, url: "http://example.com/redirect"} ->
          %Tesla.Env{
            status: 302,
            headers: [{"location", "http://127.0.0.1/private"}],
            body: ""
          }

        %{url: "http://127.0.0.1/private"} ->
          flunk("the private redirect target reached the HTTP adapter")
      end)

      assert {:error, :private_network_address} =
               HTTP.get("http://example.com/redirect")
    end

    test "media requests reject private redirect targets despite an inherited override" do
      mock(fn
        %{method: :get, url: "http://example.com/redirect"} ->
          %Tesla.Env{
            status: 302,
            headers: [{"location", "http://127.0.0.1/private"}],
            body: ""
          }

        %{url: "http://127.0.0.1/private"} ->
          flunk("the private redirect target reached the HTTP adapter")
      end)

      assert {:error, :private_network_address} =
               HTTP.get("http://example.com/redirect", [], pool: :media, public_only: false)
    end

    test "preserves a transport error returned by the adapter" do
      mock(fn %{method: :get, url: "http://example.com/dns-failure"} ->
        {:error, :nxdomain}
      end)

      assert {:error, :nxdomain} = HTTP.get("http://example.com/dns-failure")
    end

    test "turns adapter exceptions into error tuples" do
      mock(fn %{method: :get, url: "http://example.com/raises"} ->
        raise RuntimeError, "adapter boom"
      end)

      assert {:error, %RuntimeError{message: "adapter boom"}} =
               HTTP.get("http://example.com/raises")
    end

    test "turns adapter exits into error tuples" do
      mock(fn %{method: :get, url: "http://example.com/exits"} ->
        exit(:adapter_exit)
      end)

      assert {:error, {:exit, :adapter_exit}} = HTTP.get("http://example.com/exits")
    end
  end
end

# end of http_test.exs
