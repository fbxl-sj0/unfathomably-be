# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: hackney_max_body_regression_test.exs
# Purpose: Verify the max_body middleware covers buffered Hackney responses.
# Responsibilities: Exercise declared and chunked response sizes over HTTP.
# Does not use external hosts or claim to bound Hackney peak response memory.

defmodule Pleroma.HTTP.HackneyMaxBodyRegressionTest do
  use ExUnit.Case, async: false

  alias Pleroma.HTTP.AdapterHelper.Hackney, as: HackneyAdapterHelper
  alias Pleroma.ReverseProxy.Client.Hackney, as: ReverseProxyHackney
  alias Pleroma.Tesla.Middleware.MaxBody

  @body_bytes 16 * 1024

  setup do
    {:ok, _} = Application.ensure_all_started(:hackney)
    {:ok, server} = start_server()
    on_exit(fn -> stop_server(server) end)
    {:ok, server: server}
  end

  defp request(url, extra_opts) do
    adapter_opts =
      HackneyAdapterHelper.options(
        [pool: :media, no_proxy_env: true] ++ extra_opts,
        URI.parse(url)
      )

    client = Tesla.client([MaxBody], Tesla.Adapter.Hackney)
    Tesla.request(client, method: :get, url: url, opts: [adapter: adapter_opts])
  end

  test "rejects a body over max_body from its Content-Length", %{server: server} do
    assert {:error, :body_too_large} = request("#{server.base_url}/big", max_body: 1024)
  end

  test "rejects a chunked body over max_body without Content-Length", %{server: server} do
    assert {:error, :body_too_large} = request("#{server.base_url}/chunked", max_body: 1024)
  end

  test "returns a body under max_body", %{server: server} do
    assert {:ok, %Tesla.Env{status: 200, body: body}} =
             request("#{server.base_url}/big", max_body: @body_bytes * 2)

    assert byte_size(body) == @body_bytes
  end

  test "returns the full body when no max_body is configured", %{server: server} do
    assert {:ok, %Tesla.Env{status: 200, body: body}} = request("#{server.base_url}/big", [])
    assert byte_size(body) == @body_bytes
  end

  test "does not poison the Hackney pool after a bodyless response", %{server: server} do
    pool = :media
    url = "#{server.base_url}/no_content"

    # Hackney 4.8.5 ignores with_body for synchronous requests and returns bytes.
    assert {:ok, 204, _headers, ""} =
             ReverseProxyHackney.request(:get, url, [], "", pool: pool, with_body: false)

    assert {:ok, "", :done} = ReverseProxyHackney.stream_body("")
    assert :ok = ReverseProxyHackney.close("")

    assert {:ok, 200, _headers, body} =
             ReverseProxyHackney.request(:get, "#{server.base_url}/big", [], "", pool: pool)

    assert byte_size(body) == @body_bytes
  end

  defp start_server do
    {:ok, listener} =
      :gen_tcp.listen(0, [
        :binary,
        active: false,
        packet: :raw,
        reuseaddr: true,
        ip: {127, 0, 0, 1}
      ])

    {:ok, {{127, 0, 0, 1}, port}} = :inet.sockname(listener)
    {:ok, acceptor} = Task.start(fn -> accept_loop(listener) end)

    {:ok, %{listener: listener, acceptor: acceptor, base_url: "http://127.0.0.1:#{port}"}}
  end

  defp stop_server(%{listener: listener, acceptor: acceptor}) do
    :ok = :gen_tcp.close(listener)
    if Process.alive?(acceptor), do: Process.exit(acceptor, :kill)
  end

  defp accept_loop(listener) do
    case :gen_tcp.accept(listener) do
      {:ok, socket} ->
        serve(socket)
        accept_loop(listener)

      {:error, _reason} ->
        :ok
    end
  end

  defp serve(socket) do
    with {:ok, request} <- recv_headers(socket) do
      body = :binary.copy("x", @body_bytes)

      if String.contains?(request, "/no_content") do
        :gen_tcp.send(socket, [
          "HTTP/1.1 204 No Content\r\n",
          "Content-Length: 0\r\n\r\n"
        ])
      else
        if String.contains?(request, "/chunked") do
          :gen_tcp.send(socket, [
            "HTTP/1.1 200 OK\r\n",
            "Content-Type: text/plain\r\n",
            "Transfer-Encoding: chunked\r\n",
            "Connection: close\r\n\r\n",
            :erlang.integer_to_list(byte_size(body), 16),
            "\r\n",
            body,
            "\r\n0\r\n\r\n"
          ])
        else
          :gen_tcp.send(socket, [
            "HTTP/1.1 200 OK\r\n",
            "Content-Type: text/plain\r\n",
            "Content-Length: #{byte_size(body)}\r\n",
            "Connection: close\r\n\r\n",
            body
          ])
        end
      end
    end

    :gen_tcp.close(socket)
  end

  defp recv_headers(socket, data \\ <<>>) do
    case :gen_tcp.recv(socket, 0, 1_000) do
      {:ok, chunk} ->
        data = data <> chunk

        cond do
          :binary.match(data, "\r\n\r\n") != :nomatch -> {:ok, data}
          byte_size(data) > 8_192 -> {:error, :headers_too_large}
          true -> recv_headers(socket, data)
        end

      {:error, reason} ->
        {:error, reason}
    end
  end
end

# end of hackney_max_body_regression_test.exs
