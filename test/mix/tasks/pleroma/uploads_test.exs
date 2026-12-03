# Unfathomably upload migration CLI
# File: uploads_test.exs
# Purpose: Prove leaf migration, failure retention and unchanged backend selection.
# Uses private fixture roots and mocked uploads, never production media or S3.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Mix.Tasks.Pleroma.UploadsTest do
  use Pleroma.DataCase

  import Mock
  alias Mix.Tasks.Pleroma.Uploads
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Uploaders.S3

  setup_all do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    :ok
  end

  setup do
    base = Path.expand(System.tmp_dir!())
    fixture = Path.join(base, "unfathomably-migration-cli-#{System.unique_integer([:positive])}")
    root = Path.join(fixture, "media")
    remote = Path.join(fixture, "remote")
    File.mkdir_p!(root)
    File.mkdir_p!(remote)
    clear_config([Local, :uploads], root)
    clear_config([Upload, :uploader], Local)

    on_exit(fn ->
      unless Path.dirname(fixture) == base and
               String.starts_with?(Path.basename(fixture), "unfathomably-migration-cli-"),
             do: raise("Refusing fixture cleanup outside its private root")

      File.rm_rf!(fixture)
    end)

    {:ok, root: root, remote: remote}
  end

  @tag :migration_leaf_baseline
  test "delete migrates both siblings before consuming their leaves", context do
    create_file(context.root, "uuid/a.bin", "first complete file")
    create_file(context.root, "uuid/b.bin", "second complete file")

    with_mock Upload, [:passthrough],
      store: fn upload, _options -> copy_upload(upload, context.remote) end do
      Uploads.run(["migrate_local", "S3", "--delete", "--yes"])
    end

    assert File.dir?(Path.join(context.root, "uuid")),
           "migration must not delete a sibling's directory"

    assert File.read!(Path.join(context.remote, "uuid/a.bin")) == "first complete file"
    assert File.read!(Path.join(context.remote, "uuid/b.bin")) == "second complete file"
    assert File.ls!(Path.join(context.root, "uuid")) == []
  end

  test "migrates shards and flat media without changing the configured backend", context do
    create_file(context.root, "aa/bb/cc/hash.bin", "sharded")
    create_file(context.root, "legacy.bin", "flat")

    with_mock Upload, [:passthrough],
      store: fn upload, _options -> copy_upload(upload, context.remote) end do
      Uploads.run(["migrate_local", "S3"])
    end

    assert File.read!(Path.join(context.remote, "aa/bb/cc/hash.bin")) == "sharded"
    assert File.read!(Path.join(context.root, "legacy.bin")) == "flat"
    assert Pleroma.Config.get([Upload, :uploader]) == Local
    assert_received {:mix_shell, :info, ["Uploaded 2 files; failed 0; skipped 0"]}
  end

  test "failed leaves remain and the command reports incomplete migration", context do
    create_file(context.root, "uuid/keep.bin", "retain")
    create_file(context.root, "uuid/move.bin", "complete")

    with_mock Upload, [:passthrough],
      store: fn upload, _options ->
        if upload.name == "keep.bin",
          do: {:error, :fixture_failure},
          else: copy_upload(upload, context.remote)
      end do
      assert_raise Mix.Error, ~r/Media migration incomplete/, fn ->
        Uploads.run(["migrate_local", "S3", "--delete", "--yes"])
      end
    end

    assert File.read!(Path.join(context.root, "uuid/keep.bin")) == "retain"
    assert File.read!(Path.join(context.remote, "uuid/move.bin")) == "complete"
    assert_received {:mix_shell, :info, ["Uploaded 1 files; failed 1; skipped 0"]}
  end

  test "refuses the same local uploader before consuming media", context do
    create_file(context.root, "keep.bin", "retain")

    assert_raise Mix.Error, ~r/same local uploader/, fn ->
      Uploads.run(["migrate_local", "Local", "--delete", "--yes"])
    end

    assert File.read!(Path.join(context.root, "keep.bin")) == "retain"
  end

  test "does not upload into a backend unable to read original paths", context do
    create_file(context.root, "keep.bin", "retain")

    with_mock S3, [:passthrough], get_file: fn _path -> {:error, :unsupported_read} end do
      assert_raise Mix.Error, ~r/Media migration incomplete/, fn ->
        Uploads.run(["migrate_local", "S3", "--delete", "--yes"])
      end
    end

    assert File.read!(Path.join(context.root, "keep.bin")) == "retain"
  end

  test "rejects unknown options" do
    assert_raise Mix.Error, ~r/Invalid upload migration options/, fn ->
      Uploads.run(["migrate_local", "S3", "--unknown"])
    end
  end

  test "nonexistent uploader" do
    assert_raise RuntimeError, ~r/The uploader .* is not an existing/, fn ->
      Uploads.run(["migrate_local", "nonexistent"])
    end
  end

  defp create_file(root, relative, contents) do
    destination = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(destination))
    File.write!(destination, contents)
  end

  defp copy_upload(upload, remote) do
    destination = Path.join(remote, upload.path)
    File.mkdir_p!(Path.dirname(destination))
    File.cp!(upload.tempfile, destination)
    {:ok, %{}}
  end
end

# end of uploads_test.exs
