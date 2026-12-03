# Unfathomably media migration boundaries
# File: migration_root_boundary_test.exs
# Purpose: Reject aliased filesystem roots before any traversal or upload.
# Responsibilities: Trap unsafe scans and retain legitimate configured aliases.
# Does not enumerate real system files or modify production media.

defmodule Pleroma.Uploaders.MigrationRootBoundaryTest do
  use ExUnit.Case, async: false

  alias Pleroma.Uploaders.LocalMigration

  import Mock

  setup do
    base = Path.expand(System.tmp_dir!())
    fixture = Path.join(base, "unfathomably-root-boundary-#{System.unique_integer([:positive])}")
    File.mkdir!(fixture)

    on_exit(fn ->
      unless Path.dirname(fixture) == base and
               String.starts_with?(Path.basename(fixture), "unfathomably-root-boundary-"),
             do: raise("Refusing cleanup outside the root-boundary fixture")

      File.rm_rf!(fixture)
    end)

    %{fixture: fixture}
  end

  test "a root symlink is rejected before directory enumeration", %{fixture: fixture} do
    filesystem_root = fixture |> Path.split() |> hd()
    alias_path = Path.join(fixture, "root-alias")
    File.ln_s!(filesystem_root, alias_path)

    # A missing guard fails immediately, rather than walking '/' in a test.
    with_mock File, [:passthrough],
      ls: fn path ->
        if path == alias_path,
          do: flunk("Migration attempted to scan an aliased filesystem root"),
          else: :meck.passthrough([path])
      end do
      assert LocalMigration.run(alias_path, fn _ -> flunk("Unexpected upload") end) ==
               {:error, :einval}
    end
  end

  test "directory identity also rejects a bind-like root alias", %{fixture: fixture} do
    root_stat = File.stat!(fixture |> Path.split() |> hd())

    with_mock File, [:passthrough],
      stat: fn path ->
        if path == fixture, do: {:ok, root_stat}, else: :meck.passthrough([path])
      end,
      ls: fn path ->
        if path == fixture,
          do: flunk("Migration attempted to scan a filesystem-root identity"),
          else: :meck.passthrough([path])
      end do
      assert LocalMigration.run(fixture, fn _ -> flunk("Unexpected upload") end, delete: true) ==
               {:error, :einval}
    end
  end

  test "an ordinary operator-owned media symlink still works", %{fixture: fixture} do
    media = Path.join(fixture, "media")
    File.mkdir!(media)
    source = Path.join(media, "fixture.bin")
    File.write!(source, "private fixture")
    alias_path = Path.join(fixture, "media-alias")
    File.ln_s!(media, alias_path)

    assert {:ok, %{migrated: 1, failed: 0}} =
             LocalMigration.run(alias_path, fn entry ->
               assert File.read!(entry.source) == "private fixture"
               :ok
             end)

    assert File.read!(source) == "private fixture"
  end
end

# end of migration_root_boundary_test.exs
