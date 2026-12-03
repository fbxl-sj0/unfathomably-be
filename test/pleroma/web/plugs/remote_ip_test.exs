# Project: Unfathomably forwarded client identity tests
# File: remote_ip_test.exs
# Purpose: Prove trusted-chain resolution without accepting forged direct headers.
# Responsibilities: Reserved hops, explicit clients and resolution-status regressions.
# Does not exercise live proxy configuration or alter production client policy.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.RemoteIpTest do
  use ExUnit.Case

  import Plug.Conn
  import Plug.Test

  alias Pleroma.Web.Plugs.RemoteIp

  import Pleroma.Tests.Helpers, only: [clear_config: 2]

  setup do:
          clear_config(RemoteIp,
            enabled: true,
            headers: ["x-forwarded-for"],
            clients: [],
            proxies: ["127.0.0.1/32"],
            reserved: [
              "127.0.0.0/8",
              "::1/128",
              "fc00::/7",
              "10.0.0.0/8",
              "172.16.0.0/12",
              "192.168.0.0/16"
            ]
          )

  test "disabled" do
    remote_ip_config = [enabled: false]

    clear_config(RemoteIp, remote_ip_config)

    %{remote_ip: remote_ip} = conn(:get, "/")

    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "1.1.1.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == remote_ip
  end

  test "enabled" do
    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "1.1.1.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {1, 1, 1, 1}
  end

  test "custom headers" do
    remote_ip_config = [
      enabled: true,
      headers: ["cf-connecting-ip"],
      clients: [],
      proxies: ["127.0.0.1/32"]
    ]

    clear_config(RemoteIp, remote_ip_config)

    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "1.1.1.1")
      |> RemoteIp.call(nil)

    refute conn.remote_ip == {1, 1, 1, 1}

    conn =
      :get
      |> conn("/")
      |> put_req_header("cf-connecting-ip", "1.1.1.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {1, 1, 1, 1}
  end

  test "custom proxies" do
    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "173.245.48.1, 1.1.1.1, 173.245.48.2")
      |> RemoteIp.call(nil)

    refute conn.remote_ip == {1, 1, 1, 1}

    clear_config([RemoteIp, :proxies], ["173.245.48.0/20"])

    conn =
      :get
      |> conn("/")
      |> Map.put(:remote_ip, {173, 245, 48, 2})
      |> put_req_header("x-forwarded-for", "173.245.48.1, 1.1.1.1, 173.245.48.2")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {1, 1, 1, 1}
  end

  test "proxies set without CIDR format" do
    clear_config([RemoteIp, :proxies], ["173.245.48.1"])

    conn =
      :get
      |> conn("/")
      |> Map.put(:remote_ip, {173, 245, 48, 1})
      |> put_req_header("x-forwarded-for", "173.245.48.1, 1.1.1.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {1, 1, 1, 1}
  end

  test "proxies set `nonsensical` CIDR" do
    clear_config([RemoteIp, :reserved], ["127.0.0.0/8"])
    clear_config([RemoteIp, :proxies], ["10.0.0.3/24"])

    conn =
      :get
      |> conn("/")
      |> Map.put(:remote_ip, {10, 0, 0, 3})
      |> put_req_header("x-forwarded-for", "1.1.1.1, 10.0.0.3")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {1, 1, 1, 1}
  end

  test "a direct LAN client cannot forge a forwarded address" do
    conn =
      :get
      |> conn("/")
      |> Map.put(:remote_ip, {192, 168, 250, 158})
      |> put_req_header("x-forwarded-for", "1.1.1.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {192, 168, 250, 158}
    assert conn.assigns.remote_ip_found
  end

  test "reserved ranges do not implicitly trust the socket peer" do
    clear_config([RemoteIp, :proxies], [])

    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "1.1.1.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {127, 0, 0, 1}
  end

  test "a trusted proxy chain skips reserved internal hops" do
    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "1.1.1.1, 192.168.250.58, 192.168.250.57")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {1, 1, 1, 1}
  end

  test "a configured same-address client is resolved without address mutation" do
    clear_config([RemoteIp, :clients], ["127.0.0.1/32"])

    conn =
      :get
      |> conn("/")
      |> put_req_header("x-forwarded-for", "127.0.0.1")
      |> RemoteIp.call(nil)

    assert conn.remote_ip == {127, 0, 0, 1}
    assert conn.assigns.remote_ip_found
  end

  test "trusted peers with missing or invalid forwarded headers remain unresolved" do
    for headers <- [[], [{"x-forwarded-for", "not-an-address"}]] do
      result = %{conn(:get, "/") | req_headers: headers} |> RemoteIp.call(nil)
      assert result.remote_ip == {127, 0, 0, 1}
      refute result.assigns.remote_ip_found
    end
  end

  test "explicit LAN clients exclude trusted HA proxy hops" do
    clear_config([RemoteIp, :proxies], ["192.168.250.57/32", "192.168.250.58/32"])
    clear_config([RemoteIp, :clients], ["192.168.250.0/27"])

    result =
      :get
      |> conn("/")
      |> Map.put(:remote_ip, {192, 168, 250, 57})
      |> put_req_header("x-forwarded-for", "192.168.250.6, 192.168.250.58")
      |> RemoteIp.call(nil)

    assert result.remote_ip == {192, 168, 250, 6}
    assert result.assigns.remote_ip_found
  end

  test "explicit clients still cannot attest their own forwarded headers" do
    clear_config([RemoteIp, :proxies], ["192.168.250.57/32"])
    clear_config([RemoteIp, :clients], ["192.168.250.0/27"])

    result =
      :get
      |> conn("/")
      |> Map.put(:remote_ip, {192, 168, 250, 6})
      |> put_req_header("x-forwarded-for", "1.1.1.1")
      |> RemoteIp.call(nil)

    assert result.remote_ip == {192, 168, 250, 6}
    assert result.assigns.remote_ip_found
  end
end

# end of remote_ip_test.exs
