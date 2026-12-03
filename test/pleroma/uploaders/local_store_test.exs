# Unfathomably local media storage
# File: local_store_test.exs
# Purpose: Exercise filesystem publication, collision and confinement contracts.
# Responsibilities: Use private temporary roots and concurrent fixture writers.
# This file does not mutate production media or prove cross-node replication.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Uploaders.LocalStoreTest do
  use ExUnit.Case, async: true

  alias Pleroma.Uploaders.LocalStore

  setup do
    temporary_root = Path.expand(System.tmp_dir!())

    case_root =
      Path.join(temporary_root, "unfathomably-local-store-#{System.unique_integer([:positive])}")

    root = Path.join(case_root, "media")
    source = Path.join(case_root, "source.bin")
    File.mkdir_p!(root)
    File.write!(source, "complete media")

    on_exit(fn ->
      unless Path.dirname(case_root) == temporary_root and
               String.starts_with?(Path.basename(case_root), "unfathomably-local-store-") do
        raise "Refusing cleanup outside the private fixture root"
      end

      File.rm_rf!(case_root)
    end)

    {:ok, root: root, source: source, case_root: case_root}
  end

  test "publishes complete nested media and removes its staging name", %{
    root: root,
    source: source
  } do
    contents = :binary.copy("abc123", 30_000)
    File.write!(source, contents)
    assert LocalStore.put_file(root, "ab/cd/media.bin", source) == :ok
    assert File.read!(Path.join(root, "ab/cd/media.bin")) == contents
    assert File.ls!(Path.join(root, "ab/cd")) == ["media.bin"]
    assert File.read!(source) == contents
  end

  test "preserves the complete empty-file contract", %{root: root, source: source} do
    File.write!(source, "")
    assert LocalStore.put_file(root, "empty.bin", source) == :ok
    assert File.read!(Path.join(root, "empty.bin")) == ""
  end

  test "accepts identical existing data without replacing its inode", %{
    root: root,
    source: source
  } do
    assert LocalStore.put_file(root, "media.bin", source) == :ok
    destination = Path.join(root, "media.bin")
    before = File.stat!(destination)
    assert LocalStore.put_file(root, "media.bin", source) == :ok
    assert File.stat!(destination).inode == before.inode
    assert File.ls!(root) == ["media.bin"]
  end

  test "does not silently accept same-size conflicting content", %{root: root, source: source} do
    File.write!(Path.join(root, "media.bin"), "different data")
    assert File.stat!(source).size == File.stat!(Path.join(root, "media.bin")).size
    assert LocalStore.put_file(root, "media.bin", source) == {:error, :eexist}
    assert File.read!(Path.join(root, "media.bin")) == "different data"
    assert File.ls!(root) == ["media.bin"]
  end

  test "reports a partial historical file without clobbering it", %{root: root, source: source} do
    File.write!(Path.join(root, "media.bin"), "partial")
    assert LocalStore.put_file(root, "media.bin", source) == {:error, :eexist}
    assert File.read!(Path.join(root, "media.bin")) == "partial"
    assert File.ls!(root) == ["media.bin"]
  end

  test "rejects a directory destination", %{root: root, source: source} do
    File.mkdir!(Path.join(root, "media.bin"))
    assert LocalStore.put_file(root, "media.bin", source) == {:error, :eisdir}
    assert File.ls!(root) == ["media.bin"]
  end

  test "returns a normal error for a vanished source", %{root: root, source: source} do
    File.rm!(source)
    assert LocalStore.put_file(root, "media.bin", source) == {:error, :enoent}
    assert File.ls!(root) == []
  end

  test "returns a normal error for a non-file source", %{root: root, case_root: case_root} do
    assert LocalStore.put_file(root, "media.bin", case_root) == {:error, :eisdir}
    assert File.ls!(root) == []
  end

  test "does not follow a source symlink", %{root: root, source: source, case_root: case_root} do
    link = Path.join(case_root, "linked-source")
    File.ln_s!(source, link)
    assert LocalStore.put_file(root, "media.bin", link) == {:error, :eloop}
    assert File.ls!(root) == []
  end

  test "rejects a non-directory parent", %{root: root, source: source} do
    File.write!(Path.join(root, "parent"), "keep")
    assert LocalStore.put_file(root, "parent/media.bin", source) == {:error, :enotdir}
    assert File.read!(Path.join(root, "parent")) == "keep"
  end

  test "does not follow a parent directory symlink", %{
    root: root,
    source: source,
    case_root: case_root
  } do
    outside = Path.join(case_root, "outside")
    File.mkdir!(outside)
    File.ln_s!(outside, Path.join(root, "linked"))
    assert LocalStore.put_file(root, "linked/media.bin", source) == {:error, :enotdir}
    assert File.ls!(outside) == []
  end

  test "does not follow or replace a destination symlink", %{
    root: root,
    source: source,
    case_root: case_root
  } do
    outside = Path.join(case_root, "outside.bin")
    File.write!(outside, "retain")
    File.ln_s!(outside, Path.join(root, "media.bin"))
    assert LocalStore.put_file(root, "media.bin", source) == {:error, :eloop}
    assert File.read!(outside) == "retain"
    assert File.lstat!(Path.join(root, "media.bin")).type == :symlink
  end

  test "concurrent identical writers share one complete winner", %{root: root, source: source} do
    contents = :binary.copy("abcdefgh", 32_768)
    File.write!(source, contents)

    results =
      1..16
      |> Task.async_stream(fn _index -> LocalStore.put_file(root, "shared/media.bin", source) end,
        max_concurrency: 8,
        timeout: 30_000
      )
      |> Enum.to_list()

    assert Enum.all?(results, &(&1 == {:ok, :ok}))
    assert File.read!(Path.join(root, "shared/media.bin")) == contents
    assert File.ls!(Path.join(root, "shared")) == ["media.bin"]
  end

  test "competing distinct writers cannot overwrite the winning file", %{
    root: root,
    source: source,
    case_root: case_root
  } do
    other = Path.join(case_root, "other.bin")
    File.write!(other, "second winner")

    results =
      [source, other]
      |> Task.async_stream(&LocalStore.put_file(root, "media.bin", &1), max_concurrency: 2)
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.sort(results) == Enum.sort([:ok, {:error, :eexist}])
    assert File.read!(Path.join(root, "media.bin")) in ["complete media", "second winner"]
    assert File.ls!(root) == ["media.bin"]
  end

  for path <- [
        "",
        ".",
        "..",
        "../outside.bin",
        "nested/../outside.bin",
        "./media.bin",
        "/outside.bin",
        "nested//media.bin",
        "nested/",
        "nested\\media.bin",
        "nul\0file",
        ".unfathomably-upload-reserved",
        "nested/.unfathomably-upload-reserved"
      ] do
    test "rejects unsafe upload path #{inspect(path)}", %{root: root, source: source} do
      assert LocalStore.put_file(root, unquote(path), source) == {:error, :einval}
      assert File.ls!(root) == []
    end

    test "rejects unsafe deletion path #{inspect(path)}", %{root: root} do
      assert LocalStore.delete_file(root, unquote(path)) == {:error, :einval}
    end
  end

  test "rejects malformed storage and source inputs", %{root: root, source: source} do
    assert LocalStore.put_file(nil, "media.bin", source) == {:error, :einval}
    assert LocalStore.put_file("", "media.bin", source) == {:error, :einval}
    assert LocalStore.put_file(root, nil, source) == {:error, :einval}
    assert LocalStore.put_file(root, "media.bin", nil) == {:error, :einval}
  end

  test "deletes an owned regular media file", %{root: root, source: source} do
    assert LocalStore.put_file(root, "nested/media.bin", source) == :ok
    assert LocalStore.delete_file(root, "nested/media.bin") == :ok
    assert LocalStore.delete_file(root, "nested/media.bin") == :ok
    refute File.exists?(Path.join(root, "nested/media.bin"))
  end

  test "does not traverse symlink directories during deletion", %{
    root: root,
    case_root: case_root
  } do
    outside = Path.join(case_root, "outside")
    File.mkdir!(outside)
    File.write!(Path.join(outside, "media.bin"), "keep")
    File.ln_s!(outside, Path.join(root, "linked"))
    assert LocalStore.delete_file(root, "linked/media.bin") == {:error, :enotdir}
    assert File.read!(Path.join(outside, "media.bin")) == "keep"
  end

  test "rejects symlinks but accepts absent targets beneath an available root", %{
    root: root,
    source: source
  } do
    File.ln_s!(source, Path.join(root, "linked.bin"))
    assert LocalStore.delete_file(root, "linked.bin") == {:error, :eloop}
    assert LocalStore.delete_file(root, "missing.bin") == :ok
    assert File.read!(source) == "complete media"
  end

  test "missing nested parents are already absent media", %{root: root} do
    assert LocalStore.delete_file(root, "missing/parents/media.bin") == :ok
    assert File.ls!(root) == []
  end

  test "unavailable roots are not successful deletion", %{root: root, source: source} do
    File.rmdir!(root)
    assert LocalStore.delete_file(root, "missing.bin") == {:error, :enoent}
    assert LocalStore.delete_file(source, "missing.bin") == {:error, :enotdir}
  end

  test "concurrent cleanup accepts the already removed winner", %{root: root, source: source} do
    assert LocalStore.put_file(root, "media.bin", source) == :ok

    results =
      1..8
      |> Task.async_stream(fn _ -> LocalStore.delete_file(root, "media.bin") end,
        max_concurrency: 4
      )
      |> Enum.to_list()

    assert Enum.all?(results, &(&1 == {:ok, :ok}))
    refute File.exists?(Path.join(root, "media.bin"))
  end

  test "an operator-configured root symlink retains idempotent deletion", %{
    root: root,
    source: source,
    case_root: case_root
  } do
    alias_root = Path.join(case_root, "configured-root")
    File.ln_s!(root, alias_root)
    assert LocalStore.put_file(alias_root, "media.bin", source) == :ok
    assert LocalStore.delete_file(alias_root, "media.bin") == :ok
    assert LocalStore.delete_file(alias_root, "media.bin") == :ok
    assert File.read!(source) == "complete media"
  end
end

# End of local_store_test.exs
