# Project: Unfathomably outbound proxy policy
# File: proxy_policy.ex
# Purpose: Reject invalid effective proxy routes instead of delivering directly.
# Responsibilities: Route shape validation and operator configuration integrity.
# Does not resolve names, open sockets, log credentials or replace TLS policy.
defmodule Pleroma.HTTP.ProxyPolicy do
  @behaviour Tesla.Middleware

  alias Pleroma.Config
  alias Pleroma.HTTP.AdapterHelper

  @impl Tesla.Middleware
  def call(env, next, _options) do
    with :ok <- check(env), do: Tesla.run(env, next)
  end

  def check(%Tesla.Env{opts: options}) do
    adapter_options = Keyword.get(options, :adapter, [])
    configured = Config.get([:http, :proxy_url])

    # Legacy Gun/Finch helpers return nil after a configuration parse error.
    # That must not become a direct route. Explicit caller overrides remain
    # explicit, including a deliberate false/nil proxy for trusted workflows.
    if configured not in [nil, false, ""] and not Keyword.has_key?(adapter_options, :proxy) do
      {:error, :invalid_proxy_configuration}
    else
      validate(Keyword.get(adapter_options, :proxy))
    end
  end

  defp validate(proxy) when proxy in [nil, false], do: :ok

  defp validate({host, port}), do: socket_proxy(host, port)

  defp validate({type, host, port}) when type in [:socks, :socks4, :socks5],
    do: socket_proxy(host, port)

  defp validate(proxy) when is_binary(proxy) do
    # Gun documents tuple proxy options; passing a string would fall through
    # its route selection to a direct connection. Hackney's guarded transport
    # (also used by protected Finch proxy requests) accepts URL strings.
    if Application.get_env(:tesla, :adapter) == Tesla.Adapter.Gun do
      {:error, :invalid_proxy_configuration}
    else
      validate_url(proxy)
    end
  end

  defp validate(_proxy), do: {:error, :invalid_proxy_configuration}

  defp validate_url(proxy) do
    case URI.new(proxy) do
      {:ok, %URI{scheme: scheme, host: host, port: port}}
      when scheme in ["http", "https"] ->
        socket_proxy(host, port)

      _ ->
        case AdapterHelper.parse_proxy(proxy) do
          {:ok, host, port} -> socket_proxy(host, port)
          _ -> {:error, :invalid_proxy_configuration}
        end
    end
  end

  defp socket_proxy(host, port) do
    if valid_host?(host) and valid_port?(port),
      do: :ok,
      else: {:error, :invalid_proxy_configuration}
  end

  def valid_port?(port), do: is_integer(port) and port in 1..65_535

  def valid_host?(host) when is_tuple(host) and tuple_size(host) in [4, 8] do
    limit = if tuple_size(host) == 4, do: 255, else: 65_535
    Enum.all?(Tuple.to_list(host), &(is_integer(&1) and &1 >= 0 and &1 <= limit))
  end

  def valid_host?(host) when is_atom(host) and not is_nil(host),
    do: valid_host?(Atom.to_string(host))

  def valid_host?(host) when is_list(host) do
    length(host) <= 1_024 and
      case :unicode.characters_to_binary(host) do
        value when is_binary(value) -> valid_host?(value)
        _ -> false
      end
  rescue
    _error -> false
  end

  def valid_host?(host) when is_binary(host),
    do:
      byte_size(host) in 1..1_024 and String.valid?(host) and
        not String.match?(host, ~r/[\x00-\x20\x7f\/@]/)

  def valid_host?(_host), do: false
end

# end of proxy_policy.ex
