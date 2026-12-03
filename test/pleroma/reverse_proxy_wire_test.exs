# Project: Unfathomably media proxy HTTP framing
# File: reverse_proxy_wire_test.exs
# Purpose: Exercise real Cowboy response framing and connection termination.
# Responsibilities: Local TCP bytes, HEAD metadata and truncated streams.
# Does not contact public origins; upstream chunks are controlled by Mox.

defmodule Pleroma.ReverseProxyWireTest do
  use Pleroma.Web.ConnCase, async: false

  import Mox

  alias Pleroma.ReverseProxy.ClientMock

  @moduletag capture_log: true
  setup :verify_on_exit!

  defmodule Proxy do
    def init(options), do: options

    def call(conn, _options) do
      Pleroma.ReverseProxy.call(conn, "/wire" <> conn.request_path)
    end
  end

  setup do
    clear_config([Pleroma.Web.Endpoint, :adapter], Phoenix.Endpoint.Cowboy2Adapter)
    ref = __MODULE__.Listener
    {:ok, _pid} = Plug.Cowboy.http(Proxy, [], port: 0, ip: {127, 0, 0, 1}, ref: ref)
    on_exit(fn -> Plug.Cowboy.shutdown(ref) end)
    {:ok, port: :ranch.get_port(ref)}
  end

  defp request(port, method \\ "GET") do
    {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false], 5_000)

    try do
      :ok =
        :gen_tcp.send(
          socket,
          method <> " /media HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
        )

      [headers, body] = socket |> read_closed([]) |> String.split("\r\n\r\n", parts: 2)
      {String.downcase(headers), body}
    after
      :gen_tcp.close(socket)
    end
  end

  defp read_closed(socket, chunks) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, bytes} -> read_closed(socket, [bytes | chunks])
      {:error, :closed} -> chunks |> Enum.reverse() |> IO.iodata_to_binary()
      other -> flunk("Unexpected local HTTP socket result: #{inspect(other)}")
    end
  end

  defp upstream(body, length) do
    test_pid = self()

    expect(ClientMock, :request, fn :get, "/wire/media", _headers, _body, _opts ->
      {:ok, 200, [{"content-type", "video/mp4"}, {"content-length", to_string(length)}],
       %{body: body}}
    end)

    expect(ClientMock, :stream_body, fn %{body: body} -> {:ok, body, :finished} end)
    if byte_size(body) <= length, do: expect(ClientMock, :stream_body, fn :finished -> :done end)

    expect(ClientMock, :close, fn %{body: ^body} ->
      send(test_pid, :upstream_closed)
      :ok
    end)
  end

  test "Cowboy sends exact representation length without chunked framing", %{port: port} do
    upstream("abcdef", 6)
    {headers, body} = request(port)
    assert headers =~ "http/1.1 200"
    assert headers =~ "content-length: 6"
    refute headers =~ "transfer-encoding"
    assert body == "abcdef"
    assert_receive :upstream_closed, 5_000
  end

  test "HEAD retains representation size and transfers no body", %{port: port} do
    expect(ClientMock, :request, fn :head, "/wire/media", _, _, _ ->
      {:ok, 200, [{"content-type", "video/mp4"}, {"content-length", "6"}]}
    end)

    {headers, body} = request(port, "HEAD")
    assert headers =~ "content-length: 6"
    refute headers =~ "transfer-encoding"
    assert body == ""
  end

  test "truncated origin closes the real connection instead of completing it", %{port: port} do
    upstream("abc", 6)
    {headers, body} = request(port)
    assert headers =~ "content-length: 6"
    assert body == "abc"
    refute headers =~ "transfer-encoding"
    assert_receive :upstream_closed, 5_000
  end

  test "excess origin bytes never reach the real client", %{port: port} do
    upstream("abcdef", 3)
    {headers, body} = request(port)
    assert headers =~ "content-length: 3"
    assert body == ""
    assert_receive :upstream_closed, 5_000
  end
end

# end of reverse_proxy_wire_test.exs
