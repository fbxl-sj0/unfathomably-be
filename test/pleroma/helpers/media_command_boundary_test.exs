# Unfathomably media_command_boundary_test.exs: Exercise real bounded ports and
# opaque command arguments in private Linux QA. Does not prove OS sandboxing.

defmodule Pleroma.Helpers.MediaCommandBoundaryTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Helpers.MediaCommand

  setup do
    assert {:unix, _} = :os.type()
    :ok
  end

  test "successful command captures its output" do
    assert {:ok, "metadata"} = MediaCommand.run("printf", ["%s", "metadata"])
  end

  test "arguments remain literal rather than being interpreted by a shell" do
    value = "name with spaces; $(printf should-not-run) 'quoted'"
    assert {:ok, ^value} = MediaCommand.run("printf", ["%s", value])
  end

  test "binary output is not forced through UTF-8 decoding" do
    assert {:ok, <<255, 0>>} = MediaCommand.run("printf", ["\\377\\000"])
  end

  test "nonzero command status remains an error" do
    assert {:error, 7} = MediaCommand.run("sh", ["-c", "printf diagnostic >&2; exit 7"])
  end

  test "exactly the output limit is accepted" do
    assert {:ok, "12345678"} =
             MediaCommand.run("printf", ["12345678"], max_output_bytes: 8)
  end

  test "output beyond the configured limit is rejected" do
    assert {:error, :output_too_large} =
             MediaCommand.run("printf", ["123456789"], max_output_bytes: 8)
  end

  test "stderr cannot bypass the captured output limit" do
    assert {:error, :output_too_large} =
             MediaCommand.run("sh", ["-c", "printf 123456789 >&2"], max_output_bytes: 8)
  end

  test "a silent command cannot outlive its timeout" do
    assert {:error, :timeout} = MediaCommand.run("sleep", ["0.3"], timeout: 60)
  end

  test "continuous output cannot reset the wall-clock deadline" do
    assert {:error, :timeout} =
             MediaCommand.run(
               "sh",
               [
                 "-c",
                 "set -e; i=0; while [ $i -lt 12 ]; do printf x; sleep 0.03; i=$((i + 1)); done"
               ],
               timeout: 90
             )
  end

  test "invalid command argument shapes and NUL bytes fail normally" do
    for {executable, arguments, options} <- [
          {nil, [], []},
          {"printf", nil, []},
          {"printf", [1], []},
          {"printf", [<<0>>], []},
          {"printf", [], %{}},
          {"printf", [], [:invalid]}
        ] do
      assert {:error, :invalid_command} = MediaCommand.run(executable, arguments, options)
    end
  end

  test "a missing executable is a normal error" do
    assert {:error, :command_not_found} =
             MediaCommand.run("unfathomably-not-installed-#{Ecto.UUID.generate()}", [])
  end

  test "unrelated caller messages are not consumed" do
    message = {:native_media_unrelated, make_ref()}
    send(self(), message)
    assert {:ok, "ok"} = MediaCommand.run("printf", ["ok"])
    assert_receive ^message
  end

  test "invalid numeric options use bounded defaults" do
    assert {:ok, "ok"} =
             MediaCommand.run("printf", ["ok"], timeout: 0, max_output_bytes: "unbounded")
  end

  test "a missing independent watchdog does not start an unbounded command" do
    with_mock System, [:passthrough],
      find_executable: fn
        "timeout" -> nil
        "gtimeout" -> nil
        command -> :meck.passthrough([command])
      end do
      assert {:error, :timeout_guard_not_found} = MediaCommand.run("printf", ["unbounded"])
      refute MediaCommand.timeout_available?()
    end
  end

  test "the watchdog terminates a silent decoder that ignores TERM" do
    directory =
      Path.join(System.tmp_dir!(), "unfathomably-native-watchdog-#{Ecto.UUID.generate()}")

    File.mkdir_p!(directory)
    on_exit(fn -> File.rm_rf!(directory) end)
    pid_path = Path.join(directory, "pid")

    assert {:error, :timeout} =
             MediaCommand.run(
               "sh",
               [
                 "-c",
                 "printf '%s' $$ > '#{pid_path}'; trap '' TERM; while :; do :; done"
               ],
               timeout: 90
             )

    pid = pid_path |> File.read!() |> String.trim() |> String.to_integer()
    assert decoder_stopped?(pid, 25), "decoder survived the independent watchdog"
  end

  defp decoder_stopped?(pid, attempts) do
    case File.read("/proc/#{pid}/stat") do
      {:error, :enoent} ->
        true

      {:ok, stat} ->
        if Regex.match?(~r/\) [ZX] /, stat) do
          true
        else
          if attempts > 0 do
            Process.sleep(20)
            decoder_stopped?(pid, attempts - 1)
          else
            false
          end
        end
    end
  end
end

# End of media_command_boundary_test.exs
