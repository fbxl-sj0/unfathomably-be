# Project: Unfathomably media qualification
# File: upload_storage_fixture.ex
# Purpose: Supply small, real local files to storage, API and migration tests.
# Responsibilities: Unique roots, byte oracles and exact fixture URL decoding.
# This file does not mock adapters, fetch URLs or configure production storage.

defmodule Pleroma.UploadStorageFixture do
  @moduledoc false

  def new do
    root = Path.join(System.tmp_dir!(), "uf-storage-#{Ecto.UUID.generate()}")
    media = Path.join(root, "media")
    File.mkdir_p!(media)
    File.mkdir!(Path.join(media, ".stfolder"))
    source = Path.join(root, "source.jpg")
    bytes = File.read!("test/fixtures/image.jpg")
    File.write!(source, bytes)

    # The fixture owns only this generated root, not the selected backend root.
    ExUnit.Callbacks.on_exit(fn -> File.rm_rf!(root) end)
    %{root: root, media: media, source: source, bytes: bytes}
  end

  def upload(context, filename \\ "image.jpg") do
    %Plug.Upload{path: context.source, filename: filename, content_type: "image/jpeg"}
  end

  def gif_bytes,
    do: Base.decode64!("R0lGODdhAQABAIAAAP///////ywAAAAAAQABAAACAkQBADs=")

  def relative_path!(data, base_url \\ Pleroma.Upload.base_url()) do
    [%{"href" => href} | _] = data["url"]
    uri = URI.parse(href)
    base = URI.parse(base_url)
    prefix = String.trim_trailing(base.path || "", "/") <> "/"

    unless {uri.scheme, uri.host, uri.port} == {base.scheme, base.host, base.port} and
             is_binary(uri.path) and String.starts_with?(uri.path, prefix) do
      raise ArgumentError, "Stored URL does not belong to the expected fixture adapter"
    end

    # Decode once. A literal percent-escape in a filename is not a second URL.
    uri.path |> String.replace_prefix(prefix, "") |> URI.decode()
  end

  def read_stored!(context, data, base_url \\ Pleroma.Upload.base_url()) do
    relative = relative_path!(data, base_url)
    {:ok, file} = Pleroma.Uploaders.LocalStore.existing_file(context.media, relative)
    File.read!(file)
  end
end

# end of upload_storage_fixture.ex
