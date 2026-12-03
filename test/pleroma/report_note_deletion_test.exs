# Unfathomably moderation storage: report_note_deletion_test.exs
# Exercise scoped note deletion and bounded route IDs in the isolated database.
# Does not perform staff API authorization or create live moderation traffic.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.ReportNoteDeletionTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.ReportNote
  alias Pleroma.Web.CommonAPI

  setup do
    admin = insert(:user, is_admin: true)
    reporter = insert(:user)
    target = insert(:user)

    {:ok, report} =
      CommonAPI.report(reporter, %{account_id: target.id, comment: "report", status_ids: []})

    {:ok, other} =
      CommonAPI.report(reporter, %{account_id: admin.id, comment: "other report", status_ids: []})

    {:ok, note} = ReportNote.create(admin.id, report.id, "staff note")
    %{admin: admin, report: report, other: other, note: note}
  end

  test "a note cannot be deleted under a different report", context do
    assert {:error, :not_found} = ReportNote.destroy(context.note.id, context.other.id)
    assert Repo.get(ReportNote, context.note.id)
  end

  test "scoped deletion accepts a decimal route ID and is duplicate-safe", context do
    assert {:ok, note} = ReportNote.destroy(Integer.to_string(context.note.id), context.report.id)
    assert note.id == context.note.id
    assert {:error, :not_found} = ReportNote.destroy(context.note.id, context.report.id)
  end

  test "the legacy unscoped model call also handles missing notes", context do
    assert {:ok, _note} = ReportNote.destroy(context.note.id)
    assert {:error, :not_found} = ReportNote.destroy(context.note.id)
  end

  for id <- [
        nil,
        0,
        -1,
        "not-an-id",
        "0",
        "-1",
        "1\n",
        "9223372036854775808",
        9_223_372_036_854_775_808
      ] do
    test "invalid or overflowing note ID #{inspect(id)} is a normal miss", context do
      assert {:error, :not_found} = ReportNote.destroy(unquote(id), context.report.id)
      assert Repo.get(ReportNote, context.note.id)
    end
  end

  test "nil does not turn a scoped deletion into an unscoped deletion", context do
    assert {:error, :not_found} = ReportNote.destroy(context.note.id, nil)
    assert Repo.get(ReportNote, context.note.id)
  end

  test "the largest bigint route ID is a normal miss", context do
    assert {:error, :not_found} =
             ReportNote.destroy("9223372036854775807", context.report.id)
  end

  test "a concurrent deletion returns an error instead of raising", context do
    Repo.delete!(context.note)

    with_mock Repo, [:passthrough], one: fn _query -> context.note end do
      assert {:error, %Ecto.Changeset{}} =
               ReportNote.destroy(context.note.id, context.report.id)
    end
  end

  test "a concurrently missing report returns a changeset error", context do
    assert {:error, %Ecto.Changeset{}} =
             ReportNote.create(context.admin.id, FlakeId.get(), "note")
  end
end

# end of report_note_deletion_test.exs
