# Unfathomably book library maintenance CLI tests
# File: test/mix/tasks/pleroma/books/audit_test.exs
# Verify operator option rejection and bounded identity-only JSON output.
# Owns isolated task fixtures, not live application startup or production scans.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Mix.Tasks.Pleroma.Books.AuditTest do
  use Pleroma.DataCase, async: false

  alias Mix.Tasks.Pleroma.Books.Audit

  setup do
    previous = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous) end)
    :ok
  end

  for arguments <- [
        ["--limit", "0"],
        ["--limit", "501"],
        ["--limit", "oops"],
        ["--after-id", "-1"],
        ["--after-id", "9223372036854775808"],
        ["--unknown"],
        ["positional"]
      ] do
    test "rejects invalid task arguments #{inspect(arguments)}" do
      assert_raise Mix.Error, ~r/Expected --limit/, fn ->
        Audit.run(unquote(arguments))
      end
    end
  end

  test "JSON output is parseable and explicitly identifies the scan boundary" do
    Audit.run(["--limit", "1", "--json"])
    assert_received {:mix_shell, :info, [body]}
    assert {:ok, report} = Jason.decode(body)
    assert report["entries_checked"] == 0
    assert report["has_more"] == false
    assert report["next_cursor"] == 0
    assert report["duplicate_scope"] == "same_reader_current_page"
  end

  test "ordinary output supplies a continuation cursor and avoids a global completeness claim" do
    Audit.run(["--limit", "1"])
    assert_received {:mix_shell, :info, ["Checked 0 entries; 0 need metadata review."]}
    assert_received {:mix_shell, :info, ["Next cursor: 0; more entries: false."]}

    assert_received {:mix_shell, :info,
                     [
                       "Duplicate comparison scope: one reader within this page, not the whole catalogue."
                     ]}
  end
end

# end of audit_test.exs
