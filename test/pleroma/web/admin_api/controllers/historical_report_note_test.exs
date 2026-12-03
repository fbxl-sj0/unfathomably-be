# Unfathomably staff history: historical_report_note_test.exs
# Exercise note and audit workflows after the report's originating actor is gone.
# Uses local database fixtures; does not delete production users or reports.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.AdminAPI.HistoricalReportNoteTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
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
      CommonAPI.report(reporter, %{
        account_id: target.id,
        comment: "historical report",
        status_ids: []
      })

    {:ok, note} = ReportNote.create(admin.id, report.id, "existing note")
    Repo.delete!(reporter)
    assert %Activity{} = Activity.get_report(report.id)
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    %{conn: conn, report: report, note: note, admin: admin}
  end

  test "a report without its originating actor can still receive a staff note", context do
    before = Repo.aggregate(ReportNote, :count, :id)

    conn =
      context.conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/pleroma/admin/reports/#{context.report.id}/notes", %{
        content: "historical follow-up"
      })

    assert conn.status == 204
    assert Repo.aggregate(ReportNote, :count, :id) == before + 1
  end

  test "a report without its originating actor can still have a note deleted", context do
    conn =
      delete(
        context.conn,
        "/api/pleroma/admin/reports/#{context.report.id}/notes/#{context.note.id}"
      )

    assert conn.status == 204
    refute Repo.get(ReportNote, context.note.id)
  end

  test "a missing optional subject actor does not break audit serialization", context do
    report = Repo.preload(context.report, :user_actor, force: true)
    assert report.user_actor == nil

    assert {:ok, log} =
             ModerationLog.insert_log(%{
               action: "report_note",
               actor: context.admin,
               subject: report,
               subject_actor: nil,
               text: "historical note"
             })

    assert ModerationLog.get_log_entry_message(log) =~ "historical note"
    assert ModerationLog.get_log_entry_message(log) =~ context.report.id
  end
end

# end of historical_report_note_test.exs
