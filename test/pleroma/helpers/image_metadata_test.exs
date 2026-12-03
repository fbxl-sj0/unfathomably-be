# Unfathomably: image_metadata_test.exs
# Verify confined image command grants and validated optional result contracts.
# Real image decoding remains covered by AnalyzeMetadataTest; this file does
# not assert kernel isolation from mocked commands.

defmodule Pleroma.Helpers.ImageMetadataTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Helpers.ImageMetadata
  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.Upload
  alias Pleroma.Upload.Filter.AnalyzeMetadata

  defp with_packet(packet, callback) do
    with_mock MediaCommand, [:passthrough],
      run_readonly: fn executable, arguments, options ->
        assert executable == "python3"
        assert ["-I", driver, input, tools] = arguments
        assert String.ends_with?(driver, "/priv/media_image.py")
        assert input == "/tmp/image 'quoted'; untouched.png"
        assert {:ok, %{"identify" => %{"path" => identify}}} = Jason.decode(tools)
        assert identify in options[:read_paths]
        assert input in options[:read_paths]
        assert driver in options[:read_paths]
        assert options[:scratch_bytes] == 64 * 1024 * 1024
        assert options[:timeout] == 5_000
        assert options[:max_output_bytes] == 64 * 1024
        {:ok, packet}
      end do
      callback.()
    end
  end

  defp path, do: "/tmp/image 'quoted'; untouched.png"

  test "uses explicit grants and accepts a correctly framed hash" do
    with_packet(~s({"width":20,"height":20,"blurhash":"000000"}), fn ->
      assert {:ok, %{width: 20, height: 20, blurhash: "000000"}} = ImageMetadata.read(path())
    end)
  end

  test "dimensions survive an optional encoder failure" do
    with_packet(~s({"width":1410,"height":2048,"blurhash":null}), fn ->
      upload = %Upload{tempfile: path(), content_type: "image/png"}

      assert {:ok, :filtered, %{width: 1410, height: 2048, blurhash: nil}} =
               AnalyzeMetadata.filter(upload)
    end)
  end

  test "rejects images above the bounded pixel or axis limits" do
    with_packet(
      ~s({"error":"image_dimensions_exceeded","detail":"image_dimensions_exceeded"}),
      fn ->
        upload = %Upload{tempfile: path(), content_type: "image/png"}

        assert {:error, "Image exceeds the server's pixel or dimension limit"} =
                 AnalyzeMetadata.filter(upload)
      end
    )
  end

  test "diagnostic text cannot become a blurhash" do
    with_packet(~s({"width":20,"height":20,"blurhash":"encoder failed"}), fn ->
      assert {:error, :invalid_image_metadata} = ImageMetadata.read(path())
    end)
  end

  test "component flag must match the hash length" do
    with_packet(~s({"width":20,"height":20,"blurhash":"100000"}), fn ->
      assert {:error, :invalid_image_metadata} = ImageMetadata.read(path())
    end)
  end

  test "invalid image dimensions are rejected" do
    with_packet(~s({"width":0,"height":20,"blurhash":null}), fn ->
      assert {:error, :invalid_image_metadata} = ImageMetadata.read(path())
    end)
  end

  test "malformed structured results are rejected" do
    with_packet("not JSON", fn ->
      assert {:error, :invalid_image_metadata} = ImageMetadata.read(path())
    end)
  end

  test "invalid input is a normal error" do
    assert {:error, :invalid_image_path} = ImageMetadata.read(nil)
  end

  test "trusted tool prefixes remain separate arguments" do
    assert {:ok, _resolved, _argv0, ["literal ' value"]} =
             MediaCommand.executable_info("python3", ["literal ' value"])

    assert {:error, :invalid_media_command} = MediaCommand.executable_info("python3", [nil])
  end
end

# end of image_metadata_test.exs
