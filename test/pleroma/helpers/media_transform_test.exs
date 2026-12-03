# Unfathomably BE: media_transform_test.exs
# Exercise actual confined codecs and failure-preserving upload workflows.
# Owns only private fixtures/configuration, never public posts or durable media.

defmodule Pleroma.Helpers.MediaTransformTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.Helpers.MediaTransform
  alias Pleroma.Upload
  alias Pleroma.Upload.Filter
  import Mock

  setup do
    directory = Path.join(System.tmp_dir!(), "uf-transform-test-#{Ecto.UUID.generate()}")
    File.mkdir!(directory)
    input = Path.join(directory, "source with spaces.jpg")
    File.cp!("test/fixtures/image.jpg", input)
    previous = Application.get_env(:mogrify, :mogrify_command)
    Application.delete_env(:mogrify, :mogrify_command)

    on_exit(fn ->
      if is_nil(previous),
        do: Application.delete_env(:mogrify, :mogrify_command),
        else: Application.put_env(:mogrify, :mogrify_command, previous)

      File.rm_rf!(directory)
    end)

    %{directory: directory, input: input}
  end

  defp fake_tool(context, body) do
    executable = Path.join(context.directory, "codec")

    File.write!(
      executable,
      "#!/bin/sh\nset -eu\nfor argument; do target=\"$argument\"; done\n" <> body <> "\n"
    )

    File.chmod!(executable, 0o700)
    Application.put_env(:mogrify, :mogrify_command, path: executable, args: [])
    executable
  end

  test "actual resizing keeps a usable image at the same tempfile", context do
    assert :ok = MediaTransform.mogrify(context.input, [{"resize", "8x8!"}])

    assert {:ok, "8x8"} =
             MediaCommand.run_readonly("identify", ["-format", "%wx%h", context.input],
               read_paths: [context.input]
             )
  end

  test "format conversion does not strand the upload at another filename", context do
    clear_config([Filter.Mogrify, :args], [{"format", "png"}])
    upload = %Upload{tempfile: context.input, content_type: "image/jpeg", name: "source.jpg"}
    assert {:ok, :filtered} = Filter.Mogrify.filter(upload)
    assert <<137, "PNG", 13, 10, 26, 10, _::binary>> = File.read!(context.input)
    assert File.ls!(context.directory) == ["source with spaces.jpg"]
  end

  test "partial codec writes cannot damage the host original", context do
    before = File.read!(context.input)
    fake_tool(context, "printf partial > \"$target\"; exit 7")

    assert {:error, {:media_transform_failed, "codec_failed", 7, _}} =
             MediaTransform.mogrify(context.input, [])

    assert File.read!(context.input) == before
  end

  test "successful diagnostic output cannot corrupt binary results", context do
    fake_tool(context, "printf replacement > \"$target\"; printf diagnostic >&2; printf notice")
    assert :ok = MediaTransform.mogrify(context.input, [])
    assert File.read!(context.input) == "replacement"
  end

  test "zero-byte successful output is rejected", context do
    before = File.read!(context.input)
    fake_tool(context, ": > \"$target\"")

    assert {:error, {:media_transform_failed, "invalid_transform_output", _, _}} =
             MediaTransform.mogrify(context.input, [])

    assert File.read!(context.input) == before
  end

  test "a modifying codec cannot overwrite the host input directly", context do
    before = File.read!(context.input)
    fake_tool(context, "printf forbidden > '#{context.input}'")
    assert {:error, _} = MediaTransform.mogrify(context.input, [])
    assert File.read!(context.input) == before
  end

  test "a modifying codec cannot read an unrelated host file", context do
    secret = Path.join(context.directory, "secret")
    File.write!(secret, "private sentinel")
    before = File.read!(context.input)
    fake_tool(context, "cat '#{secret}' > \"$target\"")
    assert {:error, _} = MediaTransform.mogrify(context.input, [])
    assert File.read!(context.input) == before
  end

  test "a modifying codec cannot create network sockets", context do
    before = File.read!(context.input)
    fake_tool(context, "python3 -I -c 'import socket; socket.socket()'")
    assert {:error, _} = MediaTransform.mogrify(context.input, [])
    assert File.read!(context.input) == before
  end

  test "timeouts preserve the original", context do
    before = File.read!(context.input)

    with_mock MediaCommand, [:passthrough],
      run_readonly_to_device: fn _, _, _, _ -> {:error, :timeout} end do
      assert {:error, :timeout} = MediaTransform.mogrify(context.input, [])
    end

    assert File.read!(context.input) == before
  end

  test "empty streamed output is rejected", context do
    before = File.read!(context.input)

    with_mock MediaCommand, [:passthrough],
      run_readonly_to_device: fn _, _, _, _ -> {:ok, :streamed} end do
      assert {:error, :invalid_transform_output} = MediaTransform.mogrify(context.input, [])
    end

    assert File.read!(context.input) == before
  end

  test "Mogrify argument boundaries and configured command prefixes survive", context do
    Application.put_env(:mogrify, :mogrify_command,
      path: System.find_executable("mogrify"),
      args: ["-quiet"]
    )

    before = File.read!(context.input)

    with_mock MediaCommand, [:passthrough],
      run_readonly_to_device: fn command, args, device, options ->
        assert command == "python3"
        index = Enum.find_index(args, &(&1 == "--"))
        tail = Enum.drop(args, index + 1)
        assert hd(tail) == "-quiet"
        assert ["-annotate", "0", "text with spaces"] in Enum.chunk_every(tail, 3, 1, :discard)
        assert ["-morphology", "Dilate", "Disk"] in Enum.chunk_every(tail, 3, 1, :discard)
        assert options[:scratch_bytes] == 256 * 1024 * 1024
        :ok = IO.binwrite(device, before)
        {:ok, :streamed}
      end do
      assert :ok =
               MediaTransform.mogrify(context.input, [
                 {"annotate", "0 text with spaces"},
                 {"morphology", "Dilate Disk"}
               ])
    end
  end

  test "invalid arguments do not reach a codec", context do
    before = File.read!(context.input)

    for operations <- [
          [{"resize", <<0>>}],
          [{"format", "../escape"}],
          [{:limit, nil}],
          Enum.map(1..129, fn _ -> {"strip", nil} end)
        ] do
      assert {:error, _} = MediaTransform.mogrify(context.input, operations)
    end

    assert File.read!(context.input) == before
  end

  test "configured symlinks retain argv0 without weakening input grants", context do
    link = Path.join(context.directory, "tool-alias")
    File.ln_s!(System.find_executable("mogrify"), link)
    Application.put_env(:mogrify, :mogrify_command, path: link, args: [])
    before = File.read!(context.input)

    with_mock MediaCommand, [:passthrough],
      run_readonly_to_device: fn _, args, device, options ->
        tool = Enum.at(args, Enum.find_index(args, &(&1 == "--tool")) + 1)
        argv0 = Enum.at(args, Enum.find_index(args, &(&1 == "--argv0")) + 1)
        assert argv0 == link
        assert File.lstat!(tool).type == :regular
        assert tool in options[:read_paths]
        refute link in options[:read_paths]
        :ok = IO.binwrite(device, before)
        {:ok, :streamed}
      end do
      assert :ok = MediaTransform.mogrify(context.input, [])
    end
  end

  test "privacy failures propagate through the ordinary upload filter", context do
    before = File.read!(context.input)

    with_mock MediaTransform, [:passthrough],
      run: fn _, :exiftool, arguments ->
        assert Enum.take(arguments, 2) == ["-config", ""]
        {:error, :fixture_failure}
      end do
      upload = %Upload{tempfile: context.input, content_type: "image/jpeg"}
      assert {:error, :fixture_failure} = Filter.Exiftool.StripLocation.filter(upload)
    end

    assert File.read!(context.input) == before
  end

  test "sandbox prerequisite checks do not advertise missing dependencies" do
    with_mock System, [:passthrough],
      find_executable: fn
        "bwrap" -> nil
        command -> :meck.passthrough([command])
      end do
      refute MediaCommand.readonly_dependencies_available?()
      assert :media_sandbox in Pleroma.Helpers.MediaHelper.missing_dependencies()
    end
  end
end

# end of media_transform_test.exs
