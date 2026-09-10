# Project: Unfathomably
# File: media_proxy_head_test.exs
# Purpose: Exercise original-method preservation through the real endpoint.
# Responsibilities: Metadata-only HEAD forwarding and untrusted header checks.
# This file does not download remote media or change production data.

defmodule Pleroma.Web.MediaProxy.MediaProxyHeadTest do
  use Pleroma.Web.ConnCase

  import Mox

  alias Pleroma.ReverseProxy.ClientMock
  alias Pleroma.Web.MediaProxy

  setup do
    clear_config([:media_proxy, :enabled], true)
    clear_config([:media_proxy, :proxy_opts, :max_body_length], 1_024)
    clear_config([:media_proxy, :proxy_opts, :redirect_on_failure], false)

    :ok
  end

  test "HEAD forwards metadata above the body limit through the endpoint", %{conn: conn} do
    url = "https://google.fn/large-head-video.mp4"

    expect(ClientMock, :request, fn :head, ^url, _headers, _body, _opts ->
      {:ok, 200, [{"content-type", "video/mp4"}, {"content-length", "138518503"}]}
    end)

    response = head(conn, MediaProxy.encode_url(url))

    assert response.status == 200
    assert get_resp_header(response, "content-length") == ["138518503"]
    assert response.resp_body in ["", nil]
  end

  test "a client header cannot turn an oversized GET into HEAD", %{conn: conn} do
    url = "https://google.fn/large-get-video.mp4"

    expect(ClientMock, :request, fn :get, ^url, _headers, _body, _opts ->
      {:ok, 200, [{"content-type", "video/mp4"}, {"content-length", "138518503"}]}
    end)

    response =
      conn
      |> put_req_header("x-original-method", "HEAD")
      |> get(MediaProxy.encode_url(url))

    assert response.status == 502
  end

  test "Cowboy emits the origin's HEAD size instead of the empty body size", %{conn: conn} do
    url = "https://google.fn/cowboy-head-video.mp4"
    owner = self()
    stream_id = make_ref()

    expect(ClientMock, :request, fn :head, ^url, _headers, _body, _opts ->
      {:ok, 200, [{"content-type", "video/mp4"}, {"content-length", "138518503"}]}
    end)

    # Use the real adapter's protocol messages. Plug.Test preserves headers
    # that Cowboy.reply rewrites, so a test-connection assertion misses this.
    request = %{method: "HEAD", pid: owner, streamid: stream_id, plug_pid: owner}

    response =
      %{conn | method: "HEAD", adapter: {Plug.Cowboy.Conn, request}}
      |> Pleroma.ReverseProxy.call(url, max_body_length: 1_024)

    assert response.status == 200
    assert_receive {{^owner, ^stream_id}, {:headers, 200, headers}}
    assert headers["content-length"] == "138518503"
    assert_receive {:plug_conn, :sent}
    refute_receive {{^owner, ^stream_id}, {:data, _, _, _}}
  end

  test "HEAD still rejects an invalid media signature", %{conn: conn} do
    response = head(conn, "/proxy/invalid/aHR0cHM6Ly9nb29nbGUuZm4vdmlkZW8ubXA0/video.mp4")
    assert response.status == 403
  end
end

# end of media_proxy_head_test.exs
