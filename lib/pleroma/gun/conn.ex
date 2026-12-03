# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: conn.ex
# Purpose: Open verified direct and proxied outbound Gun connections.
# Responsibilities: Destination pinning, TLS policy and tunnel negotiation.
# This file does not own request bodies, connection pooling or redirect policy.

defmodule Pleroma.Gun.Conn do
  alias Pleroma.Gun
  alias Pleroma.HTTP.PublicAddress

  require Logger

  def open(%URI{} = uri, opts) do
    pool_opts = Pleroma.Config.get([:connections_pool], [])

    opts =
      opts
      |> Enum.into(%{})
      |> Map.put_new(:connect_timeout, pool_opts[:connect_timeout] || 5_000)
      # Gun.close/1 terminates supervisor-owned connections. Supervision also
      # keeps a failed DNS attempt from killing this worker before a retry.
      |> Map.put_new(:supervise, true)
      |> maybe_add_tls_opts(uri)

    with {:ok, opts} <- pin_public_destination(uri, opts) do
      do_open(uri, opts)
    end
  end

  defp maybe_add_tls_opts(opts, %URI{scheme: "http"}), do: opts

  defp maybe_add_tls_opts(opts, %URI{scheme: "https"} = uri) do
    configured_tls_opts = Map.get(opts, :tls_opts, [])

    unless Keyword.keyword?(configured_tls_opts) do
      raise ArgumentError, "Gun TLS options must be a keyword list"
    end

    tls_opts =
      configured_tls_opts
      |> Pleroma.HTTP.TLS.ssl_options()
      |> Keyword.put(:depth, 20)
      |> Keyword.put(:reuse_sessions, false)
      |> Keyword.put(:log_level, :warning)
      |> Keyword.put(
        :customize_hostname_check,
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      )
      |> Keyword.put(:server_name_indication, String.to_charlist(uri.host))

    Map.put(opts, :tls_opts, tls_opts)
  end

  # Absolute-form HTTP requests let a forward proxy resolve the hostname a
  # second time. Tunnel protected HTTP to the validated numeric destination,
  # as HTTPS already does, so rebinding cannot discard our address decision.
  # The request middleware keeps the original Host inside this TCP tunnel.
  defp do_open(%URI{scheme: "http"} = uri, %{public_only: true, proxy: {_, _}} = opts) do
    open_proxy_tunnel(uri, opts)
  end

  defp do_open(%URI{scheme: "http"} = uri, %{proxy: {proxy_host, proxy_port}} = opts) do
    with open_opts <- opts |> proxy_open_opts() |> Map.put(:protocols, [:http]),
         {:ok, conn} <- Gun.open(proxy_host, proxy_port, open_opts),
         {:ok, protocol} <- await_up(conn, opts[:connect_timeout]) do
      {:ok, conn, protocol, :forward_proxy}
    else
      error ->
        Logger.warning(
          "Opening forward proxy connection to #{compose_uri_log(uri)} failed with error #{inspect(error)}"
        )

        error
    end
  end

  defp do_open(uri, %{proxy: {_, _}} = opts) do
    open_proxy_tunnel(uri, opts)
  end

  defp do_open(_uri, %{proxy: {:socks4, _proxy_host, _proxy_port}}) do
    {:error, :socks4_unsupported}
  end

  defp do_open(uri, %{proxy: {proxy_type, proxy_host, proxy_port}} = opts)
       when proxy_type in [:socks, :socks5] do
    socks_opts =
      uri
      |> destination_opts(opts)
      |> add_http2_opts(uri.scheme, Map.get(opts, :tls_opts, []))
      |> Map.put(:version, 5)
      |> add_socks_proxy_auth(opts)

    open_opts =
      opts
      |> proxy_open_opts()
      |> Map.put(:protocols, [:socks])
      |> Map.put(:socks_opts, socks_opts)

    with {:ok, conn} <- Gun.open(proxy_host, proxy_port, open_opts),
         {:ok, :socks} <- await_up(conn, opts[:connect_timeout]),
         {:ok, protocol} <- await_tunnel_up(conn, :undefined, opts[:connect_timeout]) do
      {:ok, conn, protocol, nil}
    else
      error ->
        Logger.warning(
          "Opening socks proxied connection to #{compose_uri_log(uri)} failed with error #{inspect(error)}"
        )

        error
    end
  end

  defp do_open(%URI{host: host, port: port} = uri, opts) do
    host = Map.get(opts, :resolved_address, Pleroma.HTTP.AdapterHelper.parse_host(host))

    opts =
      opts
      |> Map.drop([:public_only, :resolved_address])
      |> Map.put(:transport, transport(uri.scheme))

    with {:ok, conn, protocol} <- open_direct(host, port, opts) do
      {:ok, conn, protocol, nil}
    else
      error ->
        Logger.warning(
          "Opening connection to #{compose_uri_log(uri)} failed with error #{inspect(error)}"
        )

        error
    end
  end

  defp open_direct(host, port, opts) do
    result =
      with {:ok, conn} <- Gun.open(host, port, opts),
           {:ok, protocol} <- await_up(conn, opts[:connect_timeout]) do
        {:ok, conn, protocol}
      end

    case ipv6_fallback(result, host, opts) do
      {:ok, fallback_opts} -> open_direct(host, port, fallback_opts)
      :error -> result
    end
  end

  # Gun's default TCP options, copied here so a family retry preserves them.
  @default_tcp_opts [send_timeout: 15_000, send_timeout_close: true]

  defp ipv6_fallback({:error, {:down, {:shutdown, :nxdomain}}}, host, %{supervise: true} = opts)
       when is_list(host) do
    tcp_opts = Map.get(opts, :tcp_opts, @default_tcp_opts)

    if is_list(tcp_opts) and not Enum.any?(tcp_opts, &(&1 in [:inet, :inet6])) do
      {:ok, Map.put(opts, :tcp_opts, [:inet6 | tcp_opts])}
    else
      :error
    end
  end

  defp ipv6_fallback(_result, _host, _opts), do: :error

  defp open_proxy_tunnel(uri, %{proxy: {proxy_host, proxy_port}} = opts) do
    connect_opts =
      uri
      |> destination_opts(opts)
      |> Map.update!(:host, &connect_host/1)
      |> Map.put(:transport, transport(uri.scheme))
      |> add_http2_opts(uri.scheme, Map.get(opts, :tls_opts, []))
      |> add_proxy_auth(opts)

    # Gun's CONNECT hop uses HTTP/1.1 independently of the origin protocol.
    # A proxy that refuses this destination must fail closed: falling back to
    # an absolute-form hostname request would restore the rebinding window.
    with open_opts <- opts |> proxy_open_opts() |> Map.put(:protocols, [:http]),
         {:ok, conn} <- Gun.open(proxy_host, proxy_port, open_opts),
         {:ok, _proxy_protocol} <- await_up(conn, opts[:connect_timeout]) do
      conn
      |> Gun.connect(connect_opts)
      |> await_proxy_connect(conn, opts[:connect_timeout])
    else
      error ->
        Logger.warning(
          "Opening proxied connection to #{compose_uri_log(uri)} failed with error #{inspect(error)}"
        )

        error
    end
  end

  # Gun serializes tuple destinations without IPv6 authority brackets. Format
  # only the CONNECT host here; direct and SOCKS destinations must remain IP
  # tuples so neither route starts another DNS lookup. TLS still uses the
  # original URI hostname through the verified SNI options above.
  defp connect_host(address) when is_tuple(address) and tuple_size(address) == 8 do
    ~c"[" ++ :inet.ntoa(address) ++ ~c"]"
  end

  defp connect_host(host), do: host

  defp destination_opts(%URI{host: host, port: port}, opts) do
    host = Map.get(opts, :resolved_address, Pleroma.HTTP.AdapterHelper.parse_host(host))

    # Gun accepts protocol tuples containing per-protocol settings. Keep them
    # intact rather than silently reverting a tunnel to its HTTP/2 defaults.
    opts
    |> Map.take([:protocols])
    |> Map.merge(%{host: host, port: port})
  end

  defp pin_public_destination(%URI{host: host}, %{public_only: true} = opts) do
    if PublicAddress.onion_host?(host) and onion_proxy?(opts) do
      {:ok, opts}
    else
      with {:ok, address} <-
             PublicAddress.resolve_public_address(host, destination_address_family(opts)) do
        {:ok, Map.put(opts, :resolved_address, address)}
      end
    end
  end

  defp pin_public_destination(_uri, opts), do: {:ok, opts}

  # TCP options select the immediate socket's family. A proxy's socket family
  # must not constrain the independently resolved destination of its tunnel.
  defp destination_address_family(%{proxy: proxy}) when not is_nil(proxy), do: :any

  defp destination_address_family(opts) do
    families =
      opts
      |> Map.get(:tcp_opts, [])
      |> List.wrap()
      |> Enum.filter(&(&1 in [:inet, :inet6]))
      |> Enum.uniq()

    case families do
      [] -> :any
      [family] -> family
      _ -> :invalid
    end
  end

  defp onion_proxy?(%{proxy: {proxy_type, proxy_host, _port}})
       when proxy_type in [:socks, :socks5] and proxy_host in [{127, 0, 0, 1}, "127.0.0.1"],
       do: true

  defp onion_proxy?(_opts), do: false

  defp add_http2_opts(opts, "https", tls_opts) do
    opts
    |> Map.put_new(:protocols, [:http2, :http])
    |> Map.put(:transport, :tls)
    |> Map.put(:tls_opts, tls_opts)
  end

  defp add_http2_opts(opts, _, _), do: opts

  defp add_proxy_auth(connect_opts, %{proxy_auth: {username, password}})
       when is_binary(username) and is_binary(password) do
    Map.merge(connect_opts, %{username: username, password: password})
  end

  defp add_proxy_auth(connect_opts, _), do: connect_opts

  defp add_socks_proxy_auth(socks_opts, %{proxy_auth: {username, password}})
       when is_binary(username) and is_binary(password) do
    Map.put(socks_opts, :auth, [{:username_password, username, password}])
  end

  defp add_socks_proxy_auth(socks_opts, _), do: socks_opts

  defp proxy_open_opts(opts) do
    proxy_tls_opts = Map.get(opts, :proxy_tls_opts, [])

    opts =
      opts
      |> Map.drop([
        :proxy,
        :proxy_auth,
        :proxy_tls_opts,
        :tls_opts,
        :public_only,
        :resolved_address
      ])
      |> Map.put_new(:transport, :tcp)

    if opts.transport == :tls do
      Map.put(opts, :tls_opts, proxy_tls_opts)
    else
      opts
    end
  end

  defp await_up(conn, timeout) do
    case Gun.await_up(conn, timeout) do
      {:ok, protocol} ->
        {:ok, protocol}

      error ->
        Gun.close(conn)
        error
    end
  end

  defp await_proxy_connect(stream, conn, timeout) do
    case Gun.await(conn, stream) do
      {:response, :fin, 200, _headers} ->
        case await_tunnel_up(conn, stream, timeout) do
          {:ok, protocol} -> {:ok, conn, protocol, stream}
          error -> error
        end

      {:response, _fin, 407, _headers} ->
        close_with_error(conn, :proxy_auth_failed)

      {:response, _fin, status, _headers} when is_integer(status) ->
        close_with_error(conn, {:proxy_connect_failed, status})

      error ->
        Gun.close(conn)
        error
    end
  end

  defp close_with_error(conn, reason) do
    Gun.close(conn)
    {:error, reason}
  end

  defp transport("https"), do: :tls
  defp transport(_), do: :tcp

  defp await_tunnel_up(conn, stream_ref, timeout) do
    case Gun.await_tunnel_up(conn, stream_ref, timeout) do
      {:ok, protocol} ->
        {:ok, protocol}

      error ->
        Gun.close(conn)
        error
    end
  end

  def compose_uri_log(%URI{scheme: scheme, host: host, path: path}) do
    "#{scheme}://#{host}#{path}"
  end
end

# end of conn.ex
