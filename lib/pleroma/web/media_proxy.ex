# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: media_proxy.ex
# Purpose: Sign original media URLs and construct local proxy discovery links.
# Owns URL admission, signing, cosmetic filename encoding and cache helpers.
# Does not fetch media bytes, transform images or authenticate application users.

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
  # Keep parsing bounded while removing proxy chains accumulated across
  # several forum hops.
  @max_nested_image_proxy_layers 4

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)

  def cache_table, do: @cache_table

  @spec in_banned_urls(String.t()) :: boolean()
  def in_banned_urls(url) do
    Enum.any?(banned_url_keys(url), &elem(@cachex.exists?(@cache_table, &1), 1))
  end

  def remove_from_banned_urls(urls) when is_list(urls) do
    @cachex.execute!(@cache_table, fn cache ->
      Enum.each(banned_url_keys(urls), &@cachex.del(cache, &1))
    end)
  end

  def remove_from_banned_urls(url) when is_binary(url) do
    result = @cachex.del(@cache_table, url(url))
    Enum.each(banned_url_keys(url) -- [url(url)], &@cachex.del(@cache_table, &1))
    result
  end

  def put_in_banned_urls(urls) when is_list(urls) do
    @cachex.execute!(@cache_table, fn cache ->
      Enum.each(banned_url_keys(urls), &@cachex.put(cache, &1, true))
    end)
  end

  def put_in_banned_urls(url) when is_binary(url) do
    result = @cachex.put(@cache_table, url(url), true)
    Enum.each(banned_url_keys(url) -- [url(url)], &@cachex.put(@cache_table, &1, true))
    result
  end

  # The signed origin has not changed, but older nodes used an unescaped
  # cosmetic filename as part of their cache key. Keep both forms during a
  # rolling upgrade, including preview keys, without decoding the origin.
  defp banned_url_keys(urls) do
    urls
    |> List.wrap()
    |> Enum.flat_map(fn origin ->
      origin = unwrap_remote_image_proxy_url(origin)

      origin
      |> Invalidation.prepare_urls()
      |> Enum.flat_map(fn proxy -> [proxy, legacy_filename_url(proxy, origin)] end)
    end)
    |> Enum.uniq()
  end

  defp legacy_filename_url(proxy, origin) when is_binary(proxy) and proxy != origin do
    case filename(origin) do
      nil -> proxy
      filename -> String.replace_suffix(proxy, "/" <> encoded_filename(filename), "/" <> filename)
    end
  end

  defp legacy_filename_url(proxy, _origin), do: proxy

  def url(url) when is_nil(url) or url == "", do: nil
  def url("//" <> _ = url), do: url("https:" <> url)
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

  @doc "Checks current fetch policy before either original or cached preview access."
  @spec verify_fetch_url(term()) :: :ok | {:error, :unsupported_remote_url | :banned_url}
  def verify_fetch_url(url) do
    with :ok <- verify_remote_http_url(url),
         false <- in_banned_urls(url) do
      :ok
    else
      true -> {:error, :banned_url}
      error -> error
    end
  end

  def preview_url(url, preview_params \\ [])
  def preview_url("//" <> _ = url, preview_params),
    do: preview_url("https:" <> url, preview_params)

  def preview_url(url, preview_params) do
    url = unwrap_remote_image_proxy_url(url)

    if preview_enabled?() and url_proxiable?(url) do
      encode_preview_url(url, preview_params)
    else
      url(url)
    end
  end

  # Keep the number and dimensions of on-demand representations bounded.
  # The existing signature still authenticates the source URL on older peers.
  def preview_image_sizes do
    case Config.get([:media_preview_proxy, :image_sizes], [480, 960, 1600]) do
      sizes when is_list(sizes) ->
        sizes
        |> Enum.filter(&(is_integer(&1) and &1 in 1..1600))
        |> Enum.uniq()
        |> Enum.sort()
        |> Enum.take(3)

      _ ->
        []
    end
  end

  def image_previews(url, content_type, %{"width" => width, "height" => height})
      when content_type in ["image/jpeg", "image/png", "image/webp"] and
             is_integer(width) and width in 1..100_000 and is_integer(height) and
             height in 1..100_000 do
    url = unwrap_remote_image_proxy_url(url)

    if preview_enabled?() and url_proxiable?(url) do
      long_side = max(width, height)

      for size <- preview_image_sizes(), size < long_side do
        %{
          size: size,
          url: encode_preview_url(url, size: size),
          width: max(1, round(width * size / long_side)),
          height: max(1, round(height * size / long_side))
        }
      end
    else
      []
    end
  end

  def image_previews(_url, _content_type, _dimensions), do: []

  def enabled?, do: Config.get([:media_proxy, :enabled], false)

  # Note: media proxy must be enabled for media preview proxy in order to load all
  #   non-local non-whitelisted URLs through it and be sure that body size constraint is preserved.
  def preview_enabled?, do: enabled?() and !!Config.get([:media_preview_proxy, :enabled])

  @spec local?(term()) :: boolean()
  def local?(url) when is_binary(url) do
    # An origin is its scheme, hostname and effective port, not a textual
    # prefix. A lookalike host must not bypass proxying or browser policy.
    with true <- String.valid?(url),
         {:ok, %URI{scheme: scheme, host: host, userinfo: nil} = candidate} <- URI.new(url),
         true <- scheme in ["http", "https"] and is_binary(host),
         {:ok, %URI{host: local_host} = endpoint} <- URI.new(Endpoint.url()),
         true <- is_binary(local_host) do
      candidate.scheme == endpoint.scheme and candidate.port == endpoint.port and
        String.downcase(host) == String.downcase(local_host)
    else
      _ -> false
    end
  end

  def local?(_url), do: false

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
      encoded_filename(filename)
    ]
    |> Enum.filter(& &1)
    |> Path.join()
  end

  defp encoded_filename(nil), do: nil

  defp encoded_filename(filename) do
    # The signature owns the original remote URL, not this cosmetic path hint.
    # Escape Unicode and delimiters while preserving existing percent triplets,
    # including a literal percent already encoded as %25.
    filename
    |> URI.encode(&URI.char_unreserved?/1)
    |> then(&Regex.replace(~r/%25([0-9a-fA-F]{2})/, &1, "%\\1"))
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
  # bounded loop also removes chains created when several forums proxy the same
  # image. The final target still passes this server's normal public-address
  # check when the signed local proxy request is handled.
  defp unwrap_remote_image_proxy_url(url) when is_binary(url) do
    Enum.reduce_while(1..@max_nested_image_proxy_layers, url, fn _layer, current ->
      next = unwrap_remote_image_proxy_url_once(current)

      if next == current do
        {:halt, current}
      else
        {:cont, next}
      end
    end)
  rescue
    _ -> url
  end

  defp unwrap_remote_image_proxy_url(url), do: url

  defp unwrap_remote_image_proxy_url_once(url) do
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
    # The builder may preserve existing escapes and encode other bytes in
    # the same basename. Accept its exact output and compare decoded names
    # for clients that send the equivalent spelling. Decode each side once.
    basename == encoded_filename(filename) or URI.decode(basename) == URI.decode(filename)
  end
end

# end of media_proxy.ex
