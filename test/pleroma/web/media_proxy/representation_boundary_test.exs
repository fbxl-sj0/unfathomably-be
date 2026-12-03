# Project: Unfathomably media responses
# File: representation_boundary_test.exs
# Purpose: Keep proxy filenames safe and response metadata tied to served bytes.
# Owns signed URL, raw/ranged and actual thumbnail response regression cases.
# Does not bypass URL admission or prove live reverse-proxy/browser behavior.

defmodule Pleroma.Web.MediaProxy.RepresentationBoundaryTest do
  use Pleroma.Web.ConnCase, async: false

  import Mox

  alias Pleroma.ReverseProxy
  alias Pleroma.ReverseProxy.ClientMock
  alias Pleroma.Web.MediaProxy

  @moduletag capture_log: true

  setup :verify_on_exit!

  setup do
    clear_config([:media_proxy, :enabled], true)
    clear_config([:media_proxy, :internal_base_url], MediaProxy.base_url())
    clear_config([:media_preview_proxy, :enabled], true)
    clear_config([Pleroma.Web.Endpoint, :secret_key_base], "00000000000")
    :ok
  end

  for {filename, encoded} <- [
        {"\u96EA cover[1].png", "%E9%9B%AA%20cover%5B1%5D.png"},
        {"already%20encoded.png", "already%20encoded.png"},
        {"literal%2520.png", "literal%2520.png"},
        {"bare%.png", "bare%25.png"},
        {"parentheses(1).png", "parentheses%281%29.png"},
        {"image%20(76).png", "image%20%2876%29.png"},
        {"user's.png", "user%27s.png"}
      ] do
    test "proxy filename #{encoded} stays ASCII without changing the signed origin" do
      original = "https://media.example/" <> unquote(filename)
      expected = unquote(encoded)

      for url <- [
            MediaProxy.encode_url(original),
            MediaProxy.internal_url(original),
            MediaProxy.encode_preview_url(original)
          ] do
        path = URI.parse(url).path
        assert Path.basename(path) == expected
        assert Enum.all?(String.to_charlist(url), &(&1 < 128))
        assert MediaProxy.verify_request_path_and_url(path, original) == :ok
      end

      assert MediaProxy.decode_url(MediaProxy.encode_url(original)) == {:ok, original}
    end
  end

  test "raw media retains metadata for its unchanged body", %{conn: conn} do
    body = "abcdef"
    url = "https://media.example/uf-native-057-raw.mp4"

    mock_body(
      url,
      200,
      [
        {"content-type", "video/mp4"},
        {"content-length", "6"},
        {"accept-ranges", "bytes"}
      ],
      body
    )

    response = ReverseProxy.call(conn, url)
    assert response.status == 200
    assert response.resp_body == body
    assert get_resp_header(response, "accept-ranges") == ["bytes"]
    assert get_resp_header(response, "content-range") == []
    assert_honest_length(response)
  end

  test "partial media retains its subset length and complete-representation range", %{conn: conn} do
    url = "https://media.example/uf-native-057-range.mp4"

    mock_body(
      url,
      206,
      [
        {"content-type", "video/mp4"},
        {"content-length", "3"},
        {"content-range", "bytes 0-2/20"},
        {"accept-ranges", "bytes"}
      ],
      "abc"
    )

    response =
      conn
      |> put_req_header("range", "bytes=0-2")
      |> ReverseProxy.call(url, max_body_length: 3)

    assert response.status == 206
    assert response.resp_body == "abc"
    assert get_resp_header(response, "content-range") == ["bytes 0-2/20"]
    assert get_resp_header(response, "accept-ranges") == ["bytes"]
    assert_honest_length(response)
  end

  for {mime, fixture, query, threshold} <- [
        {"image/png", "test/fixtures/image.png", "", 0},
        {"image/gif", "test/fixtures/image.gif", "?static=true", 1_000_000_000}
      ] do
    test "#{mime} previews cannot inherit the original representation's metadata", %{conn: conn} do
      clear_config([:media_preview_proxy, :min_content_length], unquote(threshold))
      clear_config([:media_preview_proxy, :thumbnail_max_width], 16)
      clear_config([:media_preview_proxy, :thumbnail_max_height], 16)
      original = "https://google.fn/uf-native-057.png"
      proxy = MediaProxy.encode_url(original)
      body = File.read!(unquote(fixture))

      original_headers = [
        {"content-type", unquote(mime)},
        {"content-length", "666666"},
        {"content-range", "bytes 0-665/666666"},
        {"accept-ranges", "bytes"},
        {"etag", "origin-057"}
      ]

      Tesla.Mock.mock(fn
        %{method: "HEAD", url: ^proxy} ->
          %Tesla.Env{status: 200, body: "", headers: original_headers}

        %{method: :get, url: ^proxy} ->
          %Tesla.Env{status: 200, body: body, headers: original_headers}
      end)

      response = get(conn, MediaProxy.encode_preview_url(original) <> unquote(query))
      assert response.status == 200
      assert response.resp_body != ""
      assert get_resp_header(response, "content-length") != ["666666"]
      assert get_resp_header(response, "content-range") == []
      assert get_resp_header(response, "accept-ranges") == []
      assert get_resp_header(response, "etag") != ["origin-057"]
      assert_honest_length(response)
    end
  end

  defp mock_body(url, status, headers, body) do
    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, status, headers, %{phase: 0}}
    end)
    |> expect(:stream_body, 2, fn
      %{phase: 0} -> {:ok, body, %{phase: 1}}
      %{phase: 1} -> :done
    end)
    |> expect(:close, fn %{phase: 0} -> :ok end)
  end

  defp assert_honest_length(response) do
    case get_resp_header(response, "content-length") do
      [] -> :ok
      [length] -> assert length == to_string(byte_size(response.resp_body))
    end
  end
end

# end of representation_boundary_test.exs
