# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably media proxy
# File: reverse_proxy_test.exs
# Purpose: Verify media proxy responses, limits and stream ownership.
# Responsibilities: Cover upstream errors, body constraints and client release.
# Does not exercise production origins or manage live media storage.

defmodule Pleroma.ReverseProxyTest do
  use Pleroma.Web.ConnCase

  @moduletag capture_log: true

  import ExUnit.CaptureLog
  import Mox

  alias Pleroma.ReverseProxy
  alias Pleroma.ReverseProxy.ClientMock
  alias Plug.Conn

  setup_all do
    {:ok, _} = Registry.start_link(keys: :unique, name: ClientMock)
    :ok
  end

  setup :verify_on_exit!

  defp request_mock(invokes) do
    ClientMock
    |> expect(:request, fn :get, url, headers, _body, _opts ->
      Registry.register(ClientMock, url, 0)
      body = headers |> Enum.into(%{}) |> Jason.encode!()

      {:ok, 200,
       [
         {"content-type", "application/json"},
         {"content-length", byte_size(body) |> to_string()}
       ], %{url: url, body: body}}
    end)
    |> expect(:stream_body, invokes, fn %{url: url, body: body} = client ->
      case Registry.lookup(ClientMock, url) do
        [{_, 0}] ->
          Registry.update_value(ClientMock, url, &(&1 + 1))
          {:ok, body, client}

        [{_, 1}] ->
          Registry.unregister(ClientMock, url)
          :done
      end
    end)
    |> expect(:close, fn _ -> :ok end)
  end

  describe "reverse proxy" do
    test "do not track successful request", %{conn: conn} do
      request_mock(2)
      url = "/success"

      conn = ReverseProxy.call(conn, url)

      assert conn.status == 200
      assert Cachex.get(:failed_proxy_url_cache, url) == {:ok, nil}
    end

    test "streams a successful transformed representation", %{conn: conn} do
      url = "/transformed.png"
      body = "transformed"

      ClientMock
      |> expect(:request, fn :get, ^url, _, _, _ ->
        {:ok, 203, [{"content-type", "image/png"}, {"content-length", "11"}], :before}
      end)
      |> expect(:stream_body, fn :before -> {:ok, body, :after} end)
      |> expect(:stream_body, fn :after -> :done end)
      |> expect(:close, fn :after -> :ok end)

      conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
      assert conn.status == 203
      assert conn.resp_body == body
      assert get_resp_header(conn, "content-type") == ["image/png"]

      assert Cachex.get(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url}) ==
               {:ok, nil}
    end

    test "does not stream a successful HTML challenge to an image element", %{conn: conn} do
      url = "/challenge.png"

      ClientMock
      |> expect(:request, fn :get, ^url, _, _, _ ->
        {:ok, 203, [{"content-type", "text/html; charset=utf-8"}], :upstream}
      end)
      |> expect(:close, fn :upstream -> :ok end)

      conn = ReverseProxy.call(conn, url, image_fallback_on_failure: true)
      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["image/svg+xml"]
      assert conn.resp_body =~ "<svg"
    end
  end

  test "use Pleroma's user agent in the request; don't pass the client's", %{conn: conn} do
    request_mock(2)

    conn =
      conn
      |> Plug.Conn.put_req_header("user-agent", "fake/1.0")
      |> ReverseProxy.call("/user-agent")

    assert json_response(conn, 200) == %{"user-agent" => Pleroma.Application.user_agent()}
  end

  test "closed connection", %{conn: conn} do
    ClientMock
    |> expect(:request, fn :get, "/closed", _, _, _ -> {:ok, 200, [], %{}} end)
    |> expect(:stream_body, fn _ -> {:error, :closed} end)
    |> expect(:close, fn _ -> :ok end)

    assert_raise ReverseProxy.StreamError, fn ->
      ReverseProxy.call(conn, "/closed")
    end
  end

  test "request connection close is not logged as an application error", %{conn: conn} do
    url = "/request-closed"

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:error, :closed} end)

    log =
      capture_log([level: :debug], fn ->
        conn = ReverseProxy.call(conn, url)

        assert conn.status == 502
        assert conn.halted
      end)

    assert log =~
             "[debug] Elixir.Pleroma.ReverseProxy: request to \"/request-closed\" failed: :closed"

    refute log =~ "[error]"

    assert Cachex.get(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url}) ==
             {:ok, %{status: 502, body: "Upstream request failed"}}

    cached_conn = ReverseProxy.call(recycle(conn), url)
    assert cached_conn.status == 502
    assert cached_conn.resp_body == "Upstream request failed"
  end

  test "a failed HEAD probe does not suppress a later GET", %{conn: conn} do
    url = "/method-scoped-failure"

    ClientMock
    |> expect(:request, fn :head, ^url, _, _, _ -> {:error, :closed} end)

    head_conn = ReverseProxy.call(%{conn | method: "HEAD"}, url)
    assert head_conn.status == 502

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 200, [], %{url: url, body: "ok"}} end)
    |> expect(:stream_body, fn %{body: "ok"} = client -> {:ok, "ok", %{client | body: ""}} end)
    |> expect(:stream_body, fn %{body: ""} -> :done end)
    |> expect(:close, fn _ -> :ok end)

    get_conn = ReverseProxy.call(recycle(conn), url)
    assert get_conn.status == 200
    assert get_conn.resp_body == "ok"
  end

  test "an old URL-only failure entry does not suppress a request", %{conn: conn} do
    url = "/legacy-url-only-failure"

    Cachex.put(:failed_proxy_url_cache, url, true, expire: :timer.seconds(60))
    on_exit(fn -> Cachex.del(:failed_proxy_url_cache, url) end)

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 200, [], %{url: url, body: "ok"}} end)
    |> expect(:stream_body, fn %{body: "ok"} = client -> {:ok, "ok", %{client | body: ""}} end)
    |> expect(:stream_body, fn %{body: ""} -> :done end)
    |> expect(:close, fn _ -> :ok end)

    get_conn = ReverseProxy.call(conn, url)
    assert get_conn.status == 200
    assert get_conn.resp_body == "ok"
  end

  test "uses the image fallback for an animated PNG during an origin cooldown", %{conn: conn} do
    url = "https://media-apng.example/posts/animation.apng"
    cooldown_key = {:media_origin_throttle, {"https", "media-apng.example", 443}}

    Cachex.put(
      :failed_proxy_url_cache,
      cooldown_key,
      %{retry_at: System.system_time(:second) + 60},
      expire: :timer.seconds(60)
    )

    on_exit(fn -> Cachex.del(:failed_proxy_url_cache, cooldown_key) end)

    conn = ReverseProxy.media_call(conn, url, image_fallback_on_failure: true)

    assert conn.status == 200
    assert Conn.get_resp_header(conn, "content-type") == ["image/svg+xml"]

    assert Conn.get_resp_header(conn, "content-disposition") ==
             ["inline; filename=\"remote-media-unavailable.svg\""]

    assert Conn.get_resp_header(conn, "retry-after") != []
    assert conn.resp_body =~ "<svg"
  end

  test "media retry follows the origin deadline for the first refused URL", %{conn: conn} do
    url = "https://media-retry.example/clip.webm"
    other_url = "https://media-retry.example/other.webm"
    origin_key = {:media_origin_throttle, {"https", "media-retry.example", 443}}
    url_key = {:failed_proxy_request, "GET", url}

    on_exit(fn ->
      Cachex.del(:failed_proxy_url_cache, origin_key)
      Cachex.del(:failed_proxy_url_cache, url_key)
    end)

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 429, [{"retry-after", "5"}], :refusal}
    end)
    |> expect(:close, fn :refusal -> :ok end)

    refused = ReverseProxy.media_call(conn, url)
    held = ReverseProxy.media_call(recycle(conn), other_url)
    assert refused.status == 429
    assert held.status == 429
    assert Conn.get_resp_header(refused, "retry-after") == ["5"]
    assert [retry_after] = Conn.get_resp_header(held, "retry-after")
    assert String.to_integer(retry_after) in 1..5

    # Expire the origin gate without a clock-dependent sleep. The old URL
    # entry outlived this gate and prevented the same media from recovering.
    Cachex.del(:failed_proxy_url_cache, origin_key)

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 204, []} end)

    assert ReverseProxy.media_call(recycle(conn), url).status == 204
  end

  test "reuses a peer gateway failure only for the matching media request", %{conn: conn} do
    url = "https://media-peer-gateway.example/clip.webm"
    other_url = "https://media-peer-gateway.example/other.webm"
    key = {:failed_proxy_request, "GET", url}
    on_exit(fn -> Cachex.del(:failed_proxy_url_cache, key) end)

    deadline = System.system_time(:millisecond) + :timer.seconds(60)
    assert {:ok, {:ok, true}} = ReverseProxy.store_bad_gateway(key, deadline)

    held = ReverseProxy.media_call(conn, url)
    assert held.status == 502
    assert held.resp_body == "Request failed: Bad Gateway"

    ClientMock
    |> expect(:request, fn :get, ^other_url, _, _, _ -> {:ok, 204, []} end)
    |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 204, []} end)

    assert ReverseProxy.media_call(recycle(conn), other_url).status == 204
    assert {:ok, true} = Cachex.expire(:failed_proxy_url_cache, key, -1)
    assert ReverseProxy.media_call(recycle(conn), url).status == 204
  end

  test "a later refusal with a shorter deadline does not reopen the media origin", %{conn: conn} do
    first_url = "https://media-overlap.example/first.webm"
    second_url = "https://media-overlap.example/second.webm"
    next_url = "https://media-overlap.example/next.webm"
    origin_key = {:media_origin_throttle, {"https", "media-overlap.example", 443}}
    second_key = {:failed_proxy_request, "GET", second_url}

    on_exit(fn ->
      Cachex.del(:failed_proxy_url_cache, origin_key)
      Cachex.del(:failed_proxy_url_cache, second_key)
    end)

    ClientMock
    |> expect(:request, fn :get, ^first_url, _, _, _ ->
      {:ok, 429, [{"retry-after", "90"}], :first_refusal}
    end)
    |> expect(:request, fn :get, ^second_url, _, _, _ ->
      {:ok, 429, [{"retry-after", "4"}], :second_refusal}
    end)
    |> expect(:close, 2, fn _ -> :ok end)

    assert ReverseProxy.media_call(conn, first_url).status == 429

    # call/3 starts upstream work without the media admission check. Use it
    # to deliver a second refusal after the first deadline was already stored.
    assert ReverseProxy.call(recycle(conn), second_url).status == 429

    held = ReverseProxy.media_call(recycle(conn), next_url)
    assert held.status == 429
    assert [deadline] = Conn.get_resp_header(held, "retry-after")
    assert String.to_integer(deadline) in 80..90
  end

  test "uses the image fallback when an opaque media path has an image query name", %{
    conn: conn
  } do
    url = "https://media.example/files/opaque?name=preview.png"

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:error, :timeout} end)

    conn =
      ReverseProxy.media_call(conn, url,
        attachment_name: "opaque",
        image_fallback_on_failure: true
      )

    assert conn.status == 200
    assert Conn.get_resp_header(conn, "content-type") == ["image/svg+xml"]
    assert conn.resp_body =~ "<svg"
  end

  test "uses the image fallback for an extensionless image request", %{conn: conn} do
    url = "https://media.example/files/opaque"

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:error, :timeout} end)

    conn =
      conn
      |> Conn.put_req_header("accept", "image/avif,image/webp,image/*,*/*;q=0.8")
      |> ReverseProxy.media_call(url,
        attachment_name: "opaque",
        image_fallback_on_failure: true
      )

    assert conn.status == 200
    assert Conn.get_resp_header(conn, "content-type") == ["image/svg+xml"]
    assert conn.resp_body =~ "<svg"
  end

  test "preserves an extensionless failure for a non-image request", %{conn: conn} do
    url = "https://media.example/files/opaque"

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:error, :timeout} end)

    conn =
      conn
      |> Conn.put_req_header("accept", "application/json")
      |> ReverseProxy.media_call(url,
        attachment_name: "opaque",
        image_fallback_on_failure: true
      )

    assert conn.status == 504
  end

  test "closes a fully prefetched image response", %{conn: conn} do
    url = "https://media.example/files/preview.png"
    client = %{id: make_ref()}

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "image/png"}, {"content-length", "5"}], client}
    end)
    |> expect(:stream_body, fn ^client -> {:ok, "image", client} end)
    |> expect(:stream_body, fn ^client -> :done end)
    |> expect(:close, fn ^client -> :ok end)

    conn = ReverseProxy.media_call(conn, url, image_fallback_on_failure: true)

    assert conn.status == 200
    assert conn.resp_body == "image"
  end

  test "uses the image fallback when a known-size GIF fails beyond the small buffer", %{
    conn: conn
  } do
    url = "https://media.example/files/interrupted.gif"
    partial = :binary.copy(<<0>>, 128 * 1024)
    stream_error = {:closed, {:error, {:connection_error, :stream_closed, "late HEADERS"}}}

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "image/gif"}, {"content-length", "1701116"}], :gif}
    end)
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "image/gif"}, {"content-length", "1701116"}], :retry}
    end)
    |> expect(:stream_body, fn :gif -> {:ok, partial, :gif} end)
    |> expect(:stream_body, fn :gif -> {:error, stream_error} end)
    |> expect(:stream_body, fn :retry -> {:error, stream_error} end)
    |> expect(:close, fn :gif -> :ok end)
    |> expect(:close, fn :retry -> :ok end)

    assert capture_log(fn ->
             response = ReverseProxy.media_call(conn, url, image_fallback_on_failure: true)
             assert response.status == 200
             assert response.state == :sent
             assert Conn.get_resp_header(response, "content-type") == ["image/svg+xml"]
             assert response.resp_body =~ "<svg"
           end) =~ "failed before streaming"
  end

  test "uses the image fallback when a binary-labeled PNG fails beyond the small buffer", %{
    conn: conn
  } do
    url = "https://media.example/files/interrupted.png"
    prefix = File.read!("test/fixtures/image.png") |> binary_part(0, 70 * 1024)
    stream_error = {:closed, {:error, {:connection_error, :stream_closed, "late HEADERS"}}}

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "application/octet-stream"}, {"content-length", "85745"}],
       :png}
    end)
    |> expect(:request, fn :get, ^url, _, _, _ -> {:error, :timeout} end)
    |> expect(:stream_body, fn :png -> {:ok, prefix, :png} end)
    |> expect(:stream_body, fn :png -> {:error, stream_error} end)
    |> expect(:close, fn :png -> :ok end)

    assert capture_log(fn ->
             response =
               ReverseProxy.media_call(conn, url,
                 image_fallback_on_failure: true,
                 sniff_content_type: true
               )

             assert response.status == 200
             assert response.state == :sent
             assert Conn.get_resp_header(response, "content-type") == ["image/svg+xml"]
             assert response.resp_body =~ "<svg"
           end) =~ "failed before streaming"
  end

  test "retries a retired image stream before committing headers", %{conn: conn} do
    url = "https://media.example/files/retired-stream.png"
    body = File.read!("test/fixtures/image.png")
    prefix = binary_part(body, 0, 70 * 1024)

    headers = [
      {"content-type", "application/octet-stream"},
      {"content-length", to_string(byte_size(body))}
    ]

    stream_error = {:closed, {:error, {:connection_error, :stream_closed, "late HEADERS"}}}
    caller = self()

    ClientMock
    |> expect(:request, fn :get, ^url, request_headers, "", opts ->
      assert {"accept", "image/png"} in request_headers
      assert opts[:pool] == :media
      {:ok, 200, headers, :retired}
    end)
    |> expect(:request, fn :get, ^url, request_headers, "", opts ->
      assert {"accept", "image/png"} in request_headers
      assert opts[:pool] == :media
      send(caller, {:recovered_in, self()})
      {:ok, 200, headers, :replacement}
    end)
    |> expect(:stream_body, fn :retired -> {:ok, prefix, :retired} end)
    |> expect(:stream_body, fn :retired -> {:error, stream_error} end)
    |> expect(:stream_body, fn :replacement -> {:ok, body, :replacement} end)
    |> expect(:stream_body, fn :replacement -> :done end)
    |> expect(:close, fn :retired -> :ok end)
    |> expect(:close, fn :replacement -> :ok end)

    log =
      capture_log(fn ->
        response =
          conn
          |> Conn.put_req_header("accept", "image/png")
          |> ReverseProxy.media_call(url,
            image_fallback_on_failure: true,
            sniff_content_type: true
          )

        assert response.status == 200
        assert response.state == :sent
        assert Conn.get_resp_header(response, "content-type") == ["image/png"]
        assert response.resp_body == body
      end)

    assert_received {:recovered_in, owner}
    refute owner == caller
    refute log =~ "failed before streaming"
  end

  test "does not replace a failed image with a zero-length retry response", %{conn: conn} do
    url = "https://media.example/files/empty-retry.png"
    stream_error = {:closed, {:error, {:connection_error, :stream_closed, "late HEADERS"}}}

    ClientMock
    |> expect(:request, fn :get, ^url, _, "", _ ->
      {:ok, 200, [{"content-type", "image/png"}, {"content-length", "5"}], :retired}
    end)
    |> expect(:request, fn :get, ^url, _, "", _ ->
      {:ok, 200, [{"content-type", "image/png"}, {"content-length", "0"}], :empty}
    end)
    |> expect(:stream_body, fn :retired -> {:error, stream_error} end)
    |> expect(:close, fn :retired -> :ok end)
    |> expect(:close, fn :empty -> :ok end)

    assert capture_log(fn ->
             response = ReverseProxy.media_call(conn, url, image_fallback_on_failure: true)

             assert response.status == 200
             assert Conn.get_resp_header(response, "content-type") == ["image/svg+xml"]
             assert response.resp_body =~ "<svg"
           end) =~ "failed before streaming"
  end

  test "sends a complete binary-labeled PNG with its detected media type", %{conn: conn} do
    url = "https://media.example/files/complete-binary.png"
    body = File.read!("test/fixtures/image.png")

    headers = [
      {"content-type", "application/octet-stream"},
      {"content-length", to_string(byte_size(body))}
    ]

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 200, headers, :png} end)
    |> expect(:stream_body, fn :png -> {:ok, body, :png} end)
    |> expect(:stream_body, fn :png -> :done end)
    |> expect(:close, fn :png -> :ok end)

    response =
      ReverseProxy.media_call(conn, url,
        image_fallback_on_failure: true,
        sniff_content_type: true
      )

    assert response.state == :sent
    assert Conn.get_resp_header(response, "content-type") == ["image/png"]
    assert response.resp_body == body
  end

  test "streams a generic binary with a misleading image name", %{conn: conn} do
    url = "https://media.example/files/non-image.png"
    body = :binary.copy(<<0>>, 80 * 1024)

    headers = [
      {"content-type", "application/octet-stream"},
      {"content-length", to_string(byte_size(body))}
    ]

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 200, headers, :binary} end)
    |> expect(:stream_body, fn :binary -> {:ok, body, :binary} end)
    |> expect(:stream_body, fn :binary -> :done end)
    |> expect(:close, fn :binary -> :ok end)

    response =
      ReverseProxy.media_call(conn, url,
        image_fallback_on_failure: true,
        sniff_content_type: true
      )

    assert response.state == :chunked
    assert Conn.get_resp_header(response, "content-type") == ["application/octet-stream"]
    assert response.resp_body == body
  end

  test "sends the complete buffered representation once its declared length is verified", %{
    conn: conn
  } do
    url = "https://media.example/files/complete.gif"
    body = :binary.copy(<<0>>, 128 * 1024)

    ClientMock
    |> expect(:request, fn :get, ^url, _, _, _ ->
      {:ok, 200, [{"content-type", "image/gif"}, {"content-length", "131072"}], :gif}
    end)
    |> expect(:stream_body, fn :gif -> {:ok, body, :gif} end)
    |> expect(:stream_body, fn :gif -> :done end)
    |> expect(:close, fn :gif -> :ok end)

    response = ReverseProxy.media_call(conn, url, image_fallback_on_failure: true)
    assert response.state == :sent
    assert response.resp_body == body
  end

  test "streams normally when the complete image buffers are occupied", %{conn: conn} do
    url = "https://media.example/files/no-buffer.gif"
    body = :binary.copy(<<0>>, 128 * 1024)
    parent = self()

    holder =
      Task.async(fn ->
        locks = for number <- 1..4, do: {{ReverseProxy, :complete_image, number}, self()}
        assert Enum.all?(locks, &:global.set_lock(&1, [node()], 0))
        send(parent, :buffers_occupied)

        try do
          receive do
            :release_buffers -> :ok
          end
        after
          Enum.each(locks, &:global.del_lock(&1, [node()]))
        end
      end)

    try do
      assert_receive :buffers_occupied

      ClientMock
      |> expect(:request, fn :get, ^url, _, _, _ ->
        {:ok, 200, [{"content-type", "image/gif"}, {"content-length", "131072"}], :gif}
      end)
      |> expect(:stream_body, fn :gif -> {:ok, body, :gif} end)
      |> expect(:stream_body, fn :gif -> :done end)
      |> expect(:close, fn :gif -> :ok end)

      response = ReverseProxy.media_call(conn, url, image_fallback_on_failure: true)
      assert response.state == :chunked
      assert response.resp_body == body
    after
      send(holder.pid, :release_buffers)
      Task.await(holder)
    end
  end

  defp stream_mock(invokes) do
    ClientMock
    |> expect(:request, fn :get, "/stream-bytes/" <> length, _, _, _ ->
      Registry.register(ClientMock, "/stream-bytes/" <> length, 0)

      {:ok, 200, [{"content-type", "application/octet-stream"}],
       %{url: "/stream-bytes/" <> length}}
    end)
    |> expect(:stream_body, invokes, fn %{url: "/stream-bytes/" <> length} = client ->
      max = String.to_integer(length)

      case Registry.lookup(ClientMock, "/stream-bytes/" <> length) do
        [{_, current}] when current < max ->
          Registry.update_value(
            ClientMock,
            "/stream-bytes/" <> length,
            &(&1 + 10)
          )

          {:ok, "0123456789", client}

        [{_, ^max}] ->
          Registry.unregister(ClientMock, "/stream-bytes/" <> length)
          :done
      end
    end)

    expect(ClientMock, :close, fn _ -> :ok end)
  end

  describe "max_body" do
    test "length returns error if content-length more than option", %{conn: conn} do
      request_mock(0)

      log =
        capture_log([level: :debug], fn ->
          ReverseProxy.call(conn, "/huge-file", max_body_length: 4)
        end)

      assert log =~
               "[debug] Elixir.Pleroma.ReverseProxy: request to \"/huge-file\" failed: :body_too_large"

      refute log =~ "[error]"

      assert {:ok, %{status: 502, body: "Upstream request failed"}} ==
               Cachex.get(
                 :failed_proxy_url_cache,
                 {:failed_proxy_request, "GET", "/huge-file"}
               )

      assert capture_log(fn ->
               ReverseProxy.call(conn, "/huge-file", max_body_length: 4)
             end) == ""
    end

    test "max_body_length returns error if streaming body more than that option", %{conn: conn} do
      stream_mock(4)

      log =
        capture_log(fn ->
          assert_raise ReverseProxy.StreamError, fn ->
            ReverseProxy.call(conn, "/stream-bytes/50", max_body_length: 30)
          end
        end)

      assert log =~
               "Elixir.Pleroma.ReverseProxy request to /stream-bytes/50 failed while reading/chunking: :body_too_large"
    end
  end

  describe "max_read_duration" do
    test "stops requesting chunks after the configured read budget", %{conn: conn} do
      url = "/slow-stream"

      ClientMock
      |> expect(:request, fn :get, ^url, _, _, _ -> {:ok, 200, [], %{url: url}} end)
      |> expect(:stream_body, 1, fn client ->
        Process.sleep(20)
        {:ok, "chunk", client}
      end)
      |> expect(:close, fn _ -> :ok end)

      log =
        capture_log(fn ->
          assert_raise ReverseProxy.StreamError, fn ->
            ReverseProxy.call(conn, url, max_read_duration: 1)
          end
        end)

      assert log =~ "read_duration_exceeded"
    end
  end

  describe "HEAD requests" do
    test "common", %{conn: conn} do
      ClientMock
      |> expect(:request, fn :head, "/head", _, _, _ ->
        {:ok, 200, [{"content-type", "text/html; charset=utf-8"}]}
      end)

      conn = ReverseProxy.call(Map.put(conn, :method, "HEAD"), "/head")
      assert html_response(conn, 200) == ""
    end

    test "closes a client when the HEAD response includes a reference", %{conn: conn} do
      url = "/head-with-reference"
      client = %{url: url}

      ClientMock
      |> expect(:request, fn :head, ^url, _, _, _ -> {:ok, 200, [], client} end)
      |> expect(:close, fn ^client -> :ok end)

      conn = ReverseProxy.call(%{conn | method: "HEAD"}, url)

      assert conn.status == 200
      assert conn.resp_body == ""
    end
  end

  defp error_mock(status) when is_integer(status) do
    ClientMock
    |> expect(:request, fn :get, "/status/" <> _, _, _, _ ->
      {:ok, status, [], %{}}
    end)
    |> expect(:close, fn %{} -> :ok end)
  end

  describe "returns error on" do
    test "500", %{conn: conn} do
      error_mock(500)
      url = "/status/500"

      assert capture_log(fn -> ReverseProxy.call(conn, url) end) =~
               "[warning] Elixir.Pleroma.ReverseProxy: request to \"/status/500\" failed with HTTP status 500"

      assert Cachex.get(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url}) ==
               {:ok, %{status: 500, body: "Request failed: Internal Server Error"}}

      {:ok, ttl} =
        Cachex.ttl(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url})

      assert ttl <= 60_000
    end

    test "400", %{conn: conn} do
      error_mock(400)
      url = "/status/400"

      assert capture_log(fn -> ReverseProxy.call(conn, url) end) =~
               "[warning] Elixir.Pleroma.ReverseProxy: request to \"/status/400\" failed with HTTP status 400"

      assert Cachex.get(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url}) ==
               {:ok, %{status: 400, body: "Request failed: Bad Request"}}

      assert {:ok, ttl} =
               Cachex.ttl(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url})

      assert is_integer(ttl) and ttl > 0 and ttl <= 60_000
    end

    test "403", %{conn: conn} do
      error_mock(403)
      url = "/status/403"

      log =
        capture_log([level: :debug], fn ->
          ReverseProxy.call(conn, url, failed_request_ttl: :timer.seconds(120))
        end)

      assert log =~
               "[debug] Elixir.Pleroma.ReverseProxy: request to \"/status/403\" failed with HTTP status 403"

      refute log =~ "[error]"

      {:ok, ttl} =
        Cachex.ttl(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url})

      assert ttl > 100_000
    end

    test "204 completes without a body or a failure cache entry", %{conn: conn} do
      url = "/status/204"

      ClientMock
      |> expect(:request, fn :get, _url, _, _, _ -> {:ok, 204, [], %{}} end)
      |> expect(:close, fn %{} -> :ok end)

      conn = ReverseProxy.call(conn, url)
      assert conn.status == 204
      assert conn.resp_body == ""
      assert conn.state == :sent
      assert conn.halted

      assert Cachex.get(:failed_proxy_url_cache, {:failed_proxy_request, "GET", url}) ==
               {:ok, nil}
    end
  end

  test "304 preserves validators without reading a representation body", %{conn: conn} do
    headers = [{"etag", "\"cached\""}, {"content-length", "10000000"}]

    ClientMock
    |> expect(:request, fn :get, "/not-modified", _, _, _ -> {:ok, 304, headers, %{}} end)
    |> expect(:close, fn %{} -> :ok end)

    conn = ReverseProxy.call(conn, "/not-modified", max_body_length: 1, sniff_content_type: true)
    assert conn.status == 304
    assert conn.resp_body == ""
    assert conn.state == :sent
    assert Conn.get_resp_header(conn, "etag") == ["\"cached\""]
    assert Conn.get_resp_header(conn, "content-length") == []
    assert Conn.get_resp_header(conn, "transfer-encoding") == []
  end

  test "HEAD 204 removes forbidden length metadata", %{conn: conn} do
    ClientMock
    |> expect(:request, fn :head, "/empty-head", _, _, _ ->
      {:ok, 204, [{"content-length", "1234"}]}
    end)

    conn = ReverseProxy.call(%{conn | method: "HEAD"}, "/empty-head")
    assert conn.status == 204
    assert conn.resp_body == ""
    assert conn.state == :sent
    assert Conn.get_resp_header(conn, "content-length") == []
  end

  test "old cached bodyless failures cannot emit an error body", %{conn: conn} do
    url = "/old-empty-response"
    key = {:failed_proxy_request, "GET", url}
    Cachex.put(:failed_proxy_url_cache, key, %{status: 204, body: "Request failed: No Content"})
    on_exit(fn -> Cachex.del(:failed_proxy_url_cache, key) end)

    conn = ReverseProxy.call(conn, url)
    assert conn.status == 204
    assert conn.resp_body == ""
    assert conn.halted
  end

  test "streaming", %{conn: conn} do
    stream_mock(21)
    conn = ReverseProxy.call(conn, "/stream-bytes/200")
    assert conn.state == :chunked
    assert byte_size(conn.resp_body) == 200
    assert Conn.get_resp_header(conn, "content-type") == ["application/octet-stream"]
  end

  defp headers_mock(_) do
    ClientMock
    |> expect(:request, fn :get, "/headers", headers, _, _ ->
      Registry.register(ClientMock, "/headers", 0)
      {:ok, 200, [{"content-type", "application/json"}], %{url: "/headers", headers: headers}}
    end)
    |> expect(:stream_body, 2, fn %{url: url, headers: headers} = client ->
      case Registry.lookup(ClientMock, url) do
        [{_, 0}] ->
          Registry.update_value(ClientMock, url, &(&1 + 1))
          headers = for {k, v} <- headers, into: %{}, do: {String.capitalize(k), v}
          {:ok, Jason.encode!(%{headers: headers}), client}

        [{_, 1}] ->
          Registry.unregister(ClientMock, url)
          :done
      end
    end)
    |> expect(:close, fn _ -> :ok end)

    :ok
  end

  describe "keep request headers" do
    setup [:headers_mock]

    test "header passes", %{conn: conn} do
      conn =
        Conn.put_req_header(
          conn,
          "accept",
          "text/html"
        )
        |> ReverseProxy.call("/headers")

      %{"headers" => headers} = json_response(conn, 200)
      assert headers["Accept"] == "text/html"
    end

    test "header is filtered", %{conn: conn} do
      conn =
        Conn.put_req_header(
          conn,
          "accept-language",
          "en-US"
        )
        |> ReverseProxy.call("/headers")

      %{"headers" => headers} = json_response(conn, 200)
      refute headers["Accept-Language"]
    end
  end

  test "returns 400 on non GET, HEAD requests", %{conn: conn} do
    conn = ReverseProxy.call(Map.put(conn, :method, "POST"), "/ip")
    assert conn.status == 400
  end

  describe "cache resp headers" do
    test "add cache-control", %{conn: conn} do
      ClientMock
      |> expect(:request, fn :get, "/cache", _, _, _ ->
        {:ok, 200, [{"ETag", "some ETag"}], %{}}
      end)
      |> expect(:stream_body, fn _ -> :done end)
      |> expect(:close, fn _ -> :ok end)

      conn = ReverseProxy.call(conn, "/cache")

      assert {"cache-control", "public, max-age=1209600, immutable, no-transform"} in conn.resp_headers
    end
  end

  defp disposition_headers_mock(headers) do
    ClientMock
    |> expect(:request, fn :get, "/disposition", _, _, _ ->
      Registry.register(ClientMock, "/disposition", 0)

      {:ok, 200, headers, %{url: "/disposition"}}
    end)
    |> expect(:stream_body, 2, fn %{url: "/disposition"} = client ->
      case Registry.lookup(ClientMock, "/disposition") do
        [{_, 0}] ->
          Registry.update_value(ClientMock, "/disposition", &(&1 + 1))
          {:ok, "", client}

        [{_, 1}] ->
          Registry.unregister(ClientMock, "/disposition")
          :done
      end
    end)
    |> expect(:close, fn _ -> :ok end)
  end

  describe "response content disposition header" do
    test "not atachment", %{conn: conn} do
      disposition_headers_mock([
        {"content-type", "image/gif"},
        {"content-length", "0"}
      ])

      conn = ReverseProxy.call(conn, "/disposition")

      assert {"content-type", "image/gif"} in conn.resp_headers
    end

    test "with content-disposition header", %{conn: conn} do
      disposition_headers_mock([
        {"content-disposition", "attachment; filename=\"filename.jpg\""},
        {"content-length", "0"}
      ])

      conn = ReverseProxy.call(conn, "/disposition")

      assert {"content-disposition", "attachment; filename=\"filename.jpg\""} in conn.resp_headers
    end

    test "with unquoted content-disposition filename", %{conn: conn} do
      disposition_headers_mock([
        {"content-disposition", "attachment; filename=filename.jpg"},
        {"content-length", "0"}
      ])

      conn = ReverseProxy.call(conn, "/disposition")

      assert {"content-disposition", "attachment; filename=\"filename.jpg\""} in conn.resp_headers
    end

    test "with escaped quotation marks in content-disposition filename", %{conn: conn} do
      disposition_headers_mock([
        {"content-disposition", "attachment; filename=\"quote\\\"name.jpg\""},
        {"content-length", "0"}
      ])

      conn = ReverseProxy.call(conn, "/disposition")

      assert {"content-disposition", "attachment; filename=\"quote\\\"name.jpg\""} in conn.resp_headers
    end

    test "with encoded content-disposition filename", %{conn: conn} do
      disposition_headers_mock([
        {"content-disposition", "attachment; filename*=UTF-8''file%20name.jpg"},
        {"content-length", "0"}
      ])

      conn = ReverseProxy.call(conn, "/disposition")

      assert {"content-disposition", "attachment; filename=\"file name.jpg\""} in conn.resp_headers
    end

    test "with unsafe content-disposition filename characters", %{conn: conn} do
      disposition_headers_mock([
        {"content-disposition", "attachment; filename=\"line\nname.jpg\""},
        {"content-length", "0"}
      ])

      conn = ReverseProxy.call(conn, "/disposition")

      assert {"content-disposition", "attachment; filename=\"line_name.jpg\""} in conn.resp_headers
    end
  end
end

# end of reverse_proxy_test.exs
