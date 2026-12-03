# Unfathomably media playback regression tests
# File: reverse_proxy_range_test.exs
# Purpose: Exercise bounded progressive playback and response-scoped failures.
# Responsibilities: Keep range, metadata, byte limits, and cooldowns compatible.
# This file does not contact remote media or modify production configuration.

defmodule Pleroma.ReverseProxyRangeTest do
  use Pleroma.Web.ConnCase

  import Mox

  alias Pleroma.ReverseProxy
  alias Pleroma.ReverseProxy.ClientMock
  alias Plug.Conn

  @moduletag capture_log: true

  setup :verify_on_exit!

  setup do
    {:ok, url: "https://range.example/video/#{System.unique_integer([:positive])}.mp4"}
  end

  defp expect_range(url, expected_range, content_range, body \\ "data") do
    ClientMock
    |> expect(:request, fn :get, ^url, headers, _, _ ->
      assert {"range", expected_range} in headers

      {:ok, 206,
       [
         {"content-type", "video/mp4"},
         {"content-length", Integer.to_string(byte_size(body))},
         {"content-range", content_range}
       ], %{body: body}}
    end)
    |> expect(:stream_body, fn %{body: body} -> {:ok, body, :finished} end)
    |> expect(:stream_body, fn :finished -> :done end)
    |> expect(:close, fn %{body: ^body} -> :ok end)
  end

  test "bounds the initial open-ended playback request", %{conn: conn, url: url} do
    expect_range(url, "bytes=0-3", "bytes 0-3/100")

    response =
      conn
      |> Conn.put_req_header("range", "bytes=0-")
      |> ReverseProxy.call(url, max_body_length: 4)

    assert response.status == 206
    assert response.resp_body == "data"
    assert Conn.get_resp_header(response, "content-range") == ["bytes 0-3/100"]
  end

  test "bounds a seek without changing its starting position", %{conn: conn, url: url} do
    expect_range(url, "bytes=40-43", "bytes 40-43/100")

    assert conn
           |> Conn.put_req_header("range", "bytes=40-")
           |> ReverseProxy.call(url, max_body_length: 4)
           |> Map.fetch!(:status) == 206
  end

  test "bounds large closed and suffix ranges", %{conn: conn, url: url} do
    expect_range(url, "bytes=2-5", "bytes 2-5/100")
    expect_range(url, "bytes=-4", "bytes 96-99/100")

    assert ReverseProxy.call(Conn.put_req_header(conn, "range", "bytes=2-99"), url,
             max_body_length: 4
           ).status == 206

    assert ReverseProxy.call(Conn.put_req_header(recycle(conn), "range", "bytes=-80"), url,
             max_body_length: 4
           ).status == 206
  end

  test "does not expand a short range", %{conn: conn, url: url} do
    expect_range(url, "bytes=2-3", "bytes 2-3/100", "ok")

    assert ReverseProxy.call(Conn.put_req_header(conn, "range", "bytes=2-3"), url,
             max_body_length: 4
           ).resp_body == "ok"
  end

  test "leaves unlimited, multipart, and invalid range interpretation to the origin", %{
    conn: conn,
    url: url
  } do
    for {range, options} <- [
          {"bytes=4-", []},
          {"bytes=0-1,8-9", [max_body_length: 4]},
          {"bytes=9-2", [max_body_length: 4]},
          {"items=0-20", [max_body_length: 4]}
        ] do
      expect_range(url, range, "bytes 0-3/100")

      assert ReverseProxy.call(Conn.put_req_header(recycle(conn), "range", range), url, options).status ==
               206
    end
  end

  test "HEAD can describe a large video without downloading it", %{conn: conn, url: url} do
    expect(ClientMock, :request, fn :head, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "video/mp4"}, {"content-length", "138518503"}]}
    end)

    response = ReverseProxy.call(%{conn | method: "HEAD"}, url, max_body_length: 4)
    assert response.status == 200
    assert response.resp_body == ""
    assert Conn.get_resp_header(response, "content-length") == ["138518503"]
  end

  test "an oversized full request cannot poison a later bounded range", %{conn: conn, url: url} do
    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 200, [{"content-length", "100"}], :oversized}
    end)
    |> expect(:close, fn :oversized -> :ok end)

    assert ReverseProxy.call(conn, url, max_body_length: 4).status == 502
    assert {:ok, ttl} = Cachex.ttl(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url})
    assert is_integer(ttl) and ttl > 0 and ttl <= 60_000

    expect_range(url, "bytes=0-3", "bytes 0-3/100")

    assert ReverseProxy.call(Conn.put_req_header(recycle(conn), "range", "bytes=0-3"), url,
             max_body_length: 4
           ).status == 206
  end

  test "still rejects an origin ignoring Range, but permits a different range", %{
    conn: conn,
    url: url
  } do
    ClientMock
    |> expect(:request, fn :get, ^url, headers, _, _ ->
      assert {"range", "bytes=0-3"} in headers
      {:ok, 200, [{"content-length", "100"}], :oversized}
    end)
    |> expect(:close, fn :oversized -> :ok end)

    range_conn = Conn.put_req_header(conn, "range", "bytes=0-")
    assert ReverseProxy.call(range_conn, url, max_body_length: 4).status == 502
    assert ReverseProxy.call(range_conn, url, max_body_length: 4).status == 502

    expect_range(url, "bytes=0-1", "bytes 0-1/100", "ok")

    assert ReverseProxy.call(Conn.put_req_header(conn, "range", "bytes=0-1"), url,
             max_body_length: 4
           ).status == 206
  end

  test "a changed If-Range validator has its own failure context", %{conn: conn, url: url} do
    expect(ClientMock, :request, fn :get, ^url, headers, _, _ ->
      assert {"if-range", "\"old\""} in headers
      {:error, :closed}
    end)

    range_conn = Conn.put_req_header(conn, "range", "bytes=0-3")
    old_conn = Conn.put_req_header(range_conn, "if-range", "\"old\"")
    assert ReverseProxy.call(old_conn, url, max_body_length: 4).status == 502

    expect_range(url, "bytes=0-3", "bytes 0-3/100")
    fresh_conn = Conn.put_req_header(range_conn, "if-range", "\"new\"")
    assert ReverseProxy.call(fresh_conn, url, max_body_length: 4).status == 206
  end
end

# end of reverse_proxy_range_test.exs
