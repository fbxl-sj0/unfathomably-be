# Unfathomably staff API: report_note_scope_test.exs
# Verify report-bound note mutations, privilege checks and audit-log consistency.
# Uses local sandbox fixtures; does not touch production reports or accounts.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.AdminAPI.ReportNoteScopeTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.ModerationLog
  alias Pleroma.Repo
  alias Pleroma.ReportNote
  alias Pleroma.Web.CommonAPI

  setup do
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    admin = insert(:user, is_admin: true)
    reporter = insert(:user)
    target = insert(:user)
    token = insert(:oauth_token, user: admin, scopes: ["admin:write:reports"])

    {:ok, report} =
      CommonAPI.report(reporter, %{account_id: target.id, comment: "report", status_ids: []})

    {:ok, other} =
      CommonAPI.report(reporter, %{account_id: admin.id, comment: "other report", status_ids: []})

    {:ok, note} = ReportNote.create(admin.id, report.id, "staff note")

    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    %{admin: admin, conn: conn, note: note, report: report, other: other}
  end

  test "a mismatched report route cannot delete or log a note", context do
    before = Repo.aggregate(ModerationLog, :count, :id)
    conn = delete(context.conn, note_path(context.other.id, context.note.id))

    assert conn.status == 400
    assert Repo.get(ReportNote, context.note.id)
    assert Repo.aggregate(ModerationLog, :count, :id) == before
  end

  test "a correct report route deletes and records the note", context do
    before = Repo.aggregate(ModerationLog, :count, :id)
    conn = delete(context.conn, note_path(context.report.id, context.note.id))

    assert conn.status == 204
    refute Repo.get(ReportNote, context.note.id)
    assert Repo.aggregate(ModerationLog, :count, :id) == before + 1
  end

  test "a missing note returns a client error without logging", context do
    assert {:ok, _note} = ReportNote.destroy(context.note.id)
    before = Repo.aggregate(ModerationLog, :count, :id)
    conn = delete(context.conn, note_path(context.report.id, context.note.id))

    assert conn.status == 400
    assert Repo.aggregate(ModerationLog, :count, :id) == before
  end

  test "an overflowing route note ID is a client error", context do
    conn = delete(context.conn, note_path(context.report.id, "9223372036854775808"))
    assert conn.status == 400
    assert Repo.get(ReportNote, context.note.id)
  end

  test "a missing report cannot create a note or log", context do
    before = Repo.aggregate(ReportNote, :count, :id)
    before_logs = Repo.aggregate(ModerationLog, :count, :id)

    conn =
      context.conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/pleroma/admin/reports/#{FlakeId.get()}/notes", %{content: "note"})

    assert conn.status == 400
    assert Repo.aggregate(ReportNote, :count, :id) == before
    assert Repo.aggregate(ModerationLog, :count, :id) == before_logs
  end

  test "a status ID cannot be used as a report", context do
    {:ok, status} = CommonAPI.post(context.admin, %{status: "not a report"})
    before = Repo.aggregate(ReportNote, :count, :id)

    conn =
      context.conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/pleroma/admin/reports/#{status.id}/notes", %{content: "note"})

    assert conn.status == 400
    assert Repo.aggregate(ReportNote, :count, :id) == before
  end

  test "a valid report still accepts a note", context do
    before = Repo.aggregate(ReportNote, :count, :id)

    conn =
      context.conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/pleroma/admin/reports/#{context.report.id}/notes", %{content: "new note"})

    assert conn.status == 204
    assert Repo.aggregate(ReportNote, :count, :id) == before + 1
  end

  test "the report privilege is required before a note is changed", context do
    clear_config([:instance, :admin_privileges], [])
    conn = delete(context.conn, note_path(context.report.id, context.note.id))

    assert conn.status == 403
    assert Repo.get(ReportNote, context.note.id)
  end

  defp note_path(report_id, note_id),
    do: "/api/pleroma/admin/reports/#{report_id}/notes/#{note_id}"
end

# end of report_note_scope_test.exs
