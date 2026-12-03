# Project: Unfathomably media proxy
# File: reverse_proxy_image_prefetch_test.exs
# Purpose: Keep incomplete small images out of committed HTTP responses.
# Covers bounded buffering, fallback, framing, and streaming compatibility.
# Does not contact remote media servers or exercise frontend image rendering.

defmodule Pleroma.ReverseProxyImagePrefetchTest do
  use Pleroma.Web.ConnCase

  import ExUnit.CaptureLog
  import Mox

  alias Pleroma.ReverseProxy
  alias Pleroma.ReverseProxy.ClientMock
  alias Plug.Conn

  @moduletag capture_log: true

  setup :verify_on_exit!

  defp image_request(url, headers \\ [{"content-type", "image/png"}], status \\ 200) do
    expect(ClientMock, :request, fn :get, ^url, _, _, _ ->
      {:ok, status, headers, :image_stream}
    end)

    expect(ClientMock, :close, fn :image_stream -> :ok end)
  end

  defp image_chunk(data) do
    expect(ClientMock, :stream_body, fn :image_stream ->
      {:ok, data, :image_stream}
    end)
  end

  defp image_done do
    expect(ClientMock, :stream_body, fn :image_stream -> :done end)
  end

  defp image_failure do
    expect(ClientMock, :stream_body, fn :image_stream -> {:error, :recv_chunk_timeout} end)
  end

  defp assert_placeholder(conn) do
    assert conn.status == 200
    assert conn.state == :sent
    assert conn.halted
    assert Conn.get_resp_header(conn, "content-type") == ["image/svg+xml"]
    assert Conn.get_resp_header(conn, "cache-control") == ["private, no-store"]
    assert Conn.get_resp_header(conn, "etag") == []
    assert conn.resp_body =~ "<svg"
  end

  test "a first-body timeout uses the image fallback and keeps failure diagnostics", %{conn: conn} do
    url = "https://prefetch.example/first-timeout.png"
    image_request(url, [{"content-type", "image/png"}, {"content-length", "100"}])
    image_failure()

    log =
      capture_log(fn ->
        conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
        assert_placeholder(conn)
      end)

    assert log =~ "failed before streaming: :recv_chunk_timeout"

    assert {:ok, %{status: 504}} =
             Cachex.get(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url})
  end

  test "a timeout after partial bytes never commits the partial image or its cache headers", %{
    conn: conn
  } do
    url = "https://prefetch.example/partial-timeout.png"
    image_request(url, [{"content-type", "image/png"}, {"etag", "incomplete"}])
    image_chunk("partial")
    image_failure()

    conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
    assert_placeholder(conn)
    refute conn.resp_body == "partial"
  end

  test "a truncated advertised body uses the fallback even when the client reports EOF", %{
    conn: conn
  } do
    url = "https://prefetch.example/truncated.png"
    image_request(url, [{"content-type", "image/png"}, {"content-length", "10"}])
    image_chunk("short")
    image_done()

    assert_placeholder(ReverseProxy.call(conn, url, image_fallback_on_failure: true))
  end

  test "a body longer than its advertised length is not silently accepted", %{conn: conn} do
    url = "https://prefetch.example/mismatched.png"
    image_request(url, [{"content-type", "image/png"}, {"content-length", "1"}])
    image_chunk("too long")
    image_done()

    assert_placeholder(ReverseProxy.call(conn, url, image_fallback_on_failure: true))
  end

  test "a complete small image retains its body and successful response headers", %{conn: conn} do
    url = "https://prefetch.example/complete.png"

    image_request(url, [
      {"content-type", "image/png"},
      {"content-length", "6"},
      {"etag", "complete"}
    ])

    image_chunk("abc")
    image_chunk("def")
    image_done()

    conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
    assert conn.state == :sent
    assert conn.status == 200
    assert conn.resp_body == "abcdef"
    assert Conn.get_resp_header(conn, "content-type") == ["image/png"]
    assert Conn.get_resp_header(conn, "etag") == ["complete"]
  end

  test "a binary/octet-stream image is served with its detected image type", %{conn: conn} do
    url = "https://prefetch.example/octet-stream.png"

    png =
      Base.decode64!(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/gz0AAAAASUVORK5CYII="
      )

    image_request(url, [
      {"content-type", "binary/octet-stream"},
      {"content-length", Integer.to_string(byte_size(png))}
    ])

    image_chunk(png)
    image_done()

    conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true, sniff_content_type: true)
    assert conn.status == 200
    assert conn.resp_body == png
    assert Conn.get_resp_header(conn, "content-type") == ["image/png"]
  end

  test "an image without content length is completed without retaining empty chunks", %{
    conn: conn
  } do
    url = "https://prefetch.example/unknown-length.png"
    image_request(url)
    image_chunk("")
    image_chunk("abc")
    image_chunk("")
    image_chunk("def")
    image_done()

    conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
    assert conn.state == :sent
    assert conn.resp_body == "abcdef"
  end

  test "an image larger than the prefetch budget resumes streaming without dropping bytes", %{
    conn: conn
  } do
    url = "https://prefetch.example/large.png"
    prefix = String.duplicate("a", 64 * 1024)
    image_request(url)
    image_chunk(prefix)
    image_chunk("b")
    image_chunk("tail")
    image_done()

    conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
    assert conn.state == :chunked
    assert conn.resp_body == prefix <> "btail"
  end

  test "the configured body limit applies before a buffered image is sent", %{conn: conn} do
    url = "https://prefetch.example/limited.png"
    image_request(url)
    image_chunk("12345")

    assert_placeholder(
      ReverseProxy.call(conn, url, image_fallback_on_failure: true, max_body_length: 4)
    )
  end

  test "image buffering remains opt-in", %{conn: conn} do
    url = "https://prefetch.example/no-fallback.png"
    image_request(url)
    image_failure()

    assert_raise ReverseProxy.StreamError, fn ->
      ReverseProxy.call(conn, url)
    end
  end

  test "partial range responses keep the streaming contract", %{conn: conn} do
    url = "https://prefetch.example/range.png"
    image_request(url, [{"content-type", "image/png"}, {"content-range", "bytes 0-2/10"}], 206)
    image_chunk("abc")
    image_done()

    conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
    assert conn.state == :chunked
    assert conn.status == 206
    assert conn.resp_body == "abc"
    assert Conn.get_resp_header(conn, "content-range") == ["bytes 0-2/10"]
  end

  test "HEAD responses do not start reading an image body", %{conn: conn} do
    url = "https://prefetch.example/head.png"

    expect(ClientMock, :request, fn :head, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "image/png"}, {"content-length", "100"}]}
    end)

    conn = ReverseProxy.call(%{conn | method: "HEAD"}, url, image_fallback_on_failure: true)
    assert conn.status == 200
    assert conn.resp_body == ""
  end

  test "a later large-image failure still aborts rather than inventing successful media", %{
    conn: conn
  } do
    url = "https://prefetch.example/late-failure.png"
    image_request(url)
    image_chunk(String.duplicate("a", 64 * 1024 + 1))
    image_failure()

    assert_raise ReverseProxy.StreamError, fn ->
      ReverseProxy.call(conn, url, image_fallback_on_failure: true)
    end
  end
end

# end of reverse_proxy_image_prefetch_test.exs
