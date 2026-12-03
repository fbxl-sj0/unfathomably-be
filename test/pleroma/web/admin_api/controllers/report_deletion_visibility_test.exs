# Project: Unfathomably BE
# File: report_deletion_visibility_test.exs
# Purpose: Keep deleted report subjects private while retaining moderation evidence.
# Responsibilities: Exercise status and actor deletion through public and staff APIs.
# This file does not change deletion policy or use production identities.

defmodule Pleroma.Web.AdminAPI.ReportDeletionVisibilityTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Tests.ObanHelpers
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusView

  import Pleroma.Factory

  setup do
    clear_config([:instance, :public], true)
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    clear_config([:activitypub, :authorized_fetch_mode], false)
    clear_config([:external_user_sync], false)

    Tesla.Mock.mock(&HttpRequestMock.request/1)

    admin = insert(:user, is_admin: true)
    reader = insert(:user)

    admin_conn =
      build_conn()
      |> assign(:user, admin)
      |> assign(:token, insert(:oauth_admin_token, user: admin))

    reader_conn =
      build_conn()
      |> assign(:user, reader)
      |> assign(:token, insert(:oauth_token, user: reader, scopes: ["read:statuses"]))

    {:ok, admin_conn: admin_conn, reader_conn: reader_conn, reader: reader}
  end

  test "reported status deletion removes public content and history but preserves staff evidence",
       ctx do
    subject = reported_status(insert(:user), ctx.reader)

    assert {:ok, _delete} = CommonAPI.delete(subject.activity.id, subject.target)

    assert_deleted_visibility(subject, ctx)
    assert_report_evidence(subject, ctx.admin_conn)
  end

  test "local actor deletion does not exempt reported statuses from cleanup", ctx do
    subject = reported_status(insert(:user), ctx.reader)

    assert {:ok, _delete, _meta} =
             Pipeline.common_pipeline(actor_delete(subject.target), local: true)

    ObanHelpers.perform_all()

    assert_deleted_visibility(subject, ctx)
    assert_report_evidence(subject, ctx.admin_conn)
  end

  test "remote actor deletion does not retain public edit history for a reported status", ctx do
    subject = reported_status(insert(:user, local: false), ctx.reader)

    assert {:ok, _delete, _meta} =
             Pipeline.common_pipeline(actor_delete(subject.target), local: false)

    ObanHelpers.perform_all()

    assert_deleted_visibility(subject, ctx)
    assert_report_evidence(subject, ctx.admin_conn)
  end

  test "retained evidence is unavailable to anonymous and non-staff callers", ctx do
    subject = reported_status(insert(:user), ctx.reader)
    assert {:ok, _delete} = CommonAPI.delete(subject.activity.id, subject.target)

    ctx.reader_conn
    |> get("/api/pleroma/admin/reports/#{subject.report_id}")
    |> json_response(:forbidden)

    build_conn()
    |> get("/api/pleroma/admin/reports/#{subject.report_id}")
    |> json_response(:unauthorized)

    assert_report_evidence(subject, ctx.admin_conn)
  end

  test "report snapshots require the dedicated staff renderer", ctx do
    subject = reported_status(insert(:user), ctx.reader)
    report = Activity.get_report(subject.report_id)
    assert %{statuses: [snapshot]} = Report.extract_report_info(report)

    assert StatusView.render("show.json", activity: snapshot) == nil
    assert StatusView.render("staff_snapshot.json", activity: snapshot) == nil
    assert StatusView.render("staff_snapshot.json", activity: snapshot, for: ctx.reader) == nil

    assert %{content: "Reported content before deletion"} =
             StatusView.render("staff_snapshot.json",
               activity: snapshot,
               for: ctx.admin_conn.assigns.user
             )
  end

  defp reported_status(target, reporter) do
    note =
      insert(:note,
        user: target,
        data: %{
          "id" =>
            target.ap_id
            |> URI.merge("/objects/#{Ecto.UUID.generate()}")
            |> URI.to_string(),
          "content" => "Reported content before deletion",
          "formerRepresentations" => %{
            "type" => "OrderedCollection",
            "orderedItems" => [%{"type" => "Note", "content" => "Earlier reported revision"}]
          }
        }
      )

    activity =
      insert(:note_activity, user: target, note: note, local: target.local)
      |> Activity.normalize()

    {:ok, %{id: report_id}} =
      CommonAPI.report(reporter, %{
        account_id: target.id,
        status_ids: [activity.id],
        comment: "Private deletion visibility fixture"
      })

    %{target: target, activity: activity, object_id: note.data["id"], report_id: report_id}
  end

  defp actor_delete(target) do
    %{
      "id" => "#{target.ap_id}/delete/#{Ecto.UUID.generate()}",
      "type" => "Delete",
      "actor" => target.ap_id,
      "object" => target.ap_id,
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => []
    }
  end

  defp assert_deleted_visibility(subject, ctx) do
    for conn <- [build_conn(), ctx.reader_conn] do
      conn
      |> get("/api/v1/statuses/#{subject.activity.id}")
      |> json_response_and_validate_schema(:not_found)
    end

    ctx.reader_conn
    |> get("/api/v1/statuses/#{subject.activity.id}/history")
    |> json_response_and_validate_schema(:not_found)

    # The evidence is a report-owned snapshot, not an exception to the public
    # object lifecycle. A tombstone must not carry any retained revisions.
    assert %Object{data: data} = Object.get_by_ap_id(subject.object_id)
    assert data["type"] == "Tombstone"
    refute Map.has_key?(data, "content")
    refute Map.has_key?(data, "formerRepresentations")
  end

  defp assert_report_evidence(subject, conn) do
    response =
      conn
      |> get("/api/pleroma/admin/reports/#{subject.report_id}")
      |> json_response_and_validate_schema(:ok)

    assert response["id"] == subject.report_id
    assert [status] = response["statuses"]
    assert status["uri"] == subject.object_id
    assert status["content"] == "Reported content before deletion"
  end
end

# end of report_deletion_visibility_test.exs
