# Project: Unfathomably outbound HTTP
# File: adapter/hackney.ex
# Purpose: Keep protected Hackney requests pinned through their final dispatch.
# Responsibilities: Address validation, origin identity and explicit proxy policy.
# Does not parse ActivityPub, implement HTTP bodies or replace Hackney pooling.

defmodule Pleroma.HTTP.Adapter.Hackney do
  @behaviour Tesla.Adapter

  alias Pleroma.HTTP.Onion
  alias Pleroma.HTTP.PublicAddress

  require Record

  # Use the dependency's declared record layout rather than tuple offsets.
  # Only host changes: netloc, path and query retain the original identity.
  Record.defrecordp(
    :wire_url,
    :hackney_url,
    Record.extract(:hackney_url, from_lib: "hackney/include/hackney_lib.hrl")
  )

  @impl Tesla.Adapter
  def call(env, options) do
    options = env |> Tesla.Adapter.opts(options) |> Keyword.put(:public_only, true)

    with {:ok, protected} <- protect_options(options) do
      env = %{env | opts: Keyword.put(env.opts, :adapter, protected)}
      Tesla.Adapter.Hackney.call(env, [])
    end
  end

  @doc false
  def protect_options(options) do
    if options[:public_only] == true do
      middlewares =
        Keyword.get(options, :middleware, Application.get_env(:hackney, :middleware, []))

      if Code.ensure_loaded?(:hackney_middleware) and is_list(middlewares) do
        guard = &__MODULE__.guard/2

        protected =
          options
          |> Keyword.put(:middleware, Enum.reject(middlewares, &(&1 == guard)) ++ [guard])
          |> Keyword.put(:follow_redirect, false)
          |> Keyword.put(:force_redirect, false)

        {:ok, protected}
      else
        {:error, :unsupported_hackney_middleware}
      end
    else
      {:ok, options}
    end
  end

  @doc false
  def guard(%{url: parsed, options: options, headers: headers} = request, next) do
    host = parsed |> wire_url(:host) |> to_string()
    scheme = wire_url(parsed, :scheme)
    port = wire_url(parsed, :port)

    with true <- scheme in [:http, :https] and is_integer(port) and port in 1..65_535,
         true <- wire_url(parsed, :user) in [nil, "", ~c""],
         true <- wire_url(parsed, :password) in [nil, "", ~c""],
         uri = %URI{scheme: Atom.to_string(scheme), host: host, port: port},
         {:ok, options} <- Onion.route(uri, options),
         {:ok, options, mode} <- proxy_options(options, uri),
         {:ok, address} <- destination(host, options),
         {:ok, options} <- tls_options(options, :ssl_options, host, scheme) do
      pinned = format_destination(address, mode)

      options =
        options
        |> Keyword.put(:insecure, false)
        |> Keyword.put(:follow_redirect, false)
        |> Keyword.put(:force_redirect, false)
        |> Keyword.put(:pool, protected_pool(options[:pool]))

      # Hackney's proxy selection must use the original hostname, not the
      # numeric address. The selected route is frozen above before pinning.
      # Proxy credentials remain CONNECT/SOCKS options, never origin headers.
      headers =
        headers
        |> Enum.reject(fn {name, _} ->
          String.downcase(to_string(name)) in ["host", "proxy-authorization"]
        end)
        |> List.insert_at(0, {"host", authority(uri)})

      next.(%{
        request
        | url: wire_url(parsed, host: String.to_charlist(pinned)),
          options: options,
          headers: headers
      })
    else
      false -> {:error, :invalid_address}
      {:error, _} = error -> error
    end
  end

  defp destination(host, options) do
    if PublicAddress.onion_host?(host) do
      case options[:proxy] do
        {:socks5, ~c"127.0.0.1", _port} -> {:ok, host}
        _ -> {:error, :invalid_onion_proxy}
      end
    else
      PublicAddress.resolve_public_address(host)
    end
  end

  defp format_destination(address, mode) when is_tuple(address) do
    host = address |> :inet.ntoa() |> to_string()
    if mode == :connect and tuple_size(address) == 8, do: "[#{host}]", else: host
  end

  defp format_destination(host, _mode), do: host

  # Distinct pool names prevent protected requests borrowing a socket opened
  # without this guard. Hackney 4.8.5 additionally keys TLS pools by effective
  # trust and SNI, so origins sharing an IP do not share another origin's TLS.
  defp protected_pool(false), do: false
  defp protected_pool(nil), do: {__MODULE__, :default}
  defp protected_pool({__MODULE__, _} = pool), do: pool
  defp protected_pool(pool), do: {__MODULE__, pool}

  defp tls_options(options, _key, _host, scheme) when scheme in [:http, :socks5],
    do: {:ok, options}

  defp tls_options(options, key, host, :https) do
    configured = Keyword.get(options, key, [])

    if Keyword.keyword?(configured) do
      sni =
        case :inet.parse_address(String.to_charlist(host)) do
          {:ok, _address} -> :disable
          _ -> String.to_charlist(host)
        end

      hostname_verify_fun =
        host
        |> String.to_charlist()
        |> :hackney_ssl.check_hostname_opts()
        |> Keyword.fetch!(:verify_fun)
        |> Pleroma.HTTP.TLSKeyBlocklist.wrap_verify_fun()

      tls =
        configured
        |> Pleroma.HTTP.TLS.ssl_options()
        |> Keyword.drop([:check_hostname, :customize_hostname_check])
        |> Keyword.put(:insecure, false)
        |> Keyword.put(:verify_fun, hostname_verify_fun)
        |> Keyword.put(:server_name_indication, sni)

      {:ok, Keyword.put(options, key, tls)}
    else
      {:error, :invalid_tls_options}
    end
  end

  defp proxy_options(options, uri) do
    configured = Keyword.get(options, :proxy)
    proxy = if is_nil(configured), do: environment_proxy(uri), else: configured
    normalize_proxy(proxy, options)
  end

  defp normalize_proxy(proxy, options) when proxy in [nil, false] do
    {:ok, Keyword.put(options, :proxy, false), :direct}
  end

  defp normalize_proxy({host, port}, options), do: proxy_tuple(:connect, host, port, options)

  defp normalize_proxy({kind, host, port}, options) when kind in [:connect, :socks, :socks5] do
    kind = if kind == :socks, do: :socks5, else: kind
    proxy_tuple(kind, host, port, options)
  end

  defp normalize_proxy(proxy, options) when is_binary(proxy) or is_list(proxy) do
    case :hackney.parse_proxy_url(proxy) do
      {:ok, %{scheme: scheme, host: host, port: port} = parsed}
      when scheme in [:http, :https, :socks5] ->
        kind = if scheme == :socks5, do: :socks5, else: :connect

        options =
          Keyword.put(options, :proxy_transport, if(scheme == :https, do: :ssl, else: :tcp))

        options =
          if parsed.user do
            Keyword.put(options, :proxy_auth, {parsed.user, parsed.password || ""})
          else
            options
          end

        with {:ok, options} <- tls_options(options, :proxy_ssl_options, to_string(host), scheme) do
          proxy_tuple(kind, host, port, options)
        end

      _ ->
        {:error, :invalid_proxy}
    end
  end

  defp normalize_proxy(_proxy, _options), do: {:error, :invalid_proxy}

  defp proxy_tuple(kind, host, port, options) when is_integer(port) and port in 1..65_535 do
    host = if is_tuple(host), do: host |> :inet.ntoa() |> to_string(), else: to_string(host)

    if host != "" and not String.contains?(host, ["\r", "\n", <<0>>]) do
      options = Keyword.put(options, :proxy, {kind, String.to_charlist(host), port})

      options =
        case {kind, options[:proxy_auth]} do
          {:socks5, {username, password}} ->
            options |> Keyword.put(:socks5_user, username) |> Keyword.put(:socks5_pass, password)

          _ ->
            options
        end

      if options[:proxy_transport] == :ssl do
        with {:ok, options} <- tls_options(options, :proxy_ssl_options, host, :https) do
          {:ok, options, kind}
        end
      else
        {:ok, options, kind}
      end
    else
      {:error, :invalid_proxy}
    end
  end

  defp proxy_tuple(_kind, _host, _port, _options), do: {:error, :invalid_proxy}

  defp environment_proxy(uri) do
    variables =
      if uri.scheme == "https",
        do: ["https_proxy", "HTTPS_PROXY", "all_proxy", "ALL_PROXY"],
        else: ["http_proxy", "HTTP_PROXY", "all_proxy", "ALL_PROXY"]

    exclusions = first_environment(["no_proxy", "NO_PROXY"]) || ""
    host = String.downcase(uri.host)

    bypass =
      exclusions
      |> String.split(",", trim: true)
      |> Enum.any?(fn entry ->
        entry = entry |> String.trim() |> String.downcase() |> String.trim_leading(".")
        entry == "*" or (entry != "" and (host == entry or String.ends_with?(host, "." <> entry)))
      end)

    if bypass, do: false, else: first_environment(variables)
  end

  defp first_environment(variables) do
    Enum.find_value(variables, fn variable ->
      case System.get_env(variable) do
        value when is_binary(value) ->
          case String.trim(value) do
            "" -> nil
            value -> value
          end

        _ ->
          nil
      end
    end)
  end

  defp authority(%URI{scheme: scheme, host: host, port: port}) do
    host = if String.contains?(host, ":"), do: "[#{host}]", else: host
    if port == URI.default_port(scheme), do: host, else: "#{host}:#{port}"
  end
end

# end of adapter/hackney.ex
