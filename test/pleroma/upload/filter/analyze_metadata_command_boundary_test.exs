# Unfathomably analyze_metadata_command_boundary_test.exs: Check optional
# video/audio metadata parsing and bounded-command failure contracts.
# Does not prove real codec interoperability or operating-system isolation.

defmodule Pleroma.Upload.Filter.AnalyzeMetadataCommandBoundaryTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.Upload
  alias Pleroma.Upload.Filter.AnalyzeMetadata

  setup do
    directory =
      Path.join(System.tmp_dir!(), "unfathomably-native-metadata-#{Ecto.UUID.generate()}")

    File.mkdir_p!(directory)
    file = Path.join(directory, "input with spaces")
    File.write!(file, "123")
    on_exit(fn -> File.rm_rf!(directory) end)
    %{media_file: file}
  end

  defp upload(file, type), do: %Upload{tempfile: file, content_type: type}

  defp with_probe(result, fun) do
    with_mocks [
      {System, [:passthrough],
       [
         find_executable: fn
           "ffprobe" -> "/native144/ffprobe"
           command -> :meck.passthrough([command])
         end
       ]},
      {MediaCommand, [],
       [
         run_readonly: fn _, args, options ->
           assert Keyword.fetch!(options, :read_paths) == [List.last(args)]

           assert Enum.chunk_every(args, 2, 1, :discard)
                  |> Enum.member?(["-protocol_whitelist", "file,pipe"])

           fun.({:arguments, args})
           result
         end
       ]}
    ] do
      fun.(:run)
    end
  end

  defp video(file, result) do
    with_probe(result, fn
      {:arguments, args} ->
        assert Enum.chunk_every(args, 2, 1, :discard) |> Enum.member?(["-select_streams", "v:0"])
        assert Enum.at(args, -1) == file

      :run ->
        AnalyzeMetadata.filter(upload(file, "video/mp4"))
    end)
  end

  test "video dimensions come from validated stream JSON", %{media_file: file} do
    assert {:ok, :filtered, %Upload{width: 1920, height: 1080}} =
             video(file, {:ok, ~s({"streams":[{"width":1920,"height":1080}]})})
  end

  test "extra stream records do not become a combined width string", %{media_file: file} do
    assert {:ok, :filtered, %Upload{width: 640, height: 480}} =
             video(
               file,
               {:ok, ~s({"streams":[{"width":640,"height":480},{"width":32,"height":32}]})}
             )
  end

  test "malformed JSON is an optional metadata failure", %{media_file: file} do
    # Malformed output remains optional. Assert the contextual JSON failure,
    # not the old CSV path's generic conversion exception diagnostic.
    with_mocks [
      {System, [:passthrough],
       [
         find_executable: fn
           "ffprobe" -> "/native144/ffprobe"
           command -> :meck.passthrough([command])
         end,
         cmd: fn _, _ -> {"not JSON", 0} end
       ]},
      {MediaCommand, [], [run_readonly: fn _, _, _ -> {:ok, "not JSON"} end]}
    ] do
      assert capture_log(fn ->
               assert {:ok, :noop} = AnalyzeMetadata.filter(upload(file, "video/mp4"))
             end) =~ "video metadata failed"
    end
  end

  test "missing dimensions do not raise", %{media_file: file} do
    assert capture_log(fn -> assert {:ok, :noop} = video(file, {:ok, ~s({"streams":[{}]})}) end) =~
             "invalid_video_metadata"
  end

  test "string dimensions are not silently coerced", %{media_file: file} do
    capture_log(fn ->
      assert {:ok, :noop} = video(file, {:ok, ~s({"streams":[{"width":"640","height":480}]})})
    end)
  end

  test "zero and negative dimensions are rejected", %{media_file: file} do
    capture_log(fn ->
      assert {:ok, :noop} = video(file, {:ok, ~s({"streams":[{"width":0,"height":-1}]})})
    end)
  end

  test "noninteger dimensions are rejected", %{media_file: file} do
    capture_log(fn ->
      assert {:ok, :noop} = video(file, {:ok, ~s({"streams":[{"width":640.5,"height":480}]})})
    end)
  end

  test "an empty video stream list is a normal failure", %{media_file: file} do
    capture_log(fn -> assert {:ok, :noop} = video(file, {:ok, ~s({"streams":[]})}) end)
  end

  test "a video decoder timeout does not reject the upload", %{media_file: file} do
    assert capture_log(fn -> assert {:ok, :noop} = video(file, {:error, :timeout}) end) =~
             ":timeout"
  end

  test "a missing video probe does not reject the upload", %{media_file: file} do
    with_mock System, [:passthrough],
      find_executable: fn
        "ffprobe" -> nil
        command -> :meck.passthrough([command])
      end do
      assert capture_log(fn ->
               assert {:ok, :noop} = AnalyzeMetadata.filter(upload(file, "video/mp4"))
             end) =~ "command_not_found"
    end
  end

  test "audio duration and bitrate keep their wire representation", %{media_file: file} do
    with_probe({:ok, ~s({"format":{"duration":"1.5","bit_rate":"24"}})}, fn
      {:arguments, args} ->
        assert Enum.at(args, -1) == file

      :run ->
        assert {:ok, :filtered, %Upload{duration: "PT1.5S", bitrate: 24, size: 3}} =
                 AnalyzeMetadata.filter(upload(file, "audio/ogg"))
    end)
  end

  test "audio bitrate can use the local size when the probe omits it", %{media_file: file} do
    with_probe({:ok, ~s({"format":{"duration":"1.5"}})}, fn
      {:arguments, _} ->
        :ok

      :run ->
        assert {:ok, :filtered, %Upload{duration: "PT1.5S", bitrate: 16}} =
                 AnalyzeMetadata.filter(upload(file, "audio/ogg"))
    end)
  end

  test "an audio decoder timeout remains an optional metadata failure", %{media_file: file} do
    with_probe({:error, :timeout}, fn
      {:arguments, _} ->
        :ok

      :run ->
        assert capture_log(fn ->
                 assert {:ok, :noop} = AnalyzeMetadata.filter(upload(file, "audio/ogg"))
               end) =~ ":timeout"
    end)
  end

  test "malformed audio duration does not create invalid duration fields", %{media_file: file} do
    with_probe({:ok, ~s({"format":{"duration":"not a duration"}})}, fn
      {:arguments, _} ->
        :ok

      :run ->
        assert capture_log(fn ->
                 assert {:ok, :noop} = AnalyzeMetadata.filter(upload(file, "audio/ogg"))
               end) =~ "invalid_duration"
    end)
  end
end

# End of analyze_metadata_command_boundary_test.exs
