# Project: Unfathomably media transport integrity
# File: reverse_proxy_integrity_test.exs
# Purpose: Check streamed representation lengths independently of body budgets.
# Responsibilities: EOF, excess bytes, range and encoded-body integrity.
# Does not contact remote origins or modify production media.

defmodule Pleroma.ReverseProxyIntegrityTest do
  use Pleroma.Web.ConnCase, async: false

  import Mox

  alias Pleroma.ReverseProxy
  alias Pleroma.ReverseProxy.ClientMock

  @moduletag capture_log: true
  setup :verify_on_exit!

  defp upstream(status, headers, chunks) do
    expect(ClientMock, :request, fn :get, _url, _headers, _body, _opts ->
      {:ok, status, [{"content-type", "application/octet-stream"} | headers], %{chunks: chunks}}
    end)

    stub(ClientMock, :stream_body, fn
      %{chunks: [chunk | rest]} -> {:ok, chunk, %{chunks: rest}}
      %{chunks: []} -> :done
    end)

    expect(ClientMock, :close, fn _ -> :ok end)
  end

  for status <- [200, 206] do
    test "rejects a short #{status} streamed representation", %{conn: conn} do
      upstream(unquote(status), [{"content-length", "6"}], ["abc"])

      error =
        assert_raise ReverseProxy.StreamError, fn ->
          ReverseProxy.call(conn, "/short-#{unquote(status)}")
        end

      assert error.reason == :content_length_mismatch
    end

    test "rejects bytes beyond the #{status} declared representation", %{conn: conn} do
      upstream(unquote(status), [{"content-length", "3"}], ["abcdef"])

      error =
        assert_raise ReverseProxy.StreamError, fn ->
          ReverseProxy.call(conn, "/long-#{unquote(status)}")
        end

      assert error.reason == :content_length_mismatch
    end
  end

  test "streams exactly the declared bytes across chunks", %{conn: conn} do
    upstream(200, [{"content-length", "6"}], ["abc", "def"])
    result = ReverseProxy.call(conn, "/exact-length")
    assert result.status == 200
    assert result.resp_body == "abcdef"
  end

  test "does not invent a length for unknown-length streams", %{conn: conn} do
    upstream(200, [], ["abc", "def"])
    assert ReverseProxy.call(conn, "/unknown-length").resp_body == "abcdef"
  end

  test "accepts a zero-length stream", %{conn: conn} do
    upstream(200, [{"content-length", "0"}], [])
    assert ReverseProxy.call(conn, "/empty-length").resp_body == ""
  end

  test "counts encoded representation bytes rather than decoded text", %{conn: conn} do
    body = :zlib.gzip("Transport integrity")

    upstream(
      200,
      [{"content-length", to_string(byte_size(body))}, {"content-encoding", "gzip"}],
      [body]
    )

    result = ReverseProxy.call(conn, "/encoded-length")
    assert result.resp_body == body
    assert Plug.Conn.get_resp_header(result, "content-encoding") == ["gzip"]
  end

  test "rejects a signed length instead of normalizing it", %{conn: conn} do
    upstream(200, [{"content-length", "+6"}], ["abcdef"])
    assert ReverseProxy.call(conn, "/signed-length").status == 502
  end

  test "rejects an empty prefetched response with a nonzero declared length", %{conn: conn} do
    upstream(200, [{"content-length", "6"}], [])

    error =
      assert_raise ReverseProxy.StreamError, fn ->
        ReverseProxy.call(conn, "/empty-prefetched-length", sniff_content_type: true)
      end

    assert error.reason == :content_length_mismatch
  end

  test "checks the prefetched chunk before writing excess bytes", %{conn: conn} do
    upstream(200, [{"content-length", "3"}], ["abcdef"])

    error =
      assert_raise ReverseProxy.StreamError, fn ->
        ReverseProxy.call(conn, "/overlong-prefetched-length", sniff_content_type: true)
      end

    assert error.reason == :content_length_mismatch
  end

  test "bounds length parsing before constructing a large integer", %{conn: conn} do
    upstream(200, [{"content-length", String.duplicate("9", 129)}], [])
    assert ReverseProxy.call(conn, "/oversized-length-field").status == 502
  end

  test "normalizes equivalent duplicate decimal lengths", %{conn: conn} do
    upstream(200, [{"content-length", "6"}, {"content-length", "006"}], ["abcdef"])
    assert ReverseProxy.call(conn, "/equivalent-lengths").resp_body == "abcdef"
  end
end

# end of reverse_proxy_integrity_test.exs
