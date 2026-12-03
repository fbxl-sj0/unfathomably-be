# Unfathomably BE - native_document_peer.ex
# Purpose: Exercise document discovery over an owned loopback HTTP connection.
# Responsibilities: Bounded wire capture, deterministic replies and socket teardown.
# Does not prove public DNS, TLS, stock-peer behavior or production readiness.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.NativeDocumentPeer do
  @moduledoc """
  An isolated HTTP peer for native fetch qualification.

  The test adapter maps only the public literals 8.8.8.8 and 8.8.4.4 and the
  fixture's ephemeral port onto loopback. Production HTTP middleware still
  checks the logical destination; a private alternate must stop before this
  adapter.
  HTTPS-shaped requests use the same plaintext test wire, so this fixture
  proves signature/request behavior, not TLS verification or DNS pinning.
  """

  @max_requests 128
  @max_headers 128
  @max_header_bytes 16_384

  def start(responder) when is_function(responder, 1) do
    owner = self()
    {:ok, state} = Agent.start(fn -> %{requests: [], closed: 0} end)

    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    {:ok, {_address, port}} = :inet.sockname(listener)

    server =
      spawn(fn ->
        monitor = Process.monitor(owner)

        receive do
          {:listener, socket} -> serve(socket, state, responder, monitor)
        end
      end)

    :ok = :gen_tcp.controlling_process(listener, server)
    send(server, {:listener, listener})
    # A 128-bit namespace remains unique when an ephemeral port is reused.
    namespace = :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)
    peer = %{server: server, state: state, port: port, namespace: namespace}
    ExUnit.Callbacks.on_exit(fn -> stop(peer) end)
    peer
  end

  def url(peer, path), do: "http://8.8.8.8:#{peer.port}#{path}"

  # Opt in without changing legacy fixtures' literal wire targets. Cache-backed
  # fixtures should use this identity rather than relying on a fresh TCP port.
  def scoped_path(peer, path) when is_binary(path) do
    valid_path =
      path == "" or
        (String.valid?(path) and byte_size(path) <= 2_048 and
           String.starts_with?(path, "/") and not String.starts_with?(path, "//") and
           not String.contains?(path, ["?", "#", "\\", "%"]) and
           not Enum.any?(String.split(path, "/"), &(&1 in [".", ".."])))

    if valid_path,
      do: "/native-fixture/" <> peer.namespace <> path,
      else: raise(ArgumentError, "Expected a bounded root-relative fixture path")
  end

  def scoped_url(peer, path), do: url(peer, scoped_path(peer, path))
  def requests(peer), do: Agent.get(peer.state, & &1.requests)
  def closed(peer), do: Agent.get(peer.state, & &1.closed)

  def json(data),
    do: %{
      status: 200,
      body: Jason.encode!(data),
      headers: [{"content-type", "application/activity+json"}]
    }

  def html(body, headers \\ []),
    do: %{status: 200, body: body, headers: [{"content-type", "text/html"} | headers]}

  def redirect(location), do: %{status: 302, body: "", headers: [{"location", location}]}

  def stop(peer) do
    monitor = Process.monitor(peer.server)
    Process.exit(peer.server, :kill)

    receive do
      {:DOWN, ^monitor, :process, _pid, _reason} -> :ok
    after
      1_000 -> raise "Document fixture failed to retire its socket owner"
    end

    if Process.alive?(peer.state), do: Agent.stop(peer.state)
  end

  defp serve(listener, state, responder, monitor) do
    receive do
      {:DOWN, ^monitor, :process, _owner, _reason} -> :gen_tcp.close(listener)
    after
      0 ->
        case :gen_tcp.accept(listener, 25) do
          {:ok, socket} ->
            handle(socket, state, responder)
            serve(listener, state, responder, monitor)

          {:error, :timeout} ->
            serve(listener, state, responder, monitor)

          {:error, :closed} ->
            :ok
        end
    end
  end

  defp handle(socket, state, responder) do
    try do
      with {:ok, {:http_request, method, {:abs_path, target}, _version}} <-
             :gen_tcp.recv(socket, 0, 2_000),
           {:ok, headers} <- read_headers(socket, [], 0),
           request <- %{method: method, target: target, headers: headers},
           true <- record(state, request) do
        response = responder.(request)
        Process.sleep(Map.get(response, :delay_ms, 0))

        if Map.get(response, :wait_for_client_close, false) do
          # The client socket belongs to the bounded lookup worker. A killed
          # caller/worker must close it without waiting for this peer to reply.
          :ok = :inet.setopts(socket, packet: :raw)

          case :gen_tcp.recv(socket, 0, 2_000) do
            {:error, :closed} -> Agent.update(state, &%{&1 | closed: &1.closed + 1})
            _ -> :ok
          end
        else
          body = Map.get(response, :body, "")
          status = Map.get(response, :status, 200)
          headers = Map.get(response, :headers, [])

          :gen_tcp.send(socket, [
            "HTTP/1.1 #{status} Fixture\r\n",
            Enum.map(headers, fn {key, value} -> "#{key}: #{value}\r\n" end),
            "content-length: #{byte_size(body)}\r\nconnection: close\r\n\r\n",
            body
          ])
        end
      end
    after
      :gen_tcp.close(socket)
    end
  end

  defp record(state, request) do
    Agent.get_and_update(state, fn current ->
      if length(current.requests) < @max_requests,
        do: {true, %{current | requests: current.requests ++ [request]}},
        else: {false, current}
    end)
  end

  def read_headers(socket, headers, bytes)
      when length(headers) < @max_headers and bytes <= @max_header_bytes do
    case :gen_tcp.recv(socket, 0, 2_000) do
      {:ok, :http_eoh} ->
        {:ok, Enum.reverse(headers)}

      {:ok, {:http_header, _index, name, _reserved, value}} ->
        key = name |> to_string() |> String.downcase()
        read_headers(socket, [{key, value} | headers], bytes + byte_size(key) + byte_size(value))

      error ->
        error
    end
  end

  def read_headers(_socket, _headers, _bytes), do: {:error, :fixture_headers_limit}

  defmodule Adapter do
    @behaviour Tesla.Adapter
    @max_body 16_777_216

    @impl Tesla.Adapter
    def call(env, _options) do
      with %URI{host: host, port: port} = uri <- URI.parse(env.url),
           true <- host in ["8.8.8.8", "8.8.4.4"],
           true <- is_integer(port) and port > 1_024,
           {:ok, socket} <-
             :gen_tcp.connect(
               {127, 0, 0, 1},
               port,
               [:binary, active: false, packet: :http_bin],
               2_000
             ) do
        try do
          target = (uri.path || "/") <> if(uri.query, do: "?" <> uri.query, else: "")

          :ok =
            :gen_tcp.send(socket, [
              "#{env.method |> to_string() |> String.upcase()} #{target} HTTP/1.1\r\n",
              Enum.map(env.headers, fn {key, value} -> "#{key}: #{value}\r\n" end),
              "connection: close\r\n\r\n"
            ])

          with {:ok, {:http_response, _version, status, _reason}} <-
                 :gen_tcp.recv(socket, 0, 5_000),
               {:ok, headers} <- Pleroma.NativeDocumentPeer.read_headers(socket, [], 0),
               {length, ""} <-
                 Integer.parse(
                   Tesla.get_header(%Tesla.Env{headers: headers}, "content-length") || ""
                 ),
               true <- length >= 0 and length <= @max_body,
               :ok <- :inet.setopts(socket, packet: :raw),
               {:ok, body} <- receive_body(socket, length) do
            response_url =
              if Tesla.get_header(%Tesla.Env{headers: headers}, "x-fixture-omit-url") == "true",
                do: nil,
                else: env.url

            {:ok, %{env | status: status, headers: headers, body: body, url: response_url}}
          else
            {:error, reason} -> {:error, reason}
            _ -> {:error, :fixture_invalid_response}
          end
        after
          :gen_tcp.close(socket)
        end
      else
        {:error, reason} -> {:error, reason}
        _ -> {:error, :fixture_unknown_destination}
      end
    end

    defp receive_body(_socket, 0), do: {:ok, ""}
    defp receive_body(socket, length), do: :gen_tcp.recv(socket, length, 5_000)
  end
end

# end of native_document_peer.ex
