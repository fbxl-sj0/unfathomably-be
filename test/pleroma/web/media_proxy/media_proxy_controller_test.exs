# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably media proxy
# File: media_proxy_controller_test.exs
# Purpose: Exercise the signed media and preview routes.
# Responsibilities: Check response types, redirects and preview cache behavior.
# Does not fetch attachments from live remote servers.

defmodule Pleroma.Web.MediaProxy.MediaProxyControllerTest do
  use Pleroma.Web.ConnCase

  import Mock
  import Mox

  alias Pleroma.ReverseProxy.ClientMock
  alias Pleroma.Web.MediaProxy
  alias Plug.Conn

  describe "Media Proxy" do
    setup do
      clear_config([:media_proxy, :enabled], true)
      clear_config([Pleroma.Web.Endpoint, :secret_key_base], "00000000000")

      [url: MediaProxy.encode_url("https://google.fn/test.png")]
    end

    test "serves a local placeholder for blocked private image URLs", %{conn: conn} do
      response = get(conn, MediaProxy.encode_url("http://127.0.0.1/avatar.png"))

      assert response.status == 200
      assert get_resp_header(response, "content-type") == ["image/svg+xml"]
    end

    test "does not turn blocked private non-image URLs into placeholders", %{conn: conn} do
      response = get(conn, MediaProxy.encode_url("http://127.0.0.1/video.mp4"))

      assert response.status == 404
    end

    test "it returns 404 when disabled", %{conn: conn} do
      clear_config([:media_proxy, :enabled], false)

      assert %Conn{
               status: 404,
               resp_body: "Not Found"
             } = get(conn, "/proxy/hhgfh/eeeee")

      assert %Conn{
               status: 404,
               resp_body: "Not Found"
             } = get(conn, "/proxy/hhgfh/eeee/fff")
    end

    test "it returns 403 for invalid signature", %{conn: conn, url: url} do
      clear_config([Pleroma.Web.Endpoint, :secret_key_base], "000")
      %{path: path} = URI.parse(url)

      assert %Conn{
               status: 403,
               resp_body: "Forbidden"
             } = get(conn, path)

      assert %Conn{
               status: 403,
               resp_body: "Forbidden"
             } = get(conn, "/proxy/hhgfh/eeee")

      assert %Conn{
               status: 403,
               resp_body: "Forbidden"
             } = get(conn, "/proxy/hhgfh/eeee/fff")
    end

    test "it returns 404 for unsupported remote URL schemes", %{conn: conn} do
      url = MediaProxy.encode_url("data:image/svg+xml,<svg></svg>")

      with_mock Pleroma.ReverseProxy,
        call: fn _conn, _url, _opts -> %Conn{status: :success} end do
        assert %Conn{status: 404, resp_body: "Not Found"} = get(conn, url)
        refute called(Pleroma.ReverseProxy.call(:_, :_, :_))
      end
    end

    test "redirects to valid url when filename is invalidated", %{conn: conn, url: url} do
      invalid_url = String.replace(url, "test.png", "test-file.png")
      response = get(conn, invalid_url)
      assert response.status == 302
      assert redirected_to(response) == url
    end

    test "it performs ReverseProxy.call with valid signature", %{conn: conn, url: url} do
      with_mock Pleroma.ReverseProxy,
        media_call: fn _conn, _url, _opts -> %Conn{status: :success} end do
        assert %Conn{status: :success} = get(conn, url)
      end
    end

    test "it returns 404 when url is in banned_urls cache", %{conn: conn, url: url} do
      MediaProxy.put_in_banned_urls("https://google.fn/test.png")

      with_mock Pleroma.ReverseProxy,
        call: fn _conn, _url, _opts -> %Conn{status: :success} end do
        assert %Conn{status: 404, resp_body: "Not Found"} = get(conn, url)
      end
    end

    test "it applies sandbox CSP to MediaProxy requests", %{conn: conn} do
      media_url = "https://lain.com/image.png"
      media_proxy_url = MediaProxy.encode_url(media_url)

      ClientMock
      |> expect(:request, fn :get, ^media_url, _, _, _ ->
        {:ok, 200, [{"content-type", "image/png"}]}
      end)

      %Conn{resp_headers: headers} = get(conn, media_proxy_url)

      assert {"content-security-policy", "sandbox;"} in headers
    end

    test "it serves a local placeholder when proxied image fetch fails", %{conn: conn} do
      clear_config([:media_proxy, :proxy_opts, :redirect_on_failure], false)

      media_url = "https://dead.example/image.png"
      media_proxy_url = MediaProxy.encode_url(media_url)

      ClientMock
      |> expect(:request, fn :get, ^media_url, _, _, _ ->
        {:error, :nxdomain}
      end)

      response = get(conn, media_proxy_url)

      assert response.status == 200
      assert get_resp_header(response, "content-type") == ["image/svg+xml"]

      assert get_resp_header(response, "content-disposition") == [
               "inline; filename=\"remote-media-unavailable.svg\""
             ]

      assert get_resp_header(response, "cache-control") == ["private, no-store"]
      assert response.resp_body =~ "<svg"
      refute response.resp_body =~ media_url
    end
  end

  describe "Media Preview Proxy" do
    def assert_dependencies_installed do
      missing_dependencies = Pleroma.Helpers.MediaHelper.missing_dependencies()

      assert missing_dependencies == [],
             "Error: missing dependencies (please refer to `docs/installation`): #{inspect(missing_dependencies)}"
    end

    setup do
      clear_config([:media_proxy, :enabled], true)
      clear_config([:media_proxy, :internal_base_url], MediaProxy.base_url())
      clear_config([:media_preview_proxy, :enabled], true)
      clear_config([Pleroma.Web.Endpoint, :secret_key_base], "00000000000")

      original_url = "https://google.fn/test.png"

      [
        url: MediaProxy.encode_preview_url(original_url),
        media_proxy_url: MediaProxy.encode_url(original_url)
      ]
    end

    test "returns 404 when media proxy is disabled", %{conn: conn} do
      clear_config([:media_proxy, :enabled], false)

      assert %Conn{
               status: 404,
               resp_body: "Not Found"
             } = get(conn, "/proxy/preview/hhgfh/eeeee")

      assert %Conn{
               status: 404,
               resp_body: "Not Found"
             } = get(conn, "/proxy/preview/hhgfh/fff")
    end

    test "returns 404 when disabled", %{conn: conn} do
      clear_config([:media_preview_proxy, :enabled], false)

      assert %Conn{
               status: 404,
               resp_body: "Not Found"
             } = get(conn, "/proxy/preview/hhgfh/eeeee")

      assert %Conn{
               status: 404,
               resp_body: "Not Found"
             } = get(conn, "/proxy/preview/hhgfh/fff")
    end

    test "it returns 403 for invalid signature", %{conn: conn, url: url} do
      clear_config([Pleroma.Web.Endpoint, :secret_key_base], "000")
      %{path: path} = URI.parse(url)

      assert %Conn{
               status: 403,
               resp_body: "Forbidden"
             } = get(conn, path)

      assert %Conn{
               status: 403,
               resp_body: "Forbidden"
             } = get(conn, "/proxy/preview/hhgfh/eeee")

      assert %Conn{
               status: 403,
               resp_body: "Forbidden"
             } = get(conn, "/proxy/preview/hhgfh/eeee/fff")
    end

    test "returns 404 for unsupported remote URL schemes", %{conn: conn} do
      url = MediaProxy.encode_preview_url("data:image/svg+xml,<svg></svg>")

      assert %Conn{status: 404, resp_body: "Not Found"} = get(conn, url)
    end

    test "redirects to valid url when filename is invalidated", %{conn: conn, url: url} do
      invalid_url = String.replace(url, "test.png", "test-file.png")
      response = get(conn, invalid_url)
      assert response.status == 302
      assert redirected_to(response) == url
    end

    test "falls back to the media proxy if the preview HEAD request fails", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 500, body: ""}
      end)

      response = get(conn, url)
      assert response.status == 301
      assert redirected_to(response, 301) == media_proxy_url
    end

    test "falls back to the media proxy for an unsupported preview content type", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "application/pdf"}]}
      end)

      response = get(conn, url)
      assert response.status == 301
      assert redirected_to(response, 301) == media_proxy_url
    end

    test "with `static=true` and GIF image preview requested, responds with JPEG image", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      assert_dependencies_installed()

      # Setting a high :min_content_length to ensure this scenario is not affected by its logic
      clear_config([:media_preview_proxy, :min_content_length], 1_000_000_000)

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{
            status: 200,
            body: "",
            headers: [{"content-type", "image/gif"}, {"content-length", "1001718"}]
          }

        %{method: :get, url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: File.read!("test/fixtures/image.gif")}
      end)

      response = get(conn, url <> "?static=true")

      assert response.status == 200
      assert Conn.get_resp_header(response, "content-type") == ["image/jpeg"]
      assert response.resp_body != ""
    end

    test "with GIF image preview requested and no `static` param, redirects to media proxy URI",
         %{
           conn: conn,
           url: url,
           media_proxy_url: media_proxy_url
         } do
      internal_media_proxy_url =
        String.replace(media_proxy_url, MediaProxy.base_url(), "http://192.168.250.41:4000")

      clear_config([:media_proxy, :internal_base_url], "http://192.168.250.41:4000")

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^internal_media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/gif"}]}
      end)

      response = get(conn, url)

      assert response.status == 301
      assert redirected_to(response, 301) == media_proxy_url
    end

    test "keeps an animated WebP on the signed proxy and makes a still on request", %{conn: conn} do
      assert_dependencies_installed()
      clear_config([:media_preview_proxy, :min_content_length], 0)

      source = "https://google.fn/animated.webp"
      preview = MediaProxy.encode_preview_url(source)
      media_proxy_url = MediaProxy.encode_url(source)
      animation = File.read!("test/fixtures/animated.webp")

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/webp"}]}

        %{method: :get, url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: animation}

        %{method: "HEAD", url: ^source} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/webp"}]}

        %{method: :get, url: ^source} ->
          %Tesla.Env{status: 200, body: animation}
      end)

      assert redirected_to(get(conn, preview), 301) == media_proxy_url
      assert redirected_to(get(conn, preview <> "?size=480"), 301) == media_proxy_url
      still = get(conn, preview <> "?static=true")
      assert still.status == 200
      assert get_resp_header(still, "content-type") == ["image/jpeg"]
      assert <<0xFF, 0xD8, 0xFF, _::binary>> = still.resp_body
      assert length(:binary.matches(still.resp_body, <<0xFF, 0xD8, 0xFF>>)) == 1
    end

    test "serves distinct allowlisted image sizes and redirects aliases", %{conn: conn} do
      assert_dependencies_installed()
      clear_config([:media_preview_proxy, :image_sizes], [320, 480])

      source = "https://google.fn/sized-fixture.png"
      preview = MediaProxy.encode_preview_url(source)
      png = File.read!("test/fixtures/image.png")

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^source} ->
          %Tesla.Env{status: 200, headers: [{"content-type", "image/png"}]}

        %{method: :get, url: ^source} ->
          %Tesla.Env{status: 200, body: png}
      end)

      assert redirected_to(get(conn, preview <> "?size=0320")) == preview

      for size <- [320, 480, 320] do
        response = get(conn, preview <> "?size=#{size}")
        assert response.status == 200
        assert get_resp_header(response, "content-type") == ["image/png"]

        assert <<137, "PNG", 13, 10, 26, 10, 13::32, "IHDR", ^size::32, _::binary>> =
                 response.resp_body
      end
    end

    test "negotiates AVIF separately from JPEG and respects a zero quality value", %{conn: conn} do
      assert_dependencies_installed()
      clear_config([:media_preview_proxy, :avif], true)
      clear_config([:media_preview_proxy, :image_sizes], [480])

      source = "https://google.fn/avif-preview-fixture.jpg"
      resized = MediaProxy.encode_preview_url(source, size: 480)
      fallback_source = source <> "?fallback=1"
      jpeg = File.read!("test/fixtures/DSCN0010.jpg")
      avif = <<16::32, "ftyp", "avif", 0::32>>

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: url} when url in [source, fallback_source] ->
          %Tesla.Env{status: 200, headers: [{"content-type", "image/jpeg"}]}

        %{method: :get, url: url} when url in [source, fallback_source] ->
          %Tesla.Env{status: 200, body: jpeg}
      end)

      with_mock Pleroma.Helpers.MediaTransform,
        avif_preview: fn path, 480, options ->
          assert File.read!(path) == jpeg
          assert options[:timeout] > 0
          {:ok, avif}
        end do
        accepted = conn |> put_req_header("accept", "image/avif") |> get(resized)
        declined = conn |> put_req_header("accept", "image/avif;q=0") |> get(resized)

        assert get_resp_header(accepted, "content-type") == ["image/avif"]
        assert accepted.resp_body == avif
        assert get_resp_header(declined, "content-type") == ["image/jpeg"]
        assert "Accept" in get_resp_header(accepted, "vary")
        assert "Accept" in get_resp_header(declined, "vary")
        assert_called_exactly(Pleroma.Helpers.MediaTransform.avif_preview(:_, 480, :_), 1)
      end

      with_mock Pleroma.Helpers.MediaTransform,
        avif_preview: fn _path, 480, _options -> {:error, :timeout} end do
        fallback =
          conn
          |> put_req_header("accept", "image/avif")
          |> get(MediaProxy.encode_preview_url(fallback_source, size: 480))

        assert fallback.status == 200
        assert get_resp_header(fallback, "content-type") == ["image/jpeg"]
        assert "Accept" in get_resp_header(fallback, "vary")
        assert_called_exactly(Pleroma.Helpers.MediaTransform.avif_preview(:_, 480, :_), 1)
      end
    end

    test "with `static` param and JPEG image preview requested, " <>
           "redirects to media preview proxy URI without `static` param",
         %{
           conn: conn,
           url: url,
           media_proxy_url: media_proxy_url
         } do
      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/jpeg"}]}
      end)

      response = get(conn, url <> "?static=true")

      assert response.status == 302
      assert redirected_to(response) == url
    end

    test "with :min_content_length setting not matched by Content-Length header, " <>
           "redirects to media proxy URI",
         %{
           conn: conn,
           url: url,
           media_proxy_url: media_proxy_url
         } do
      clear_config([:media_preview_proxy, :min_content_length], 100_000)

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{
            status: 200,
            body: "",
            headers: [{"content-type", "image/gif"}, {"content-length", "5000"}]
          }
      end)

      response = get(conn, url)

      assert response.status == 301
      assert redirected_to(response, 301) == media_proxy_url
    end

    test "redirects to media proxy URI with 301 when image is too small for preview", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      clear_config([:media_preview_proxy],
        enabled: true,
        min_content_length: 1000,
        image_quality: 85,
        thumbnail_max_width: 100,
        thumbnail_max_height: 100
      )

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{
            status: 200,
            body: "",
            headers: [{"content-type", "image/png"}, {"content-length", "500"}]
          }
      end)

      response = get(conn, url)

      assert response.status == 301
      assert redirected_to(response, 301) == media_proxy_url
    end

    test "thumbnails PNG images into PNG", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      assert_dependencies_installed()

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/png"}]}

        %{method: :get, url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: File.read!("test/fixtures/image.png")}
      end)

      response = get(conn, url)

      assert response.status == 200
      assert Conn.get_resp_header(response, "content-type") == ["image/png"]
      assert response.resp_body != ""
    end

    test "thumbnails a PNG whose HEAD response has a generic content type", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      assert_dependencies_installed()

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{
            status: 200,
            body: "",
            headers: [{"content-type", "application/octet-stream; charset=binary"}]
          }

        %{method: :get, url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: File.read!("test/fixtures/image.png")}
      end)

      response = get(conn, url)

      assert response.status == 200
      assert Conn.get_resp_header(response, "content-type") == ["image/png"]
      assert response.resp_body != ""
    end

    test "thumbnails JPEG images into JPEG", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      assert_dependencies_installed()

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/jpeg"}]}

        %{method: :get, url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: File.read!("test/fixtures/image.jpg")}
      end)

      response = get(conn, url)

      assert response.status == 200
      assert Conn.get_resp_header(response, "content-type") == ["image/jpeg"]
      assert response.resp_body != ""
    end

    test "falls back to the media proxy in case of a thumbnailing error", %{
      conn: conn,
      url: url,
      media_proxy_url: media_proxy_url
    } do
      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "", headers: [{"content-type", "image/jpeg"}]}

        %{method: :get, url: ^media_proxy_url} ->
          %Tesla.Env{status: 200, body: "<html><body>error</body></html>"}
      end)

      response = get(conn, url)

      assert response.status == 301
      assert redirected_to(response, 301) == media_proxy_url
    end
  end
end

# end of media_proxy_controller_test.exs
