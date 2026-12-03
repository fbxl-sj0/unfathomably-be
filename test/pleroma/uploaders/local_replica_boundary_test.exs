# Project: Unfathomably local media replicas
# File: local_replica_boundary_test.exs
# Purpose: Protect replication controls and retained recovery from upload APIs.
# Responsibilities: Exercise path exclusions and explicit destructive migration.
# Excludes: Production files, cloud delivery and cross-node maintenance locks.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Uploaders.LocalReplicaBoundaryTest do
  use ExUnit.Case, async: false

  alias Pleroma.Uploaders.LocalMigration
  alias Pleroma.Uploaders.LocalStore

  setup do
    base = Path.expand(System.tmp_dir!())
    fixture = Path.join(base, "unfathomably-replica-#{Ecto.UUID.generate()}")
    root = Path.join(fixture, "media")
    source = Path.join(fixture, "source.bin")
    File.mkdir_p!(root)
    File.write!(source, "complete media")

    on_exit(fn ->
      unless Path.dirname(fixture) == base and
               String.starts_with?(Path.basename(fixture), "unfathomably-replica-"),
             do: raise("Refusing cleanup outside the private replica fixture")

      File.rm_rf!(fixture)
    end)

    %{root: root, source: source, fixture: fixture}
  end

  @tag :native_145_baseline
  test "replica control files cannot be published as media", context do
    for name <- [
          ".stignore",
          ".stfolder",
          ".stversions",
          ".syncthing.copy.tmp",
          "~syncthing~copy.tmp"
        ] do
      assert {:error, :einval} = LocalStore.put_file(context.root, name, context.source)
      refute File.exists?(Path.join(context.root, name))
    end
  end

  test "replica control files cannot be deleted through the uploader", context do
    for name <- [".stignore", ".stfolder", ".syncthing.copy.tmp", "~syncthing~copy.tmp"] do
      destination = Path.join(context.root, name)
      File.write!(destination, "operator-owned control")
      assert {:error, :einval} = LocalStore.delete_file(context.root, name)
      assert File.read!(destination) == "operator-owned control"
    end
  end

  test "replica private directories cannot be used as upload parents", context do
    for name <- [".stfolder", ".stversions", ".syncthing.private", "~syncthing~private"] do
      assert {:error, :einval} =
               LocalStore.put_file(context.root, name <> "/payload.bin", context.source)
    end

    assert LocalStore.reserved_name?(".unfathomably-upload-legacy")
    assert LocalStore.reserved_name?(".unfathomably-migration-legacy")
    refute LocalStore.reserved_name?(".cover.jpg")
    refute LocalStore.reserved_name?(".stignore-cover.jpg")
  end

  test "migration skips control data version history and retained private work", context do
    for name <- [".stfolder", ".stversions", ".unfathomably-migration-retained"] do
      File.mkdir_p!(Path.join(context.root, name))
      File.write!(Path.join([context.root, name, "private.bin"]), "not media")
    end

    for name <- [
          ".stignore",
          ".syncthing.copy.tmp",
          "~syncthing~copy.tmp",
          ".unfathomably-upload-incomplete"
        ] do
      File.write!(Path.join(context.root, name), "not media")
    end

    File.write!(Path.join(context.root, "complete.bin"), "complete media")
    parent = self()

    uploader = fn entry ->
      send(parent, {:uploaded, entry.relative_path})
      :ok
    end

    assert {:ok, %{migrated: 1, failed: 0, skipped: 7}} =
             LocalMigration.run(context.root, uploader)

    assert_receive {:uploaded, "complete.bin"}
    refute_receive {:uploaded, _}

    assert File.read!(Path.join(context.root, ".unfathomably-migration-retained/private.bin")) ==
             "not media"
  end

  @tag :native_145_baseline
  test "replicated-root deletion requires a separate acknowledgement", context do
    File.mkdir!(Path.join(context.root, ".stfolder"))
    File.write!(Path.join(context.root, "complete.bin"), "complete media")
    parent = self()

    uploader = fn entry ->
      send(parent, {:uploaded, entry.relative_path})
      :ok
    end

    assert {:error, :replicated_media_delete_requires_confirmation} =
             LocalMigration.run(context.root, uploader, delete: true)

    refute_receive {:uploaded, _}
    assert File.read!(Path.join(context.root, "complete.bin")) == "complete media"
  end

  test "copy-only migration remains available on a marked replica root", context do
    File.mkdir!(Path.join(context.root, ".stfolder"))
    File.write!(Path.join(context.root, "complete.bin"), "complete media")

    assert {:ok, %{migrated: 1, failed: 0, skipped: 1}} =
             LocalMigration.run(context.root, fn _ -> :ok end)

    assert File.read!(Path.join(context.root, "complete.bin")) == "complete media"
    assert File.dir?(Path.join(context.root, ".stfolder"))
  end

  test "explicit acknowledgement permits verified replicated-source consumption", context do
    File.mkdir!(Path.join(context.root, ".stfolder"))
    File.write!(Path.join(context.root, "complete.bin"), "complete media")

    assert {:ok, %{migrated: 1, failed: 0, skipped: 1}} =
             LocalMigration.run(context.root, fn _ -> :ok end,
               delete: true,
               allow_replicated_delete: true
             )

    refute File.exists?(Path.join(context.root, "complete.bin"))
    assert File.ls!(context.root) == [".stfolder"]
  end

  test "replicated-delete acknowledgement without deletion is rejected", context do
    assert {:error, :einval} =
             LocalMigration.run(context.root, fn _ -> flunk("must not upload") end,
               allow_replicated_delete: true
             )
  end

  test "replicated-delete acknowledgement must be a boolean", context do
    for value <- [nil, "yes", 1] do
      assert {:error, :einval} =
               LocalMigration.run(context.root, fn _ -> flunk("must not upload") end,
                 delete: true,
                 allow_replicated_delete: value
               )
    end
  end

  test "unreplicated source deletion retains the existing verified contract", context do
    File.write!(Path.join(context.root, "complete.bin"), "complete media")

    assert {:ok, %{migrated: 1, failed: 0, skipped: 0}} =
             LocalMigration.run(context.root, fn _ -> :ok end, delete: true)

    assert File.ls!(context.root) == []
  end

  test "a symlink marker does not bypass replicated deletion protection", context do
    File.ln_s!(context.source, Path.join(context.root, ".stfolder"))

    assert {:error, :replicated_media_delete_requires_confirmation} =
             LocalMigration.run(context.root, fn _ -> flunk("must not upload") end, delete: true)

    assert File.read!(context.source) == "complete media"
  end
end

# End of local_replica_boundary_test.exs
