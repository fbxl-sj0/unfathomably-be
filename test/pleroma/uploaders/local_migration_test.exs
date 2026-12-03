# Unfathomably local media migration
# File: local_migration_test.exs
# Purpose: Exercise source lifetime and filesystem namespaces in private fixtures.
# Does not configure real uploaders, contact cloud storage or mutate production.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Uploaders.LocalMigrationTest do
  use ExUnit.Case, async: true
  alias Pleroma.Uploaders.LocalMigration
  alias Pleroma.Uploaders.LocalStore

  setup do
    base = Path.expand(System.tmp_dir!())
    fixture = Path.join(base, "unfathomably-migration-#{System.unique_integer([:positive])}")
    root = Path.join(fixture, "media")
    remote = Path.join(fixture, "remote")
    File.mkdir_p!(root)
    File.mkdir_p!(remote)

    on_exit(fn ->
      unless Path.dirname(fixture) == base and
               String.starts_with?(Path.basename(fixture), "unfathomably-migration-"),
             do: raise("Refusing cleanup outside the private fixture root")

      File.rm_rf!(fixture)
    end)

    {:ok, root: root, remote: remote, fixture: fixture}
  end

  test "enumerates every UUID, flat and sharded leaf without consuming it", context do
    for relative <- ["uuid/one.bin", "uuid/two.bin", "ab/cd/ef/hash.bin", "flat.bin"],
        do: create_file(context.root, relative, relative)

    assert {:ok, %{migrated: 4, failed: 0}} = run(context, [])
    assert File.read!(Path.join(context.root, "uuid/two.bin")) == "uuid/two.bin"
    assert File.read!(Path.join(context.remote, "ab/cd/ef/hash.bin")) == "ab/cd/ef/hash.bin"
  end

  test "consumes only acknowledged leaves and never their parent directories", context do
    create_file(context.root, "uuid/one.bin", "first")
    create_file(context.root, "uuid/two.bin", "second")
    assert {:ok, %{migrated: 2, failed: 0}} = run(context, delete: true)
    assert File.ls!(Path.join(context.root, "uuid")) == []
    assert File.read!(Path.join(context.remote, "uuid/two.bin")) == "second"
  end

  test "an upload error preserves its source and successful siblings complete", context do
    create_file(context.root, "uuid/keep.bin", "keep")
    create_file(context.root, "uuid/move.bin", "move")

    callback = fn entry ->
      if Path.basename(entry.relative_path) == "keep.bin",
        do: {:error, :fixture_failure},
        else: copy_file(entry, context.remote)
    end

    assert {:ok, %{migrated: 1, failed: 1}} =
             LocalMigration.run(context.root, callback, delete: true)

    assert File.read!(Path.join(context.root, "uuid/keep.bin")) == "keep"
    refute File.exists?(Path.join(context.root, "uuid/move.bin"))
  end

  test "same-size in-place source changes are restored rather than consumed", context do
    source = create_file(context.root, "file.bin", "original")

    callback = fn entry ->
      :ok = copy_file(entry, context.remote)
      File.write!(entry.source, "modified")
      :ok
    end

    assert {:ok, %{migrated: 0, failed: 1}} =
             LocalMigration.run(context.root, callback, delete: true)

    assert File.read!(source) == "modified"
    assert File.ls!(context.root) == ["file.bin"]
  end

  test "a replacement inode is preserved even when its bytes are identical", context do
    source = create_file(context.root, "file.bin", "original")

    callback = fn entry ->
      :ok = copy_file(entry, context.remote)
      replacement = Path.join(context.fixture, "replacement.bin")
      File.write!(replacement, "original")
      File.rename!(replacement, entry.source)
      :ok
    end

    assert {:ok, %{migrated: 0, failed: 1}} =
             LocalMigration.run(context.root, callback, delete: true)

    assert File.read!(source) == "original"
  end

  test "a historical filename hash is not used as a post-processing checksum", context do
    relative = String.duplicate("a", 64) <> ".bin"
    create_file(context.root, relative, "current optimized bytes")
    assert {:ok, %{migrated: 1, failed: 0}} = run(context, delete: true)
    assert File.read!(Path.join(context.remote, relative)) == "current optimized bytes"
  end

  test "does not follow file or directory symlinks", context do
    outside = create_file(context.fixture, "outside/keep.bin", "outside")
    File.ln_s!(outside, Path.join(context.root, "link.bin"))
    File.ln_s!(Path.dirname(outside), Path.join(context.root, "linked"))
    assert {:ok, %{migrated: 0, skipped: 2}} = run(context, delete: true)
    assert File.read!(outside) == "outside"
    assert File.lstat!(Path.join(context.root, "link.bin")).type == :symlink
  end

  test "preserves upload stages and migration recovery directories", context do
    create_file(context.root, ".unfathomably-upload-pending", "stage")
    create_file(context.root, ".unfathomably-migration-pending/original.bin", "recover")
    assert {:ok, %{migrated: 0, skipped: 2}} = run(context, delete: true)

    assert File.read!(Path.join(context.root, ".unfathomably-migration-pending/original.bin")) ==
             "recover"

    assert LocalStore.reserved_name?(".unfathomably-migration-pending")
  end

  test "a callback exception cannot consume the source", context do
    source = create_file(context.root, "keep.bin", "retain")
    callback = fn _entry -> raise "fixture callback failure" end
    assert {:ok, %{failed: 1}} = LocalMigration.run(context.root, callback, delete: true)
    assert File.read!(source) == "retain"
  end

  test "a timed-out uploader cannot enter destructive cleanup", context do
    source = create_file(context.root, "keep.bin", "retain")
    callback = fn _entry -> Process.sleep(:infinity) end

    assert {:ok, %{failed: 1}} =
             LocalMigration.run(context.root, callback, delete: true, timeout: 100)

    assert File.read!(source) == "retain"
  end

  test "supports an operator-owned root symlink", context do
    create_file(context.root, "file.bin", "complete")
    link = Path.join(context.fixture, "configured-root")
    File.ln_s!(context.root, link)

    assert {:ok, %{migrated: 1, failed: 0}} =
             LocalMigration.run(link, &copy_file(&1, context.remote))
  end

  test "rejects malformed settings and filesystem-root cleanup", context do
    callback = fn _entry -> :ok end

    for options <- [[:invalid], [delete: nil], [timeout: 0], [timeout: 300_001], [report: nil]],
        do: assert(LocalMigration.run(context.root, callback, options) == {:error, :einval})

    for root <- [nil, "", "/"],
        do: assert(LocalMigration.run(root, callback, delete: true) == {:error, :einval})
  end

  defp run(context, options),
    do: LocalMigration.run(context.root, &copy_file(&1, context.remote), options)

  defp create_file(root, relative, content) do
    file = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, content)
    file
  end

  defp copy_file(entry, remote) do
    destination = Path.join(remote, entry.relative_path)
    File.mkdir_p!(Path.dirname(destination))
    File.cp!(entry.source, destination)
    :ok
  end
end

# end of local_migration_test.exs
