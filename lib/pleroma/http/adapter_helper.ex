# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: adapter_helper.ex
# Purpose: Build adapter options and parse configured proxy endpoints.
# Responsibilities: Normalize legacy routes and select the adapter helper.
# Does not open connections or decide whether a destination is trusted.

defmodule Pleroma.HTTP.AdapterHelper do
  @moduledoc """
  Configure Tesla.Client with default and customized adapter options.
  """
  # Receive deadlines belong to the selected adapter and pool. A shared value
  # here would override Gun's configured per-pool timeout for every request.
  @defaults [pool: :federation, connect_timeout: 5_000]

  @type proxy_type() :: :socks4 | :socks5
  @type host() :: charlist() | :inet.ip_address()

  alias Pleroma.HTTP.AdapterHelper
  require Logger

  @type proxy ::
          {Connection.host(), pos_integer()}
          | {Connection.proxy_type(), Connection.host(), pos_integer()}

  @callback options(keyword(), URI.t()) :: keyword()

  @spec format_proxy(String.t() | tuple() | nil) :: proxy() | nil
  def format_proxy(proxy) when proxy in [nil, false, ""], do: nil

  def format_proxy(proxy_url) do
    case parse_proxy(proxy_url) do
      {:ok, host, port} -> {host, port}
      {:ok, type, host, port} -> {type, host, port}
      _ -> nil
    end
  end

  @spec maybe_add_proxy(keyword(), proxy() | nil) :: keyword()
  # The administration UI can store a blank field when a proxy is cleared.
  def maybe_add_proxy(opts, proxy) when proxy in [nil, false, ""], do: opts
  def maybe_add_proxy(opts, proxy), do: Keyword.put_new(opts, :proxy, proxy)

  @doc """
  Merge default connection & adapter options with received ones.
  """

  @spec options(URI.t(), keyword()) :: keyword()
  def options(%URI{} = uri, opts \\ []) do
    @defaults
    |> Keyword.merge(opts)
    |> adapter_helper().options(uri)
  end

  defp adapter, do: Application.get_env(:tesla, :adapter)

  defp adapter_helper do
    case adapter() do
      Tesla.Adapter.Gun -> AdapterHelper.Gun
      Tesla.Adapter.Hackney -> AdapterHelper.Hackney
      {Tesla.Adapter.Finch, _} -> AdapterHelper.Finch
      _ -> AdapterHelper.Default
    end
  end

  @spec can_stream?() :: boolean()
  def can_stream? do
    case adapter() do
      Tesla.Adapter.Gun -> true
      {Tesla.Adapter.Finch, _} -> true
      _ -> false
    end
  end

  @spec parse_proxy(String.t() | tuple() | nil) ::
          {:ok, host(), pos_integer()}
          | {:ok, proxy_type(), host(), pos_integer()}
          | {:error, atom()}
          | nil

  def parse_proxy(nil), do: nil
  def parse_proxy(false), do: nil

  def parse_proxy(proxy) when is_binary(proxy) do
    with [host, port] <- String.split(proxy, ":"),
         {port, ""} when port in 1..65_535 <- Integer.parse(port),
         true <- Pleroma.HTTP.ProxyPolicy.valid_host?(host) do
      {:ok, parse_host(host), port}
    else
      {_, _} ->
        Logger.warning("Invalid outbound proxy port configuration")
        {:error, :invalid_proxy_port}

      :error ->
        Logger.warning("Invalid outbound proxy port configuration")
        {:error, :invalid_proxy_port}

      _ ->
        Logger.warning("Invalid outbound proxy configuration")
        {:error, :invalid_proxy}
    end
  end

  def parse_proxy(proxy) when is_tuple(proxy) do
    with {type, host, port} when type in [:socks, :socks4, :socks5] <- proxy,
         true <- Pleroma.HTTP.ProxyPolicy.valid_host?(host),
         true <- Pleroma.HTTP.ProxyPolicy.valid_port?(port) do
      {:ok, type, parse_host(host), port}
    else
      _ ->
        Logger.warning("Invalid outbound proxy configuration")
        {:error, :invalid_proxy}
    end
  end

  def parse_proxy(_proxy) do
    Logger.warning("Invalid outbound proxy configuration")
    {:error, :invalid_proxy}
  end

  @spec parse_host(String.t() | atom() | charlist() | :inet.ip_address()) ::
          charlist() | :inet.ip_address()
  def parse_host(host) when is_list(host), do: host
  def parse_host(host) when is_atom(host), do: to_charlist(host)
  def parse_host(host) when is_tuple(host), do: host

  def parse_host(host) when is_binary(host) do
    host = to_charlist(host)

    case :inet.parse_address(host) do
      {:error, :einval} -> host
      {:ok, ip} -> ip
    end
  end

  @spec format_host(String.t()) :: charlist()
  def format_host(host) do
    host_charlist = to_charlist(host)

    case :inet.parse_address(host_charlist) do
      {:error, :einval} ->
        :idna.encode(host_charlist)

      {:ok, _ip} ->
        host_charlist
    end
  end
end

# end of adapter_helper.ex
