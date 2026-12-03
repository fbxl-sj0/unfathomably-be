# Project: Unfathomably BE
# File: request_body_wire_test.exs
# Purpose: Verify native Endpoint body ownership over actual loopback sockets.
# Responsibilities: Large fragmented bodies, parser fallback, digests and uploads.
# This file does not authenticate, publish activities or contact public peers.

defmodule Pleroma.Web.RequestBodyWireTest do
  use Pleroma.Web.ConnCase

  # The larger payload exceeds ordinary socket buffers without retaining large
  # fixture files. The odd fragment size crosses common 4 KiB read boundaries.
  @fragment_bytes 4093
  @socket_timeout 5_000
  @response_limit 1_048_576

  defmodule Probe do
    @behaviour Plug

    def init(options), do: options

    def call(conn, options) do
      owner = Keyword.fetch!(options, :owner)
      reference = Keyword.fetch!(options, :reference)

      # Only this owned test request borrows its test caller's sandbox/config
      # context. Native Endpoint, parsers and routing remain unchanged.
      Process.put(:"$callers", [owner])

      conn
      |> Plug.Conn.register_before_send(fn parsed ->
        {snapshot, parsed} = snapshot(parsed)
        send(owner, {reference, snapshot})
        parsed
      end)
      |> Pleroma.Web.Endpoint.call(Pleroma.Web.Endpoint.init([]))
    end

    defp snapshot(conn) do
      {payload, extra, conn} = payload(conn)

      result =
        Map.merge(extra, %{
          status: conn.status,
          bytes: byte_size(payload),
          sha256: Base.encode16(:crypto.hash(:sha256, payload), case: :lower),
          digest: conn.assigns[:digest],
          content_digest: conn.assigns[:content_digest],
          content_digest_valid: conn.assigns[:content_digest_valid]
        })

      {result, conn}
    end

    defp payload(%{request_path: "/api/v1/media", body_params: %{"file" => upload}} = conn) do
      # Plug owns this temporary upload. Remove only the path it created for
      # this request after computing the snapshot, never a client filename.
      bytes =
        try do
          File.read!(upload.path)
        after
          File.rm!(upload.path)
        end

      {bytes, %{caption: conn.body_params["caption"], filename: upload.filename}, conn}
    end

    defp payload(conn) do
      case Plug.Conn.get_req_header(conn, "content-type") do
        ["application/octet-stream"] ->
          {:ok, bytes, conn} = Plug.Conn.read_body(conn, length: 2_097_152)
          {bytes, %{unclaimed_body: true}, conn}

        _ ->
          bytes =
            case conn.body_params do
              %{"object" => %{"content" => content}} -> content
              %{"status" => content} -> content
            end

          {bytes, %{}, conn}
      end
    end
  end

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    reference = make_ref()

    {:ok, _listener} =
      Plug.Cowboy.http(Probe, [owner: self(), reference: reference],
        ip: {127, 0, 0, 1},
        port: 0,
        ref: reference
      )

    on_exit(fn -> Plug.Cowboy.shutdown(reference) end)
    {:ok, port: :ranch.get_port(reference), reference: reference}
  end

  for size <- [1024, 512 * 1024] do
    @size size

    test "JSON API preserves #{@size} bytes and parsed-body digests", context do
      payload = String.duplicate("x", @size) <> <<0xE2, 0x98, 0x83>>
      body = Jason.encode!(%{"status" => payload})
      snapshot = request(context, "/api/v1/statuses", "application/json", body)

      assert snapshot.status in [401, 403]
      assert_payload(snapshot, payload)
      assert_digests(snapshot, body)
    end

    test "inbox parsing preserves #{@size} bytes before rejecting unsupported activity",
         context do
      payload = String.duplicate("n", @size) <> " & escaped text"

      body =
        Jason.encode!(%{
          "id" => "https://body-probe.invalid/unsupported",
          "type" => "NativeBodyProbe",
          "object" => %{"content" => payload}
        })

      snapshot = request(context, "/inbox", "application/activity+json", body)

      assert snapshot.status in [400, 401, 403]
      assert_payload(snapshot, payload)
      assert_digests(snapshot, body)
    end

    test "form API preserves #{@size} bytes without double decoding", context do
      payload = String.duplicate("f", @size) <> "&+=%"
      body = URI.encode_query(%{"status" => payload})
      snapshot = request(context, "/api/v1/statuses", "application/x-www-form-urlencoded", body)

      assert snapshot.status in [401, 403]
      assert_payload(snapshot, payload)
      assert_digests(snapshot, body)
    end

    test "unclaimed binary body retains #{@size} bytes for the next reader", context do
      body = :binary.copy(<<0, 1, 2, 255>>, div(@size, 4))
      snapshot = request(context, "/api/v1/statuses", "application/octet-stream", body)

      assert snapshot.status in [401, 403]
      assert snapshot.unclaimed_body
      assert_payload(snapshot, body)
    end

    test "multipart upload preserves #{@size} file bytes and fields", context do
      payload = String.duplicate("m", @size)
      boundary = "native-body-wire-boundary"
      caption = "literal & upload caption"

      body =
        "--#{boundary}\r\n" <>
          "Content-Disposition: form-data; name=\"caption\"\r\n\r\n" <>
          caption <>
          "\r\n--#{boundary}\r\n" <>
          ~s(Content-Disposition: form-data; name="file"; filename="native.bin"\r\n) <>
          "Content-Type: application/octet-stream\r\n\r\n" <>
          payload <> "\r\n--#{boundary}--\r\n"

      snapshot =
        request(context, "/api/v1/media", "multipart/form-data; boundary=#{boundary}", body)

      assert snapshot.status in [401, 403]
      assert snapshot.filename == "native.bin"
      assert snapshot.caption == caption
      assert_payload(snapshot, payload)
    end
  end

  defp request(%{port: port, reference: reference}, path, content_type, body) do
    {:ok, socket} =
      :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false], @socket_timeout)

    try do
      digest = Base.encode64(:crypto.hash(:sha256, body))

      headers = [
        "POST #{path} HTTP/1.1\r\n",
        "Host: localhost\r\n",
        "Connection: close\r\n",
        "Content-Type: #{content_type}\r\n",
        "Content-Length: #{byte_size(body)}\r\n",
        "Digest: SHA-256=#{digest}\r\n",
        "Content-Digest: sha-256=:#{digest}:\r\n\r\n"
      ]

      :ok = :gen_tcp.send(socket, headers)
      # Ensure Endpoint reaches its parser before the request body is available.
      Process.sleep(25)
      :ok = send_fragments(socket, body)
      response = receive_response(socket, [], @response_limit)
      assert response =~ ~r/\AHTTP\/1\.1 4(?:00|01|03) /u
      assert_receive {^reference, snapshot}, @socket_timeout
      snapshot
    after
      :gen_tcp.close(socket)
    end
  end

  defp send_fragments(socket, <<fragment::binary-size(@fragment_bytes), rest::binary>>) do
    with :ok <- :gen_tcp.send(socket, fragment), do: send_fragments(socket, rest)
  end

  defp send_fragments(socket, rest), do: :gen_tcp.send(socket, rest)

  defp receive_response(socket, chunks, remaining) do
    case :gen_tcp.recv(socket, 0, @socket_timeout) do
      {:ok, bytes} when byte_size(bytes) <= remaining ->
        receive_response(socket, [bytes | chunks], remaining - byte_size(bytes))

      {:error, :closed} ->
        chunks |> Enum.reverse() |> IO.iodata_to_binary()

      error ->
        flunk("Body probe response failed or exceeded its bound: #{inspect(error)}")
    end
  end

  defp assert_payload(snapshot, bytes) do
    assert snapshot.bytes == byte_size(bytes)
    assert snapshot.sha256 == Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
  end

  defp assert_digests(snapshot, body) do
    digest = Base.encode64(:crypto.hash(:sha256, body))
    [algorithm, value] = String.split(snapshot.digest, "=", parts: 2)
    assert String.downcase(algorithm) == "sha-256"
    assert value == digest
    assert snapshot.content_digest == "sha-256=:#{digest}:"
    assert snapshot.content_digest_valid
  end
end

# end of request_body_wire_test.exs
