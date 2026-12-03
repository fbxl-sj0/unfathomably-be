# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: media_proxy_controller.ex
# Purpose: Serve admitted original media and bounded generated previews.
# Owns request validation, current ban checks, preview cache decisions and HTTP rendering.
# Does not make signed public media URLs into private attachment credentials.

defmodule Pleroma.Web.MediaProxy.MediaProxyController do
  use Pleroma.Web, :controller

  alias Pleroma.Config
  alias Pleroma.Helpers.MediaHelper
  alias Pleroma.Helpers.UriHelper
  alias Pleroma.ReverseProxy
  alias Pleroma.Web.MediaProxy
  alias Plug.Conn

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)
  @preview_cache :media_preview_cache

  # The cache is limited to 500 entries by the application supervisor. Keeping
  # each generated body below 256 KiB bounds its worst-case binary memory use.
  @max_cached_preview_bytes 256 * 1024

  plug(:sandbox)

  def remote(conn, %{"sig" => sig64, "url" => url64}) do
    # This value is recorded by our endpoint, never taken from a request header.
    # Restore HEAD only at the forwarding boundary; ordinary GET routing stays
    # compatible with Plug.Head elsewhere in the application.
    conn =
      if conn.private[:pleroma_original_method] == "HEAD",
        do: %{conn | method: "HEAD"},
        else: conn

    with {_, true} <- {:enabled, MediaProxy.enabled?()},
         {:ok, url} <- MediaProxy.decode_url(sig64, url64),
         :ok <- MediaProxy.verify_fetch_url(url),
         :ok <- MediaProxy.verify_request_path_and_url(conn, url) do
      ReverseProxy.media_call(conn, url, media_proxy_opts())
    else
      {:enabled, false} ->
        send_resp(conn, 404, Conn.Status.reason_phrase(404))

      {:error, :banned_url} ->
        send_resp(conn, 404, Conn.Status.reason_phrase(404))

      {:error, :unsupported_remote_url} ->
        unsupported_remote_response(conn)

      {:error, :invalid_signature} ->
        send_resp(conn, 403, Conn.Status.reason_phrase(403))

      {:wrong_filename, filename} ->
        redirect(conn, external: MediaProxy.build_url(sig64, url64, filename))
    end
  end

  def preview(%Conn{} = conn, %{"sig" => sig64, "url" => url64}) do
    with {_, true} <- {:enabled, MediaProxy.preview_enabled?()},
         {:ok, url} <- MediaProxy.decode_url(sig64, url64),
         :ok <- MediaProxy.verify_fetch_url(url),
         :ok <- MediaProxy.verify_request_path_and_url(conn, url) do
      handle_preview(conn, url)
    else
      {:enabled, false} ->
        send_resp(conn, 404, Conn.Status.reason_phrase(404))

      {:error, :banned_url} ->
        send_resp(conn, 404, Conn.Status.reason_phrase(404))

      {:error, :unsupported_remote_url} ->
        send_resp(conn, 404, Conn.Status.reason_phrase(404))

      {:error, :invalid_signature} ->
        send_resp(conn, 403, Conn.Status.reason_phrase(403))

      {:wrong_filename, filename} ->
        redirect(conn, external: MediaProxy.build_preview_url(sig64, url64, filename))
    end
  end

  defp handle_preview(conn, url) do
    case conn.params["size"] do
      nil ->
        handle_preview(conn, url, nil)

      requested when is_binary(requested) ->
        case Enum.find(MediaProxy.preview_image_sizes(), &(Integer.to_string(&1) == requested)) do
          nil -> redirect_without_size(conn)
          size -> handle_preview(conn, url, size)
        end

      _ ->
        redirect_without_size(conn)
    end
  end

  defp redirect_without_size(conn) do
    uri = conn |> current_url() |> UriHelper.modify_uri_params(%{}, ["size"])
    redirect(conn, external: uri)
  end

  defp handle_preview(conn, url, size) do
    media_proxy_url = MediaProxy.url(url)
    static = conn.params["static"] in ["true", true]

    if static and is_integer(size) do
      redirect_without_size(conn)
    else
      # The source was verified by the signed preview route. Sized previews
      # fetch it through the public media pool, whose address policy rejects
      # our private HA listener as well as other private destinations.
      fetch_url = if size, do: url, else: MediaProxy.internal_url(url)
      {conn, avif?} = negotiate_avif(conn, size)
      decision = cached_preview_decision(media_proxy_url, fetch_url, static, {size, avif?})

      case decision do
        {:error, _reason} when is_integer(size) -> redirect_without_size(conn)
        _ -> render_preview_decision(decision, conn, media_proxy_url)
      end
    end
  end

  # Keep AVIF on smaller variants. Larger samples left too little room for
  # JPEG fallback within the same timeout on the slower application node.
  defp negotiate_avif(conn, size) when is_integer(size) and size <= 960 do
    if Config.get([:media_preview_proxy, :avif], false) == true do
      avif? =
        conn
        |> get_req_header("accept")
        |> Pleroma.Web.MediaType.match([{"image", "avif"}])
        |> then(&(&1 != nil))

      {prepend_resp_headers(conn, [{"vary", "Accept"}]), avif?}
    else
      {conn, false}
    end
  end

  defp negotiate_avif(conn, _size), do: {conn, false}

  defp cached_preview_decision(media_proxy_url, internal_media_proxy_url, static, size) do
    cache_key = {media_proxy_url, static, size}

    case @cachex.get(@preview_cache, cache_key) do
      {:ok, nil} ->
        fetch_preview_decision(cache_key, media_proxy_url, internal_media_proxy_url, static, size)

      {:ok, decision} ->
        decision

      _ ->
        build_preview_decision(media_proxy_url, internal_media_proxy_url, static, size)
    end
  rescue
    _ -> build_preview_decision(media_proxy_url, internal_media_proxy_url, static, size)
  catch
    _, _ -> build_preview_decision(media_proxy_url, internal_media_proxy_url, static, size)
  end

  defp fetch_preview_decision(cache_key, media_proxy_url, internal_media_proxy_url, static, size) do
    @cachex.fetch!(@preview_cache, cache_key, fn _cache_key ->
      decision = build_preview_decision(media_proxy_url, internal_media_proxy_url, static, size)

      if cacheable_preview_decision?(decision) do
        {:commit, decision}
      else
        {:ignore, decision}
      end
    end)
  rescue
    _ -> build_preview_decision(media_proxy_url, internal_media_proxy_url, static, size)
  catch
    _, _ -> build_preview_decision(media_proxy_url, internal_media_proxy_url, static, size)
  end

  defp build_preview_decision(media_proxy_url, internal_media_proxy_url, static, {size, avif?}) do
    with false <- MediaHelper.preview_failed?(media_proxy_url),
         {:ok, %{status: status} = head_response} when status in 200..299 <-
           Pleroma.HTTP.request(
             "HEAD",
             internal_media_proxy_url,
             [],
             [],
             preview_http_client_opts()
           ) do
      content_type = normalize_content_type(Tesla.get_header(head_response, "content-type"))
      content_length = parse_content_length(Tesla.get_header(head_response, "content-length"))

      cond do
        size && not static ->
          build_sized_preview(content_type, internal_media_proxy_url, size, avif?)

        static and content_type in ["image/gif", "image/webp"] ->
          build_jpeg_preview(internal_media_proxy_url, true)

        static and content_type in ["application/octet-stream", "binary/octet-stream"] and
            MIME.from_path(URI.parse(internal_media_proxy_url).path || "") == "image/webp" ->
          build_jpeg_preview(internal_media_proxy_url, true)

        static ->
          {:redirect, :drop_static}

        content_type == "image/gif" ->
          {:redirect, :media_proxy}

        min_content_length_for_preview() > 0 and content_length > 0 and
            content_length < min_content_length_for_preview() ->
          {:redirect, :media_proxy}

        true ->
          build_preview(content_type, internal_media_proxy_url)
      end
    else
      true ->
        {:error, :cached_failure}

      {_, %{status: status}} ->
        {:error, {:http_status, status}}

      {:error, reason} ->
        {:error, reason}

      _ ->
        {:error, :invalid_head_response}
    end
  end

  defp build_sized_preview(content_type, url, size, avif?)
       when content_type in ["image/jpeg", "image/png", "image/webp"] do
    {format, mime, filename} =
      if content_type == "image/png",
        do: {"png", "image/png", "preview.png"},
        else: {"jpg", "image/jpeg", "preview.jpg"}

    opts = %{
      max_width: size,
      max_height: size,
      quality: Config.get!([:media_preview_proxy, :image_quality]),
      format: format,
      variant?: true,
      avif?: avif? and content_type == "image/jpeg"
    }

    case MediaHelper.image_resize(url, opts) do
      {:ok, {:avif, body}} ->
        {:body, ["image/avif", "preview.avif"], body}

      {:ok, body} ->
        {:body, [mime, filename], body}

      {:error, animation} when animation in [:animated_png, :animated_webp] ->
        {:redirect, :media_proxy}

      {:error, _reason} = error ->
        error
    end
  end

  defp build_sized_preview(_type, _url, _size, _avif?), do: {:error, :unsupported_preview_variant}

  defp build_preview("image/png" <> _ = _content_type, media_proxy_url) do
    build_png_preview(media_proxy_url)
  end

  defp build_preview("image/jxl", media_proxy_url) do
    build_jpegxl_preview(media_proxy_url)
  end

  defp build_preview("image/" <> _ = _content_type, media_proxy_url) do
    build_jpeg_preview(media_proxy_url)
  end

  defp build_preview("video/" <> _ = _content_type, media_proxy_url) do
    build_video_preview(media_proxy_url)
  end

  defp build_preview(content_type, media_proxy_url)
       when content_type in ["application/octet-stream", "binary/octet-stream"] do
    # HEAD has no body for the media proxy to sniff. Use only a recognized
    # filename as a decoder hint; the generated thumbnail, not the upstream
    # bytes, is returned to the browser. Decoder failures still fall back to
    # the ordinary signed media proxy URL.
    media_type = MIME.from_path(URI.parse(media_proxy_url).path || "")

    case media_type do
      "image/png" ->
        build_png_preview(media_proxy_url)

      "image/jxl" ->
        build_jpegxl_preview(media_proxy_url)

      type when type in ["image/jpeg", "image/webp", "image/gif", "image/avif"] ->
        build_jpeg_preview(media_proxy_url)

      type when type in ["video/mp4", "video/webm", "video/quicktime", "video/ogg"] ->
        build_video_preview(media_proxy_url)

      _ ->
        {:error, {:unsupported_content_type, content_type}}
    end
  end

  defp build_preview(unsupported_content_type, _media_proxy_url) do
    {:error, {:unsupported_content_type, unsupported_content_type}}
  end

  defp build_png_preview(media_proxy_url) do
    quality = Config.get!([:media_preview_proxy, :image_quality])
    {thumbnail_max_width, thumbnail_max_height} = thumbnail_max_dimensions()

    with {:ok, thumbnail_binary} <-
           MediaHelper.image_resize(
             media_proxy_url,
             %{
               max_width: thumbnail_max_width,
               max_height: thumbnail_max_height,
               quality: quality,
               format: "png"
             }
           ) do
      {:body, ["image/png", "preview.png"], thumbnail_binary}
    else
      {:error, :animated_webp} -> {:redirect, :media_proxy}
      {:error, :overload} -> {:error, :preview_busy}
      _ -> {:error, :image_resize_failed}
    end
  end

  defp build_jpeg_preview(media_proxy_url, still? \\ false) do
    quality = Config.get!([:media_preview_proxy, :image_quality])
    {thumbnail_max_width, thumbnail_max_height} = thumbnail_max_dimensions()

    with {:ok, thumbnail_binary} <-
           MediaHelper.image_resize(
             media_proxy_url,
             %{
               max_width: thumbnail_max_width,
               max_height: thumbnail_max_height,
               quality: quality,
               still: still?
             }
           ) do
      {:body, ["image/jpeg", "preview.jpg"], thumbnail_binary}
    else
      {:error, :animated_webp} -> {:redirect, :media_proxy}
      {:error, :overload} -> {:error, :preview_busy}
      _ -> {:error, :image_resize_failed}
    end
  end

  defp build_jpegxl_preview(media_proxy_url) do
    quality = Config.get!([:media_preview_proxy, :image_quality])
    {thumbnail_max_width, thumbnail_max_height} = thumbnail_max_dimensions()

    with {:ok, thumbnail_binary} <-
           MediaHelper.jpegxl_preview(media_proxy_url, %{
             max_width: thumbnail_max_width,
             max_height: thumbnail_max_height,
             quality: quality
           }) do
      {:body, ["image/jpeg", "preview.jpg"], thumbnail_binary}
    else
      {:error, :overload} -> {:error, :preview_busy}
      _ -> {:error, :jpegxl_preview_failed}
    end
  end

  defp build_video_preview(media_proxy_url) do
    with {:ok, thumbnail_binary} <-
           MediaHelper.video_framegrab(media_proxy_url) do
      {:body, ["image/jpeg", "preview.jpg"], thumbnail_binary}
    else
      {:error, :overload} -> {:error, :preview_busy}
      _ -> {:error, :video_framegrab_failed}
    end
  end

  defp cacheable_preview_decision?({:body, _content_info, body}) when is_binary(body),
    do: byte_size(body) <= @max_cached_preview_bytes

  defp cacheable_preview_decision?({:redirect, _target}), do: true
  defp cacheable_preview_decision?(_decision), do: false

  defp render_preview_decision(
         {:body, content_info, thumbnail_binary},
         conn,
         _media_proxy_url
       ) do
    conn
    |> put_preview_response_headers(content_info)
    |> send_resp(200, thumbnail_binary)
  end

  defp render_preview_decision({:redirect, :media_proxy}, conn, media_proxy_url) do
    conn
    |> put_status(301)
    |> redirect(external: media_proxy_url)
  end

  defp render_preview_decision({:redirect, :drop_static}, conn, _media_proxy_url) do
    drop_static_param_and_redirect(conn)
  end

  defp render_preview_decision({:error, :cached_failure}, conn, media_proxy_url) do
    render_preview_decision({:redirect, :media_proxy}, conn, media_proxy_url)
  end

  defp render_preview_decision({:error, :preview_busy}, conn, media_proxy_url) do
    render_preview_decision({:redirect, :media_proxy}, conn, media_proxy_url)
  end

  defp render_preview_decision({:error, reason}, conn, media_proxy_url) do
    cache_preview_failure(conn, media_proxy_url, reason)
  end

  defp drop_static_param_and_redirect(conn) do
    uri_without_static_param =
      conn
      |> current_url()
      |> UriHelper.modify_uri_params(%{}, ["static"])

    redirect(conn, external: uri_without_static_param)
  end

  defp cache_preview_failure(conn, media_proxy_url, _reason) do
    MediaHelper.cache_preview_failure(media_proxy_url)
    render_preview_decision({:redirect, :media_proxy}, conn, media_proxy_url)
  end

  defp put_preview_response_headers(
         conn,
         [content_type, filename] = _content_info
       ) do
    conn
    |> put_resp_header("content-type", content_type)
    |> put_resp_header("content-disposition", "inline; filename=\"#{filename}\"")
    |> put_resp_header("cache-control", ReverseProxy.default_cache_control_header())
  end

  defp thumbnail_max_dimensions do
    config = media_preview_proxy_config()

    thumbnail_max_width = Keyword.fetch!(config, :thumbnail_max_width)
    thumbnail_max_height = Keyword.fetch!(config, :thumbnail_max_height)

    {thumbnail_max_width, thumbnail_max_height}
  end

  defp min_content_length_for_preview do
    Keyword.get(media_preview_proxy_config(), :min_content_length, 0)
  end

  defp preview_http_client_opts do
    Config.get([:media_proxy, :proxy_opts, :http], pool: :media)
    |> Keyword.put(:public_only, true)
    |> Keyword.put(:connect_timeout, preview_operation_timeout())
    |> Keyword.put(:recv_timeout, preview_operation_timeout())
  end

  defp preview_operation_timeout do
    case Keyword.get(media_preview_proxy_config(), :operation_timeout, 2_000) do
      timeout when is_integer(timeout) and timeout > 0 -> min(timeout, 10_000)
      _ -> 2_000
    end
  end

  defp parse_content_length(value) when is_binary(value) do
    case Integer.parse(value) do
      {content_length, ""} when content_length >= 0 -> content_length
      _ -> 0
    end
  end

  defp parse_content_length(_), do: 0

  defp normalize_content_type(value) when is_binary(value) do
    value
    |> String.split(";", parts: 2)
    |> hd()
    |> String.trim()
    |> String.downcase()
  end

  defp normalize_content_type(_), do: nil

  # Private and otherwise unsupported origins remain blocked before any network
  # request is made. Signed image URLs can still use the same local placeholder
  # as failed upstream image fetches, which keeps stale avatars from becoming
  # broken browser resources without weakening the SSRF boundary.
  defp unsupported_remote_response(conn) do
    attachment_name = Map.get(conn.params, "filename")

    if image_attachment?(conn, attachment_name) do
      ReverseProxy.failed_image_placeholder(conn)
    else
      send_resp(conn, 404, Conn.Status.reason_phrase(404))
    end
  end

  defp image_attachment?(conn, attachment_name) do
    filename_is_image? =
      is_binary(attachment_name) and
        attachment_name
        |> MIME.from_path()
        |> String.starts_with?("image/")

    accept_requests_image? =
      conn
      |> get_req_header("accept")
      |> Enum.any?(fn accept ->
        accept
        |> String.downcase()
        |> String.contains?("image/")
      end)

    filename_is_image? or accept_requests_image?
  end

  defp media_preview_proxy_config do
    Config.get!([:media_preview_proxy])
  end

  defp media_proxy_opts do
    Config.get([:media_proxy, :proxy_opts], [])
    |> Keyword.update(:http, [public_only: true], &Keyword.put(&1, :public_only, true))
    |> Keyword.put_new(:image_fallback_on_failure, true)
    |> Keyword.put_new(:sniff_content_type, true)
  end

  defp sandbox(conn, _params) do
    conn
    |> merge_resp_headers([{"content-security-policy", "sandbox;"}])
  end
end

# end of media_proxy_controller.ex
