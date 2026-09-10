# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTPTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers
  import Tesla.Mock
  alias Pleroma.HTTP

  setup do
    mock(fn
      %{
        method: :get,
        url: "http://example.com/hello",
        headers: [{"content-type", "application/json"}]
      } ->
        json(%{"my" => "data"})

      %{method: :head, url: "http://example.com/hello"} ->
        %Tesla.Env{status: 200, body: ""}

      %{method: :get, url: "http://example.com/hello"} ->
        %Tesla.Env{status: 200, body: "hello"}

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
