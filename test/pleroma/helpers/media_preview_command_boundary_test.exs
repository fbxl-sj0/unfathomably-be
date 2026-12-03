# Unfathomably media_preview_command_boundary_test.exs: Check fetched preview
# status, worker deadlines, private temporary input and deterministic cleanup.
# Uses controlled fixtures and private subprocesses, not remote media or jobs.

defmodule Pleroma.Helpers.MediaPreviewCommandBoundaryTest do
  use ExUnit.Case, async: false

  import Mock
  import Mox

  alias Pleroma.Config
  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.Helpers.MediaHelper

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    assert {:unix, _} = :os.type()
    original = Application.get_env(:pleroma, :media_preview_proxy)
    directory = Path.join(System.tmp_dir!(), "unfathomably-native-media-#{Ecto.UUID.generate()}")
    File.mkdir_p!(directory)
    cache = start_supervised!({Agent, fn -> MapSet.new() end})

    stub(Pleroma.CachexMock, :exists?, fn :failed_media_helper_cache, key ->
      {:ok, Agent.get(cache, &MapSet.member?(&1, key))}
    end)

    stub(Pleroma.CachexMock, :put, fn :failed_media_helper_cache, key, true ->
      Agent.update(cache, &MapSet.put(&1, key))
      {:ok, true}
    end)

    Config.put([:media_preview_proxy, :operation_timeout], 1_000)

    on_exit(fn ->
      if is_nil(original),
        do: Application.delete_env(:pleroma, :media_preview_proxy),
        else: Application.put_env(:pleroma, :media_preview_proxy, original)

      File.rm_rf!(directory)
    end)

    %{directory: directory, url: "https://native144.invalid/#{Ecto.UUID.generate()}"}
  end

  defp processor(directory, body, header \\ "#!/bin/sh\nset -eu\n") do
    executable = Path.join(directory, "processor")
    File.write!(executable, header <> body <> "\n")
    File.chmod!(executable, 0o700)
    executable
  end

  defp with_processor(executable, status, fun) do
    owner = self()

    with_mocks [
      {System, [:passthrough],
       [
         find_executable: fn
           "ffmpeg" -> executable
           command -> :meck.passthrough([command])
         end
       ]},
      {MediaCommand, [:passthrough],
       [
         run_readonly: fn command, args, options ->
           [input] = Keyword.fetch!(options, :read_paths)
           assert Keyword.fetch!(options, :scratch_bytes) == 64 * 1024 * 1024
           whitelist = Enum.find_index(args, &(&1 == "-protocol_whitelist"))
           assert Enum.at(args, whitelist + 1) == "file,pipe"
           send(owner, {:decoder_input, input, Bitwise.band(File.stat!(input).mode, 0o777)})
           :meck.passthrough([command, args, options])
         end
       ]},
      {Pleroma.HTTP, [],
       [get: fn _, _, _ -> {:ok, %Tesla.Env{status: status, body: "native media input"}} end]}
    ] do
      fun.()
    end
  end

  @tag :native_144_baseline
  test "preview output cannot keep renewing the operation timeout", context do
    Config.put([:media_preview_proxy, :operation_timeout], 90)

    executable =
      processor(
        context.directory,
        "import sys,time\nfor _ in range(12):\n sys.stdout.write('x'); sys.stdout.flush(); time.sleep(0.03)",
        "#!#{System.find_executable("python3")}\n"
      )

    with_processor(executable, 200, fn ->
      assert {:error, :timeout} = MediaHelper.video_framegrab(context.url)
    end)
  end

  @tag :native_144_baseline
  test "an unsuccessful HTTP body is not passed to the decoder", context do
    marker = Path.join(context.directory, "started")
    executable = processor(context.directory, "printf started > '#{marker}'; printf preview")

    with_processor(executable, 404, fn ->
      assert {:error, {:http_status, 404}} = MediaHelper.video_framegrab(context.url)
      refute File.exists?(marker)
      refute_received {:decoder_input, _, _}
      assert MediaHelper.preview_failed?(context.url)
    end)
  end

  test "temporary preview input is private and removed after success", context do
    executable = processor(context.directory, "printf preview")

    with_processor(executable, 200, fn ->
      assert {:ok, "preview"} = MediaHelper.video_framegrab(context.url)
      assert_receive {:decoder_input, input_path, 0o600}
      refute File.exists?(input_path)
    end)
  end

  test "temporary input is removed and failure cached after excessive output", context do
    Config.put([:media_preview_proxy, :max_output_bytes], 4)

    executable = processor(context.directory, "printf 12345")

    with_processor(executable, 200, fn ->
      assert {:error, :output_too_large} = MediaHelper.video_framegrab(context.url)
      assert_receive {:decoder_input, input_path, 0o600}
      refute File.exists?(input_path)
      assert MediaHelper.preview_failed?(context.url)
    end)
  end

  test "empty successful decoder output remains a failed preview", context do
    executable = processor(context.directory, "exit 0")

    with_processor(executable, 200, fn ->
      assert {:error, :empty_preview} = MediaHelper.video_framegrab(context.url)
      assert MediaHelper.preview_failed?(context.url)
    end)
  end

  test "a failed decoder retains its exit status", context do
    executable = processor(context.directory, "exit 7")

    with_processor(executable, 200, fn ->
      assert {:error, 7} = MediaHelper.video_framegrab(context.url)
      assert MediaHelper.preview_failed?(context.url)
    end)
  end

  test "a real image preview returns usable PNG bytes", context do
    Config.put([:media_preview_proxy, :operation_timeout], 3_000)
    body = File.read!("test/fixtures/image.jpg")

    with_mock Pleroma.HTTP, get: fn _, _, _ -> {:ok, %Tesla.Env{status: 200, body: body}} end do
      assert {:ok, <<137, "PNG", 13, 10, 26, 10, _::binary>> = output} =
               MediaHelper.image_resize(context.url, %{
                 max_width: 40,
                 max_height: 40,
                 format: "png"
               })

      assert byte_size(output) > 8
    end
  end

  for {name, duration} <- [{"ordinary", "2"}, {"subsecond", "0.2"}] do
    test "a real #{name} video produces a JPEG poster", context do
      Config.put([:media_preview_proxy, :operation_timeout], 3_000)
      video = Path.join(context.directory, "fixture.mp4")

      assert {:ok, _} =
               MediaCommand.run("ffmpeg", [
                 "-v",
                 "error",
                 "-f",
                 "lavfi",
                 "-i",
                 "color=c=red:s=32x32:d=#{unquote(duration)}",
                 "-an",
                 "-threads",
                 "1",
                 "-c:v",
                 "mpeg4",
                 "-y",
                 video
               ])

      body = File.read!(video)

      with_mock Pleroma.HTTP, get: fn _, _, _ -> {:ok, %Tesla.Env{status: 200, body: body}} end do
        assert {:ok, <<255, 216, _::binary>> = output} = MediaHelper.video_framegrab(context.url)
        assert byte_size(output) > 16
      end
    end
  end

  test "empty first-frame retries cannot renew the workflow deadline", context do
    calls =
      start_supervised!(
        Supervisor.child_spec(
          {Agent, fn -> %{calls: 0, prepares: 0, input: nil} end},
          id: :preview_deadline
        )
      )

    Config.put([:media_preview_proxy, :operation_timeout], 1_000)

    with_mocks [
      {Pleroma.HTTP, [],
       [
         get: fn _, _, _ ->
           {:ok, %Tesla.Env{status: 200, body: "native media input"}}
         end
       ]},
      {MediaCommand, [:passthrough],
       [
         run_readonly: fn _, _, options ->
           [input] = Keyword.fetch!(options, :read_paths)

           {count, first_input} =
             Agent.get_and_update(calls, fn state ->
               {{state.calls, state.input},
                %{state | calls: state.calls + 1, input: state.input || input}}
             end)

           case count do
             0 ->
               assert options[:timeout] <= 920
               Process.sleep(80)
               {:ok, <<>>}

             1 ->
               assert input == first_input
               assert options[:timeout] > 0
               assert options[:timeout] <= 840
               {:error, :timeout}
           end
         end
       ]},
      {Pleroma.Helpers.QtFastStart, [:passthrough],
       [
         fix: fn body ->
           Agent.update(calls, &%{&1 | prepares: &1.prepares + 1})
           Process.sleep(80)
           body
         end
       ]}
    ] do
      assert {:error, :timeout} = MediaHelper.video_framegrab(context.url)
      assert MediaHelper.preview_failed?(context.url)
      assert %{calls: 2, prepares: 1, input: input} = Agent.get(calls, & &1)
      refute File.exists?(input)
    end
  end
end

# End of media_preview_command_boundary_test.exs
