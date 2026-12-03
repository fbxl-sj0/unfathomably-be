# Project: Unfathomably forwarded client identity
# File: remote_ip.ex
# Purpose: Resolve client addresses only through explicitly trusted socket peers.
# Responsibilities: Header parsing, configured chain policy and resolution status.
# Does not authenticate accounts or grant trust to direct client headers.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.RemoteIp do
  @moduledoc """
  This is a shim to call [`RemoteIp`](https://hex.pm/packages/remote_ip) but with runtime configuration.
  """

  alias Pleroma.Config
  alias Pleroma.Helpers.InetHelper
  import Plug.Conn

  @behaviour Plug

  def init(_), do: nil

  def call(%{remote_ip: original_remote_ip} = conn, _) do
    if Config.get([__MODULE__, :enabled]) do
      opts = remote_ip_opts()

      if is_tuple(original_remote_ip) and proxy_ip?(original_remote_ip, opts[:trusted_proxies]) do
        forwarded_remote_ip = remote_ip(conn, opts)
        new_remote_ip = forwarded_remote_ip || original_remote_ip
        conn = %{conn | remote_ip: new_remote_ip}

        # A configured client may legitimately have the same address as the
        # socket peer. Resolution success is not the same as address mutation.
        assign(conn, :remote_ip_found, is_tuple(forwarded_remote_ip))
      else
        # A direct client cannot attest its own forwarded headers. Its socket
        # address is usable for rate limiting without a proxy-derived address.
        assign(conn, :remote_ip_found, true)
      end
    else
      conn
    end
  end

  defp remote_ip(conn, opts) do
    # Do not use RemoteIp.from/2 here. The upstream library always applies its
    # built-in reserved ranges, while Pleroma exposes :reserved as instance
    # configuration. We still reuse the library's header parsing.
    conn.req_headers
    |> RemoteIp.Headers.take(opts[:headers])
    |> RemoteIp.Headers.parse()
    |> Enum.reverse()
    |> Enum.find(&client?(&1, opts))
  end

  defp remote_ip_opts do
    trusted_proxies =
      [__MODULE__, :proxies]
      |> Config.get([])
      |> Enum.map(&InetHelper.parse_cidr/1)

    reserved =
      [__MODULE__, :reserved]
      |> Config.get([])
      |> Enum.map(&InetHelper.parse_cidr/1)

    clients =
      [__MODULE__, :clients]
      |> Config.get([])
      |> Enum.map(&InetHelper.parse_cidr/1)

    [
      headers: Config.get([__MODULE__, :headers], []),
      clients: clients,
      # Reserved hops are skipped while walking a proxy chain, but they do not
      # prove that the TCP peer was one of our own reverse proxies.
      proxies: trusted_proxies ++ reserved,
      trusted_proxies: trusted_proxies
    ]
  end

  defp client?(ip, opts) do
    client_ip?(ip, opts[:clients]) || not proxy_ip?(ip, opts[:proxies])
  end

  defp client_ip?(ip, clients) do
    Enum.any?(clients, &InetCidr.contains?(&1, ip))
  end

  defp proxy_ip?(ip, proxies) do
    Enum.any?(proxies, &InetCidr.contains?(&1, ip))
  end
end

# end of remote_ip.ex
