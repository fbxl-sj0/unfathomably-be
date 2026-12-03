# Project: Unfathomably source maintenance
# File: copyright_task_test.exs
# Purpose: Exercise the actual Mix copyright aliases against private files.
# Responsibilities: Filename safety, idempotence, line endings and symlinks.
# Does not rewrite the project, launch a shell or alter production data.
defmodule Pleroma.CopyrightTaskTest do
  use ExUnit.Case, async: false

  setup do
    root = Path.join(System.tmp_dir!(), "uf-copyright-#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(root, "lib"))

    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, root: root}
  end

  test "filenames with spaces and shell syntax remain literal", %{root: root} do
    file = Path.join(root, "lib/book; $(touch injected).ex")
    File.write!(file, "defmodule Book, do: nil\n")
    run_alias(root, :copyright)

    assert File.read!(file) =~ "# SPDX-License-Identifier: AGPL-3.0-only\n\n"
    assert File.read!(file) =~ "defmodule Book, do: nil\n"
    refute File.exists?(Path.join(root, "injected"))
  end

  test "adding copyright is idempotent and leaves other extensions alone", %{root: root} do
    file = Path.join(root, "lib/book.ex")
    other = Path.join(root, "lib/book.txt")
    File.write!(file, "defmodule Book, do: nil\n")
    File.write!(other, "unchanged\n")
    run_alias(root, :copyright)
    once = File.read!(file)
    run_alias(root, :copyright)

    assert File.read!(file) == once
    assert File.read!(other) == "unchanged\n"
  end

  test "bumping a header preserves CRLF and unrelated content", %{root: root} do
    file = Path.join(root, "lib/book.exs")
    File.write!(file, "# Copyright \u00A9 2017-2020 Pleroma Authors\r\n:ok\r\n")
    run_alias(root, :"copyright.bump")
    year = NaiveDateTime.utc_now().year

    assert File.read!(file) ==
             "# Copyright \u00A9 2017-#{year} Pleroma Authors <https://pleroma.social/>\r\n" <>
               ":ok\r\n"
  end

  test "neither file nor directory symlinks are followed", %{root: root} do
    outside = Path.join(root, "outside")
    File.mkdir!(outside)
    file = Path.join(outside, "untouched.ex")
    File.write!(file, ":untouched\n")
    File.ln_s!(outside, Path.join(root, "lib/linked-directory"))
    File.ln_s!(file, Path.join(root, "lib/linked-file.ex"))
    run_alias(root, :copyright)
    run_alias(root, :"copyright.bump")

    assert File.read!(file) == ":untouched\n"
  end

  defp run_alias(root, name) do
    alias_function = Keyword.fetch!(Pleroma.Mixfile.project()[:aliases], name)
    File.cd!(root, fn -> alias_function.([]) end)
  end
end

# end of copyright_task_test.exs
