# Unfathomably BE: atomic_media_file_test.exs
# Exercise real private files, competing edits and injected commit failures.
# Does not execute codecs or touch durable media or production services.

defmodule Pleroma.Helpers.AtomicMediaFileTest do
  use ExUnit.Case, async: false

  alias Pleroma.Helpers.AtomicMediaFile
  import Mock

  setup do
    directory = Path.join(System.tmp_dir!(), "uf-atomic-#{Ecto.UUID.generate()}")
    File.mkdir!(directory)
    input = Path.join(directory, "original.bin")
    File.write!(input, "original")
    File.chmod!(input, 0o640)
    on_exit(fn -> File.rm_rf!(directory) end)
    %{directory: directory, input: input}
  end

  test "successful replacement is atomic and preserves ordinary access", context do
    before = File.stat!(context.input)
    assert :ok = AtomicMediaFile.replace(context.input, fn -> {:ok, "replacement"} end)
    after_stat = File.stat!(context.input)
    assert File.read!(context.input) == "replacement"
    assert before.inode != after_stat.inode

    assert {before.uid, before.gid, Bitwise.band(before.mode, 0o777)} ==
             {after_stat.uid, after_stat.gid, Bitwise.band(after_stat.mode, 0o777)}

    assert File.ls!(context.directory) == ["original.bin"]
  end

  test "codec failure leaves the original unchanged", context do
    assert {:error, :fixture_failure} =
             AtomicMediaFile.replace(context.input, fn -> {:error, :fixture_failure} end)

    assert File.read!(context.input) == "original"
    assert File.ls!(context.directory) == ["original.bin"]
  end

  test "empty output is never committed", context do
    assert {:error, :invalid_transform_output} =
             AtomicMediaFile.replace(context.input, fn -> {:ok, <<>>} end)

    assert File.read!(context.input) == "original"
  end

  test "malformed callback results are errors", context do
    for result <- [:ok, :error, {:ok, nil}, {:ok, 3}] do
      assert {:error, _} = AtomicMediaFile.replace(context.input, fn -> result end)
      assert File.read!(context.input) == "original"
    end
  end

  test "the original size is bounded before invoking a callback", context do
    assert {:error, :transform_input_too_large} =
             AtomicMediaFile.replace(context.input, fn -> flunk("must not run") end, max_bytes: 4)
  end

  test "oversized results are not committed", context do
    File.write!(context.input, "one")

    assert {:error, :transform_output_too_large} =
             AtomicMediaFile.replace(context.input, fn -> {:ok, "12345"} end, max_bytes: 4)

    assert File.read!(context.input) == "one"
  end

  test "optimization may keep a smaller original", context do
    assert :ok =
             AtomicMediaFile.replace(context.input, fn -> {:ok, "a larger replacement"} end,
               only_smaller: true
             )

    assert File.read!(context.input) == "original"
  end

  test "mandatory edits are not skipped merely because output grew", context do
    assert :ok = AtomicMediaFile.replace(context.input, fn -> {:ok, "mandatory new bytes"} end)
    assert File.read!(context.input) == "mandatory new bytes"
  end

  test "an equal-size edit is still committed by default", context do
    assert :ok = AtomicMediaFile.replace(context.input, fn -> {:ok, "modified"} end)
    assert File.read!(context.input) == "modified"
  end

  test "callback exceptions preserve the original", context do
    assert {:error, {:transform_exception, "fixture exception"}} =
             AtomicMediaFile.replace(context.input, fn -> raise "fixture exception" end)

    assert File.read!(context.input) == "original"
  end

  test "a competing edit is not overwritten", context do
    assert {:error, :transform_input_changed} =
             AtomicMediaFile.replace(context.input, fn ->
               File.write!(context.input, "external")
               {:ok, "replacement"}
             end)

    assert File.read!(context.input) == "external"
  end

  test "a removed original is not recreated", context do
    assert {:error, :transform_input_changed} =
             AtomicMediaFile.replace(context.input, fn ->
               File.rm!(context.input)
               {:ok, "replacement"}
             end)

    refute File.exists?(context.input)
  end

  test "symlinks are not treated as worker-owned originals", context do
    link = Path.join(context.directory, "link")
    File.ln_s!(context.input, link)

    assert {:error, :invalid_transform_input} =
             AtomicMediaFile.replace(link, fn -> flunk("must not run") end)

    assert File.read!(context.input) == "original"
  end

  test "directories are rejected", context do
    assert {:error, :invalid_transform_input} =
             AtomicMediaFile.replace(context.directory, fn -> flunk("must not run") end)
  end

  test "missing originals return ordinary file errors", context do
    assert {:error, :enoent} =
             AtomicMediaFile.replace(Path.join(context.directory, "absent"), fn ->
               flunk("must not run")
             end)
  end

  test "failed rename preserves bytes and removes the staging file", context do
    with_mock File, [:passthrough],
      rename: fn source, destination ->
        if destination == context.input,
          do: {:error, :eacces},
          else: :meck.passthrough([source, destination])
      end do
      assert {:error, :eacces} =
               AtomicMediaFile.replace(context.input, fn -> {:ok, "replacement"} end)
    end

    assert File.read!(context.input) == "original"
    assert File.ls!(context.directory) == ["original.bin"]
  end

  test "an edit during candidate writing is detected before rename", context do
    with_mock IO, [:passthrough],
      binwrite: fn device, output ->
        File.write!(context.input, "external")
        :meck.passthrough([device, output])
      end do
      assert {:error, :transform_input_changed} =
               AtomicMediaFile.replace(context.input, fn -> {:ok, "replacement"} end)
    end

    assert File.read!(context.input) == "external"
    assert File.ls!(context.directory) == ["original.bin"]
  end
end

# end of atomic_media_file_test.exs
