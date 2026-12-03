# Project: Unfathomably media storage
# File: upload_storage_policy_test.exs
# Purpose: Exercise adapter selection and final-byte admission at real consumers.
# Responsibilities: Actual local files, S3 request boundaries and URL identity.
# This file does not prove live S3 durability or cross-node/NAS replication.

defmodule Pleroma.UploadStoragePolicyTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Mox

  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Uploaders.S3
  alias Pleroma.UploadStorageFixture, as: Fixture

  @moduletag capture_log: true

  setup :verify_on_exit!

  setup do
    context = Fixture.new()
    clear_config([Upload, :uploader], Local)
    clear_config([Upload, :base_url], nil)
    clear_config([Upload, :filters], [])
    clear_config([Local, :uploads], context.media)

    clear_config([S3],
      bucket: "fixture-bucket",
      public_endpoint: "https://objects.example",
      ex_aws_impl: Pleroma.Uploaders.S3.ExAwsMock
    )

    clear_config([:media_proxy, :enabled], false)
    context
  end

  test "avatar storage follows the configured local uploader and retains its replica marker",
       context do
    assert {:ok, data} = Upload.store(Fixture.upload(context), type: :avatar)
    assert data["type"] == "Image"
    assert Fixture.read_stored!(context, data) == context.bytes
    assert File.dir?(Path.join(context.media, ".stfolder"))
    assert File.read!(context.source) == context.bytes
  end

  test "avatar storage follows configured S3 without a separate avatar cloud switch", context do
    clear_config([Upload, :uploader], S3)

    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      assert operation.body == context.bytes
      {:ok, :ok}
    end)

    assert {:ok, data} = Upload.store(Fixture.upload(context), type: :avatar)
    assert String.starts_with?(hd(data["url"])["href"], "https://objects.example/fixture-bucket/")
    assert File.ls!(context.media) == [".stfolder"]
    assert File.read!(context.source) == context.bytes
  end

  test "an explicit local adapter does not inherit the configured S3 endpoint", context do
    clear_config([Upload, :uploader], S3)
    assert {:ok, data} = Upload.store(Fixture.upload(context), uploader: Local)
    base = Pleroma.Web.Endpoint.url() <> "/media/"
    assert Fixture.read_stored!(context, data, base) == context.bytes
  end

  test "an explicit S3 adapter builds its own URL while the default remains local", context do
    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      assert operation.body == context.bytes
      {:ok, :ok}
    end)

    assert {:ok, data} = Upload.store(Fixture.upload(context), uploader: S3)
    assert String.starts_with?(hd(data["url"])["href"], "https://objects.example/fixture-bucket/")
    assert Pleroma.Config.get([Upload, :uploader]) == Local
  end

  test "S3 forced proxy URLs follow S3 rather than the default local adapter", context do
    clear_config([:media_proxy, :enabled], true)
    clear_config([S3, :force_media_proxy], true)
    owner = self()

    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      send(owner, {:key, String.trim_leading(operation.path, "/")})
      {:ok, :ok}
    end)

    assert {:ok, data} = Upload.store(Fixture.upload(context), uploader: S3)
    assert_receive {:key, key}
    expected = Pleroma.Web.MediaProxy.url("https://objects.example/fixture-bucket/" <> key)
    assert hd(data["url"])["href"] == expected
  end

  test "trusted base URL overrides are used without changing instance configuration", context do
    base = "https://media.example/custom/"
    assert {:ok, data} = Upload.store(Fixture.upload(context), base_url: base)
    assert Fixture.read_stored!(context, data, base) == context.bytes
    assert Pleroma.Config.get([Upload, :base_url]) == nil
  end

  test "final MIME and size describe the bytes rather than multipart declarations", context do
    file = %{Fixture.upload(context) | content_type: "application/pdf"}
    assert {:ok, data} = Upload.store(file)
    assert data["mediaType"] == "image/jpeg"
    assert data["size"] == byte_size(context.bytes)
    assert Fixture.read_stored!(context, data) == context.bytes
  end

  test "filters cannot enlarge a previously admitted file beyond its byte limit", context do
    with_mock Pleroma.Upload.Filter, [:passthrough],
      filter: fn _filters, upload ->
        File.write!(upload.tempfile, context.bytes <> "extra")
        {:ok, upload}
      end do
      assert {:error, :file_too_large} =
               Upload.store(Fixture.upload(context), size_limit: byte_size(context.bytes))
    end

    assert File.ls!(context.media) == [".stfolder"]
  end

  test "post-filter avatar MIME rejection leaves an existing good replica untouched", context do
    good = Path.join(context.media, "good.jpg")
    File.write!(good, context.bytes)
    upload = %Upload{id: "fixture", name: "good.jpg", path: "good.jpg", tempfile: context.source}

    with_mock Pleroma.Upload.Filter, [:passthrough],
      filter: fn _filters, value ->
        File.write!(value.tempfile, "this is not an image")
        {:ok, %{value | content_type: "image/jpeg"}}
      end do
      assert {:error, :invalid_image_type} = Upload.store(upload, type: :avatar)
    end

    assert File.read!(good) == context.bytes
  end

  test "successful reencoding publishes final MIME and size instead of stale metadata", context do
    bytes = Fixture.gif_bytes()

    with_mock Pleroma.Upload.Filter, [:passthrough],
      filter: fn _filters, upload ->
        File.write!(upload.tempfile, bytes)
        {:ok, %{upload | content_type: "image/jpeg", size: 1}}
      end do
      assert {:ok, data} = Upload.store(Fixture.upload(context), type: :avatar)
      assert data["mediaType"] == "image/gif"
      assert data["size"] == byte_size(bytes)
      assert Fixture.read_stored!(context, data) == bytes
    end
  end

  test "local filename encoding round trips spaces and literal percent escapes once", context do
    name = "my photo (1)%20.jpg"
    assert {:ok, data} = Upload.store(Fixture.upload(context, name))
    assert Path.basename(Fixture.relative_path!(data)) == name
    assert Fixture.read_stored!(context, data) == context.bytes
  end

  test "client filename traversal is rejected before leaving the media root", context do
    assert {:error, "einval"} = Upload.store(Fixture.upload(context, "../../outside.txt"))
    assert File.ls!(context.media) == [".stfolder"]
    refute File.exists?(Path.join(context.root, "outside.txt"))
  end

  test "distinct Unicode local paths remain distinct opaque byte identities", context do
    composed = "caf" <> <<0xC3, 0xA9>> <> ".jpg"
    decomposed = "cafe" <> <<0xCC, 0x81>> <> ".jpg"

    for name <- [composed, decomposed] do
      upload = %Upload{
        id: "shared",
        name: name,
        path: "shared/" <> name,
        tempfile: context.source
      }

      assert {:ok, data} = Upload.store(upload)
      assert Fixture.relative_path!(data) == "shared/" <> name
      assert Fixture.read_stored!(context, data) == context.bytes
    end

    assert Enum.sort(File.ls!(Path.join(context.media, "shared"))) ==
             Enum.sort([composed, decomposed])
  end

  test "a conflicting upload cannot replace the complete published local file", context do
    upload = %Upload{id: "fixture", name: "good.jpg", path: "good.jpg", tempfile: context.source}
    assert {:ok, original} = Upload.store(upload)
    File.write!(context.source, context.bytes <> "different")
    assert {:error, "eexist"} = Upload.store(upload)
    assert Fixture.read_stored!(context, original) == context.bytes
  end

  test "missing S3 source files return an ordinary error before any request", context do
    upload = %Upload{path: "good.jpg", tempfile: Path.join(context.root, "missing.jpg")}
    assert {:error, "S3 Upload failed"} = S3.put_file(upload)
  end

  test "S3 rejects malformed and private work keys before request dispatch", context do
    for key <- [
          "../good.jpg",
          ".stfolder/x.jpg",
          "a\\b.jpg",
          <<0>>,
          <<255>>,
          String.duplicate("x", 1025)
        ] do
      upload = %Upload{path: key, tempfile: context.source, content_type: "image/jpeg"}
      assert {:error, "S3 Upload failed"} = S3.put_file(upload)
    end
  end

  test "S3 migration accepts only original paths with a lossless legacy key mapping" do
    assert S3.supports_migration_path?("shard/photo-1.jpg")
    refute S3.supports_migration_path?("shard/my photo.jpg")
    refute S3.supports_migration_path?("shard/photo%20.jpg")
    refute S3.supports_migration_path?("shard/caf" <> <<0xC3, 0xA9>> <> ".jpg")
    refute S3.supports_migration_path?(".unfathomably-upload-x")
  end

  test "new S3 uploads return the actual key used by reads and deletion", context do
    owner = self()

    upload = %Upload{
      path: "shared/my photo.jpg",
      tempfile: context.source,
      content_type: "image/jpeg"
    }

    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      send(owner, {:stored_key, String.trim_leading(operation.path, "/")})
      {:ok, :ok}
    end)

    assert {:ok, {:file, key}} = S3.put_file(upload)
    assert_receive {:stored_key, ^key}
    assert {:ok, {:url, url}} = S3.get_file(key)
    assert url == "https://objects.example/fixture-bucket/" <> key

    expect(Pleroma.Uploaders.S3.ExAwsMock, :request, fn operation ->
      assert String.trim_leading(operation.path, "/") == key
      {:ok, %{status_code: 204}}
    end)

    assert S3.delete_file(key) == :ok
  end
end

# end of upload_storage_policy_test.exs
