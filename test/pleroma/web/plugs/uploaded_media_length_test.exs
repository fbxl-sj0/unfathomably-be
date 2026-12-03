# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: uploaded_media_length_test.exs
# Purpose: Verify representation lengths through the local media serving path.
# Responsibilities: File sizes, HEAD, ranges and replacement-file metadata.
# This file does not modify production media or exercise HA replication.

defmodule Pleroma.Web.Plugs.UploadedMediaLengthTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Web.Plugs.UploadedMedia

  setup do
    root = Path.join(System.tmp_dir!(), "uploaded-media-length-#{Ecto.UUID.generate()}")
    File.mkdir_p!(root)
    path = Path.join(root, "sample.mp4")
    File.write!(path, "0123456789")
    clear_config([Pleroma.Upload, :uploader], Pleroma.Uploaders.Local)
    clear_config([Pleroma.Uploaders.Local, :uploads], root)
    reference = {:uploaded_media_length, make_ref()}
    {:ok, _pid} = Plug.Cowboy.http(UploadedMedia, [], port: 0, ip: {127, 0, 0, 1}, ref: reference)
    port = :ranch.get_port(reference)

    on_exit(fn ->
      Plug.Cowboy.shutdown(reference)
      File.rm_rf!(root)
    end)

    %{path: path, opts: port}
  end

  test "GET length matches the actual local file", %{opts: opts, path: path} do
    conn = serve(:get, opts)
    assert conn.status == 200
    assert wire_header(conn, "content-length") == [Integer.to_string(File.stat!(path).size)]
    assert conn.resp_body == "0123456789"
  end

  test "HEAD returns the file size without sending its contents", %{opts: opts} do
    conn = serve(:head, opts)
    assert conn.status == 200
    assert wire_header(conn, "content-length") == ["10"]
    assert conn.resp_body == ""
  end

  test "a range uses the selected byte count", %{opts: opts} do
    conn = serve(:get, opts, "bytes=2-5")
    assert conn.status == 206
    assert wire_header(conn, "content-length") == ["4"]
    assert wire_header(conn, "content-range") == ["bytes 2-5/10"]
    assert conn.resp_body == "2345"
  end

  test "an unsatisfiable range does not return a successful file", %{opts: opts} do
    conn = serve(:get, opts, "bytes=20-30")
    assert conn.status == 416
    assert wire_header(conn, "content-range") == ["bytes */10"]
    assert conn.resp_body == ""
  end

  test "new requests use replacement-file metadata rather than a stale size", %{
    opts: opts,
    path: path
  } do
    assert wire_header(serve(:head, opts), "content-length") == ["10"]
    File.write!(path, "replacement")
    conn = serve(:get, opts)
    assert conn.status == 200
    assert wire_header(conn, "content-length") == ["11"]
    assert conn.resp_body == "replacement"
  end

  defp serve(method, port, range \\ nil) do
    {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false], 5_000)

    try do
      range_header = if range, do: ["Range: ", range, "\r\n"], else: []

      :ok =
        :gen_tcp.send(socket, [
          method |> Atom.to_string() |> String.upcase(),
          " /media/sample.mp4 HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n",
          range_header,
          "\r\n"
        ])

      [metadata, body] = socket |> receive_response("") |> String.split("\r\n\r\n", parts: 2)
      [status_line | headers] = String.split(metadata, "\r\n")
      [_version, status | _] = String.split(status_line, " ")
      %{status: String.to_integer(status), resp_body: body, headers: headers}
    after
      :gen_tcp.close(socket)
    end
  end

  defp receive_response(socket, data) when byte_size(data) < 65_536 do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, chunk} -> receive_response(socket, data <> chunk)
      {:error, :closed} -> data
      {:error, reason} -> flunk("local media response failed: #{inspect(reason)}")
    end
  end

  defp receive_response(_socket, _data), do: flunk("local media response exceeded test limit")

  defp wire_header(conn, name) do
    Enum.flat_map(conn.headers, fn line ->
      [key, value] = String.split(line, ":", parts: 2)
      if String.downcase(key) == name, do: [String.trim(value)], else: []
    end)
  end
end

# end of uploaded_media_length_test.exs
