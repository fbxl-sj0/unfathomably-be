# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: hackney_wire_test.exs
# Purpose: Verify media representation contracts against a real loopback origin.
# Responsibilities: Encoded bytes, partial responses, HEAD and truncated bodies.
# This file does not contact public servers or replace downstream proxy tests.

defmodule Pleroma.ReverseProxy.Client.HackneyWireTest do
  use ExUnit.Case, async: false

  alias Pleroma.ReverseProxy.Client.Hackney

  test "buffered and completed responses have no live request to close" do
    assert Hackney.close("buffered body") == :ok
    assert Hackney.close("") == :ok
    assert Hackney.close(:done) == :ok
  end

  test "encoded representation bytes agree with the origin content length" do
    body = :zlib.gzip("a media representation that is compressed on the wire")
    url = origin("200 OK", [{"Content-Encoding", "gzip"}], body, byte_size(body))

    assert {:ok, 200, headers, ref} = Hackney.request(:get, url, [], "", pool: false)
    assert header(headers, "content-length") == Integer.to_string(byte_size(body))
    assert header(headers, "content-encoding") == "gzip"
    assert {:ok, ^body} = collect(ref)
  end

  test "a real redirect leaves the final representation available to its caller" do
    final = origin("200 OK", [], "media", 5)
    redirect = origin("302 Found", [{"Location", final}], "redirect", 8)

    assert {:ok, 200, headers, ref} =
             Hackney.request(:get, redirect, [], "", pool: false, follow_redirect: true)

    assert header(headers, "content-length") == "5"
    assert {:ok, "media"} = collect(ref)
  end

  test "partial responses retain the partial size rather than the full file size" do
    url = origin("206 Partial Content", [{"Content-Range", "bytes 2-4/10"}], "234", 3)

    assert {:ok, 206, headers, ref} =
             Hackney.request(:get, url, [{"Range", "bytes=2-4"}], "", pool: false)

    assert header(headers, "content-length") == "3"
    assert header(headers, "content-range") == "bytes 2-4/10"
    assert {:ok, "234"} = collect(ref)
  end

  test "HEAD advertises the representation size without requiring response bytes" do
    url = origin("200 OK", [], "", 6)

    assert {:ok, 200, headers} = Hackney.request(:head, url, [], "", pool: false)
    assert header(headers, "content-length") == "6"
  end

  test "a closed origin with a short body cannot become a successful complete download" do
    url = origin("200 OK", [], "abc", 6)

    # Hackney may detect early EOF while reading the initial response or during
    # a later stream read. Neither path may report a complete representation.
    result =
      case Hackney.request(:get, url, [], "", pool: false) do
        {:ok, 200, _headers, ref} -> collect(ref)
        {:error, reason} -> {:error, reason}
      end

    assert {:error, _reason} = result
  end

  defp origin(status, headers, body, size) do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, reuseaddr: true])

    {:ok, {_address, port}} = :inet.sockname(listener)

    # Each origin accepts one bounded request and closes its representation.
    # Closing is deliberate: the HTTP decoder must distinguish EOF from the
    # declared body length, without depending on a reusable pooled connection.
    origin_pid =
      spawn_link(fn ->
        try do
          {:ok, socket} = :gen_tcp.accept(listener, 5_000)

          try do
            :ok = receive_headers(socket, "")
            fields = [{"Content-Length", Integer.to_string(size)}, {"Connection", "close"}]
            lines = Enum.map(fields ++ headers, fn {key, value} -> [key, ": ", value, "\r\n"] end)
            :ok = :gen_tcp.send(socket, ["HTTP/1.1 ", status, "\r\n", lines, "\r\n", body])
          after
            :gen_tcp.close(socket)
          end
        after
          :gen_tcp.close(listener)
        end
      end)

    on_exit(fn ->
      :gen_tcp.close(listener)
      if Process.alive?(origin_pid), do: Process.exit(origin_pid, :kill)
    end)

    "http://127.0.0.1:#{port}/media"
  end

  defp receive_headers(socket, accumulated) when byte_size(accumulated) < 16_384 do
    if String.contains?(accumulated, "\r\n\r\n") do
      :ok
    else
      {:ok, chunk} = :gen_tcp.recv(socket, 0, 5_000)
      receive_headers(socket, accumulated <> chunk)
    end
  end

  defp receive_headers(_socket, _accumulated), do: {:error, :request_headers_too_large}

  defp collect(ref), do: collect(ref, [], 0)

  defp collect(ref, chunks, count) when count < 64 do
    case Hackney.stream_body(ref) do
      :done -> {:ok, chunks |> Enum.reverse() |> IO.iodata_to_binary()}
      {:ok, bytes, next} -> collect(next, [bytes | chunks], count + 1)
      {:error, reason} -> {:error, reason}
    end
  end

  defp collect(ref, _chunks, _count) do
    Hackney.close(ref)
    {:error, :chunk_limit}
  end

  defp header(headers, name) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(key) == name, do: value
    end)
  end
end

# end of hackney_wire_test.exs
