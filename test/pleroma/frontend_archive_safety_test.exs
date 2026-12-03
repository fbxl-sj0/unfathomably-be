# Unfathomably BE: safe frontend archive installation tests.
#
# File: frontend_archive_safety_test.exs
#
# Purpose:
#   Verify frontend ZIP extraction rejects unsafe entries and preserves the
#   previous bundle unless a complete replacement archive is valid.
#
# This file intentionally does not test remote downloads or admin permissions.

defmodule Pleroma.FrontendArchiveSafetyTest do
  use ExUnit.Case, async: true

  alias Pleroma.Frontend

  setup do
    root =
      Path.join(
        System.tmp_dir!(),
        "unfathomably-frontend-archive-#{System.unique_integer([:positive, :monotonic])}"
      )

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)

    {:ok, root: root}
  end

  test "rejects traversal entries without replacing the installed bundle", %{root: root} do
    dest = Path.join(root, "frontend")
    File.mkdir_p!(dest)
    File.write!(Path.join(dest, "keep.txt"), "previous bundle")

    archive = archive([{"../escaped.txt", "outside"}, {"index.html", "replacement"}])

    assert {:error, _reason} = Frontend.unzip(archive, dest)
    assert File.read!(Path.join(dest, "keep.txt")) == "previous bundle"
    refute File.exists?(Path.join(root, "escaped.txt"))
  end

  test "keeps the installed bundle when the archive is malformed", %{root: root} do
    dest = Path.join(root, "frontend")
    File.mkdir_p!(dest)
    File.write!(Path.join(dest, "keep.txt"), "previous bundle")

    assert {:error, _reason} = Frontend.unzip("not a ZIP archive", dest)
    assert File.read!(Path.join(dest, "keep.txt")) == "previous bundle"
  end

  test "extracts a valid nested frontend bundle", %{root: root} do
    dest = Path.join(root, "frontend")
    archive = archive([{"dist/index.html", "ready"}])

    assert :ok = Frontend.unzip(archive, dest)
    assert File.read!(Path.join([dest, "dist", "index.html"])) == "ready"
  end

  defp archive(entries) do
    files = Enum.map(entries, fn {path, data} -> {String.to_charlist(path), data} end)
    {:ok, {_filename, data}} = :zip.create(~c"frontend.zip", files, [:memory])
    data
  end
end

# end of frontend_archive_safety_test.exs
