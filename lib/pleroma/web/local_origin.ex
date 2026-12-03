# Unfathomably: local web-origin identity
#
# File: local_origin.ex
#
# Purpose:
#   Normalize every configured origin that identifies this installation and
#   prevent remote-discovery code from recursively probing those origins.
#
# Responsibilities:
#   - compare HTTP origins by normalized scheme, hostname, and effective port
#   - include the endpoint, WebFinger domain, and fetch-actor origin
#   - recognize WebFinger authorities without weakening URL-origin matching
#   - delegate remote-address safety to the central outbound HTTP policy
#
# This file intentionally does not perform HTTP requests or decide whether a
# remote response is trustworthy.

defmodule Pleroma.Web.LocalOrigin do
  alias Pleroma.Config
  alias Pleroma.HTTP.PublicAddress
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.WebFinger

  @type origin :: {String.t(), String.t(), pos_integer()}

  @spec local_url?(term()) :: boolean()
  def local_url?(url), do: local_url?(url, configured_origins())

  @doc false
  @spec local_url?(term(), [String.t()]) :: boolean()
  def local_url?(url, origins) when is_binary(url) and is_list(origins) do
    with {:ok, candidate} <- normalize_url_origin(url) do
      Enum.any?(origins, &(normalize_configured_origin(&1) == {:ok, candidate}))
    else
      _ -> false
    end
  end

  def local_url?(_url, _origins), do: false

  @spec local_webfinger_host?(term()) :: boolean()
  def local_webfinger_host?(host), do: local_webfinger_host?(host, configured_origins())

  @doc false
  @spec local_webfinger_host?(term(), [String.t()]) :: boolean()
  def local_webfinger_host?(host, origins) when is_binary(host) and is_list(origins) do
    # This argument is an authority, not an arbitrary URL. A local hostname
    # hidden inside a path/query-bearing value must not suppress discovery.
    case URI.new("https://" <> host) do
      {:ok,
       %URI{
         scheme: "https",
         host: parsed_host,
         port: port,
         userinfo: nil,
         path: nil,
         query: nil,
         fragment: nil
       } = uri}
      when is_binary(parsed_host) and parsed_host != "" and is_integer(port) and
             port in 1..65_535 ->
        candidate = {"https", normalize_host(parsed_host), effective_port(uri)}
        Enum.any?(origins, &(normalize_configured_origin(&1) == {:ok, candidate}))

      _ ->
        false
    end
  rescue
    _ -> false
  end

  def local_webfinger_host?(_host, _origins), do: false

  @spec public_remote_host?(term()) :: boolean()
  def public_remote_host?(host) when is_binary(host) do
    PublicAddress.federation_host_allowed?(host)
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  def public_remote_host?(_host), do: false

  @spec configured_origins() :: [String.t()]
  def configured_origins do
    endpoint_url = Endpoint.url()

    [
      endpoint_url,
      webfinger_origin(WebFinger.domain(), endpoint_url),
      Config.get([:activitypub, :fetch_actor_origin])
    ]
    |> Enum.filter(&(is_binary(&1) and &1 != ""))
    |> Enum.uniq()
  end

  defp webfinger_origin(domain, endpoint_url) when is_binary(domain) and domain != "" do
    endpoint = URI.parse(endpoint_url)

    case URI.parse("//" <> domain) do
      %URI{host: host} = authority when is_binary(host) ->
        %URI{
          scheme: endpoint.scheme || "https",
          host: host,
          port: authority.port || endpoint.port
        }
        |> URI.to_string()

      _ ->
        nil
    end
  rescue
    _ -> nil
  end

  defp webfinger_origin(_domain, _endpoint_url), do: nil

  defp normalize_configured_origin(origin) when is_binary(origin),
    do: normalize_url_origin(origin)

  defp normalize_configured_origin(_origin), do: :error

  defp normalize_url_origin(value) do
    case URI.parse(String.trim(value)) do
      %URI{scheme: scheme, host: host, userinfo: nil} = uri
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, {scheme, normalize_host(host), effective_port(uri)}}

      _ ->
        :error
    end
  rescue
    _ -> :error
  end

  defp normalize_host(host) do
    host
    |> String.trim_trailing(".")
    |> String.downcase()
  end

  defp effective_port(%URI{port: port}) when is_integer(port), do: port
  defp effective_port(%URI{scheme: "https"}), do: 443
  defp effective_port(%URI{scheme: "http"}), do: 80
end

# end of local_origin.ex
