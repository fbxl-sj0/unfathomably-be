# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MediaProxy do
  alias Pleroma.Config
  alias Pleroma.Helpers.UriHelper
  alias Pleroma.HTTP.PublicAddress
  alias Pleroma.Upload
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.MediaProxy.Invalidation

  @base64_opts [padding: false]
  @cache_table :banned_urls_cache
  @max_nested_proxy_url_bytes 4_096
  @nested_image_proxy_paths ["/api/v3/image_proxy"]

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)

  def cache_table, do: @cache_table

  @spec in_banned_urls(String.t()) :: boolean()
  def in_banned_urls(url), do: elem(@cachex.exists?(@cache_table, url(url)), 1)

  def remove_from_banned_urls(urls) when is_list(urls) do
    @cachex.execute!(@cache_table, fn cache ->
      Enum.each(Invalidation.prepare_urls(urls), &@cachex.del(cache, &1))
    end)
  end

  def remove_from_banned_urls(url) when is_binary(url) do
    @cachex.del(@cache_table, url(url))
  end

  def put_in_banned_urls(urls) when is_list(urls) do
    @cachex.execute!(@cache_table, fn cache ->
      Enum.each(Invalidation.prepare_urls(urls), &@cachex.put(cache, &1, true))
    end)
  end

  def put_in_banned_urls(url) when is_binary(url) do
    @cachex.put(@cache_table, url(url), true)
  end

  def url(url) when is_nil(url) or url == "", do: nil
  def url("/" <> _ = url), do: url

  def url(url) do
    url = unwrap_remote_image_proxy_url(url)

    if enabled?() and url_proxiable?(url) do
      encode_url(url)
    else
      url
    end
  end

  @doc """
  Returns a signed media-proxy URL suitable for requests made by this server.

  Browser URLs use the public endpoint. Preview generation instead talks to
  the configured Cowboy listener directly so installations without public-IP
  hairpin routing do not time out while fetching their own proxy route.
  """
  @spec internal_url(String.t() | nil) :: String.t() | nil
  def internal_url(url) when is_nil(url) or url == "", do: nil
  def internal_url("/" <> _ = url), do: url

  def internal_url(url) do
    url = unwrap_remote_image_proxy_url(url)

    if enabled?() and url_proxiable?(url) do
      encode_url(url, internal_base_url())
    else
      url
    end
  end

  @doc """
  Returns a same-origin URL for browser-rendered remote media when the proxy is enabled.

  Normal media-proxy URLs honor the operator whitelist. Discovery responses use this
  stricter helper because a whitelisted remote host can still be excluded by the
  frontend Content-Security-Policy. Local URLs remain untouched.
  """
  @spec browser_url(String.t() | nil) :: String.t() | nil
  def browser_url(url) when is_nil(url) or url == "", do: nil
  def browser_url("/" <> _ = url), do: url

  def browser_url(url) do
    url = unwrap_remote_image_proxy_url(url)

    if enabled?() and remote_http_url?(url) and not local?(url) do
      encode_url(url)
    else
      url
    end
  end

  @spec url_proxiable?(String.t()) :: boolean()
  def url_proxiable?(url) do
    remote_http_url?(url) and not local?(url) and not whitelisted?(url)
  end

  @spec remote_http_url?(term()) :: boolean()
  def remote_http_url?(url) when is_binary(url) do
    uri = URI.parse(url)

    uri.scheme in ["http", "https"] and is_binary(uri.host) and valid_remote_host?(uri.host)
  rescue
    URI.Error -> false
  end

  def remote_http_url?(_), do: false

  defp valid_remote_host?(host) when is_binary(host) do
    host = String.trim(host)

    host != "" and not String.contains?(host, ["%", "/", "\\", " "]) and
      idna_host?(host)
  end

  defp idna_host?(host) do
    host
    |> :idna.encode()
    |> to_string()
    |> Kernel.!=("")
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  def verify_remote_http_url(url) do
    if remote_http_url?(url) and PublicAddress.public_url?(url) do
      :ok
    else
      {:error, :unsupported_remote_url}
    end
  end

  def preview_url(url, preview_params \\ []) do
    url = unwrap_remote_image_proxy_url(url)

    if preview_enabled?() and url_proxiable?(url) do
      encode_preview_url(url, preview_params)
    else
      url(url)
    end
  end

  def enabled?, do: Config.get([:media_proxy, :enabled], false)

  # Note: media proxy must be enabled for media preview proxy in order to load all
  #   non-local non-whitelisted URLs through it and be sure that body size constraint is preserved.
  def preview_enabled?, do: enabled?() and !!Config.get([:media_preview_proxy, :enabled])

  def local?(url), do: String.starts_with?(url, Endpoint.url())

  def whitelisted?(url) do
    domain = Pleroma.Instances.host(url)

    mediaproxy_whitelist_domains =
      [:media_proxy, :whitelist]
      |> Config.get([])
      |> Kernel.++(["#{Upload.base_url()}"])
      |> Enum.map(&maybe_get_domain_from_url/1)

    is_binary(domain) and domain in mediaproxy_whitelist_domains
  end

  defp maybe_get_domain_from_url(domain) when is_binary(domain),
    do: Pleroma.Instances.host(domain)

  defp maybe_get_domain_from_url(_), do: nil

  defp base64_sig64(url) do
    base64 = Base.url_encode64(url, @base64_opts)

    sig64 =
      base64
      |> signed_url()
      |> Base.url_encode64(@base64_opts)

    {base64, sig64}
  end

  def encode_url(url), do: encode_url(url, base_url())

  defp encode_url(url, proxy_base_url) do
    {base64, sig64} = base64_sig64(url)

    proxy_url(proxy_base_url, "proxy", sig64, base64, filename(url))
  end

  def encode_preview_url(url, preview_params \\ []) do
    {base64, sig64} = base64_sig64(url)

    build_preview_url(sig64, base64, filename(url), preview_params)
  end

  def decode_url(sig, url) do
    with {:ok, sig} <- Base.url_decode64(sig, @base64_opts),
         signature when signature == sig <- signed_url(url) do
      {:ok, Base.url_decode64!(url, @base64_opts)}
    else
      _ -> {:error, :invalid_signature}
    end
  end

  def decode_url(encoded) do
    [_, "proxy", sig, base64 | _] = URI.parse(encoded).path |> String.split("/")
    decode_url(sig, base64)
  end

  defp signed_url(url) do
    :crypto.mac(:hmac, :sha256, Config.get([Endpoint, :secret_key_base]), url)
  end

  def filename(url_or_path) do
    if path = URI.parse(url_or_path).path, do: Path.basename(path)
  end

  def base_url do
    Config.get([:media_proxy, :base_url], Endpoint.url())
  end

  defp internal_base_url do
    case Config.get([:media_proxy, :internal_base_url]) do
      value when is_binary(value) and value != "" -> value
      _ -> endpoint_http_base_url() || base_url()
    end
  end

  defp endpoint_http_base_url do
    http_config = Config.get([Endpoint, :http], [])

    with ip when is_tuple(ip) <- config_value(http_config, :ip),
         port when is_integer(port) and port in 1..65_535 <- config_value(http_config, :port),
         host when is_binary(host) <- listener_host(ip) do
      URI.to_string(%URI{scheme: "http", host: host, port: port})
    else
      _ -> nil
    end
  end

  defp config_value(config, key) when is_list(config), do: Keyword.get(config, key)
  defp config_value(%{} = config, key), do: Map.get(config, key)
  defp config_value(_config, _key), do: nil

  defp listener_host({0, 0, 0, 0}), do: "127.0.0.1"
  defp listener_host({0, 0, 0, 0, 0, 0, 0, 0}), do: "::1"

  defp listener_host(ip) when tuple_size(ip) in [4, 8] do
    ip
    |> :inet.ntoa()
    |> to_string()
  rescue
    _ -> nil
  end

  defp listener_host(_ip), do: nil

  defp proxy_url(proxy_base_url, path, sig_base64, url_base64, filename) do
    [
      proxy_base_url,
      path,
      sig_base64,
      url_base64,
      filename
    ]
    |> Enum.filter(& &1)
    |> Path.join()
  end

  def build_url(sig_base64, url_base64, filename \\ nil) do
    proxy_url(base_url(), "proxy", sig_base64, url_base64, filename)
  end

  def build_preview_url(sig_base64, url_base64, filename \\ nil, preview_params \\ []) do
    uri = proxy_url(base_url(), "proxy/preview", sig_base64, url_base64, filename)

    UriHelper.modify_uri_params(uri, preview_params)
  end

  def verify_request_path_and_url(
        %Plug.Conn{params: %{"filename" => _}, request_path: request_path},
        url
      ) do
    verify_request_path_and_url(request_path, url)
  end

  def verify_request_path_and_url(request_path, url) when is_binary(request_path) do
    filename = filename(url)

    if filename && not basename_matches?(request_path, filename) do
      {:wrong_filename, filename}
    else
      :ok
    end
  end

  def verify_request_path_and_url(_, _), do: :ok

  # Lemmy-compatible servers commonly federate their own image-proxy URL.
  # Fetching one proxy through another adds a fragile upstream dependency and
  # can hide an otherwise healthy original image behind a remote 400 or 500.
  # Only the standard endpoint and an absolute HTTPS target are accepted. The
  # decoded target still passes this server's normal public-address check when
  # the signed local proxy request is handled.
  defp unwrap_remote_image_proxy_url(url) when is_binary(url) do
    with {:ok, %URI{scheme: "https", path: path, query: query}} <- URI.new(url),
         true <- path in @nested_image_proxy_paths,
         %{"url" => target} <- URI.decode_query(query || ""),
         true <- valid_nested_proxy_target?(target) do
      target
    else
      _ -> url
    end
  rescue
    _ -> url
  end

  defp unwrap_remote_image_proxy_url(url), do: url

  defp valid_nested_proxy_target?(target)
       when is_binary(target) and byte_size(target) <= @max_nested_proxy_url_bytes do
    case URI.new(target) do
      {:ok, %URI{scheme: "https", host: host, userinfo: nil}}
      when is_binary(host) and host != "" ->
        remote_http_url?(target)

      _ ->
        false
    end
  end

  defp valid_nested_proxy_target?(_target), do: false

  defp basename_matches?(path, filename) do
    basename = Path.basename(path)
    basename == filename or URI.decode(basename) == filename or URI.encode(basename) == filename
  end
end
