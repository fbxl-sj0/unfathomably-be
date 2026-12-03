# Unfathomably local upload reuse
# File: local_store_reuse_test.exs
# Purpose: Prove that verified duplicates do not need a temporary media copy.
# Uses private fixtures and synchronous File mocks, never production media roots.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Uploaders.LocalStoreReuseTest do
  use ExUnit.Case
  import Mock
  alias Pleroma.Uploaders.LocalMigration
  alias Pleroma.Uploaders.LocalStore

  setup do
    base = Path.expand(System.tmp_dir!())
    fixture = Path.join(base, "unfathomably-reuse-#{System.unique_integer([:positive])}")
    root = Path.join(fixture, "media")
    File.mkdir_p!(root)
    source = Path.join(fixture, "source.bin")
    File.write!(source, :binary.copy("actual-current-bytes", 8_000))

    on_exit(fn ->
      unless Path.dirname(fixture) == base and
               String.starts_with?(Path.basename(fixture), "unfathomably-reuse-"),
             do: raise("Refusing cleanup outside private reuse fixture")

      File.rm_rf!(fixture)
    end)

    {:ok, root: root, source: source}
  end

  @tag :duplicate_staging_baseline
  test "an identical winner succeeds even when staging writes are unavailable", context do
    destination = Path.join(context.root, "file.bin")
    File.cp!(context.source, destination)
    inode = File.stat!(destination).inode

    with_mock File, [:passthrough], open: &read_only_open/2 do
      assert LocalStore.put_file(context.root, "file.bin", context.source) == :ok
    end

    assert File.stat!(destination).inode == inode
    assert File.ls!(context.root) == ["file.bin"]
  end

  test "a same-sized conflict is rejected without a staging write", context do
    destination = Path.join(context.root, "file.bin")
    size = File.stat!(context.source).size
    File.write!(destination, :binary.copy("x", size))

    with_mock File, [:passthrough], open: &read_only_open/2 do
      assert LocalStore.put_file(context.root, "file.bin", context.source) == {:error, :eexist}
    end

    assert File.read!(destination) == :binary.copy("x", size)
  end

  test "missing winners still require successful atomic staging", context do
    with_mock File, [:passthrough], open: &read_only_open/2 do
      assert LocalStore.put_file(context.root, "file.bin", context.source) == {:error, :enospc}
    end

    assert File.ls!(context.root) == []
  end

  test "failed restoration preserves both the replacement and the private source", context do
    File.write!(context.source, "original")
    File.cp!(context.source, Path.join(context.root, "file.bin"))
    source = Path.join(context.root, "file.bin")
    owner = self()

    callback = fn entry ->
      File.write!(entry.source, "modified")
      :ok
    end

    rename = fn from, to ->
      result = :meck.passthrough([from, to])
      if from == source and result == :ok, do: File.write!(from, "newer public file")
      result
    end

    report = fn event -> send(owner, {:migration_event, event}) end

    with_mock File, [:passthrough], rename: rename do
      assert {:ok, %{failed: 1, migrated: 0}} =
               LocalMigration.run(context.root, callback, delete: true, report: report)
    end

    assert_received {:migration_event, %{reason: {:retained_source, private}}}
    assert File.read!(source) == "newer public file"
    assert File.read!(private) == "modified"
    assert String.starts_with?(Path.basename(Path.dirname(private)), ".unfathomably-migration-")
  end

  test "migration recovery names cannot be published or deleted as media", context do
    for path <- [
          ".unfathomably-migration-reserved",
          "nested/.unfathomably-migration-reserved/file.bin"
        ] do
      assert LocalStore.put_file(context.root, path, context.source) == {:error, :einval}
      assert LocalStore.delete_file(context.root, path) == {:error, :einval}
    end
  end

  defp read_only_open(file, modes) do
    if :write in modes, do: {:error, :enospc}, else: :meck.passthrough([file, modes])
  end
end

# end of local_store_reuse_test.exs
