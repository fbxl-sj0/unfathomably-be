# Unfathomably moderation: report_assignment_access_test.exs
# Exercises assignee access and lookup failures through the real report API.
# This suite does not create production reports or change staff role policy.

defmodule Pleroma.Web.AdminAPI.ReportAssignmentAccessTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.ModerationLog
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Plugs.EnsurePrivilegedPlug

  setup do
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    clear_config([:instance, :moderator_privileges], [:reports_manage_reports])

    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    [reporter, target] = insert_pair(:user)
    activity = insert(:note_activity, user: target)

    {:ok, %{id: id}} =
      CommonAPI.report(reporter, %{account_id: target.id, status_ids: [activity.id]})

    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    %{conn: conn, id: id}
  end

  test "missing assignees return a client error without changing the report", context do
    assert_rejected(context, "missing-report-assignee", "not_found")
  end

  test "ordinary accounts cannot receive moderation assignments", context do
    user = insert(:user)
    assert_rejected(context, user.nickname)
  end

  test "inactive staff cannot receive moderation assignments", context do
    user = insert(:user, is_admin: true, is_active: false)
    assert_rejected(context, user.nickname)
  end

  test "remote accounts cannot receive local moderation assignments", context do
    user = insert(:user, local: false, is_admin: true)
    assert_rejected(context, user.nickname)
  end

  test "moderators without report privileges cannot receive assignments", context do
    clear_config([:instance, :moderator_privileges], [])
    user = insert(:user, is_moderator: true)
    assert_rejected(context, user.nickname)
  end

  test "admins without report privileges cannot receive assignments", context do
    clear_config([:instance, :admin_privileges], [])
    moderator = insert(:user, is_moderator: true)
    token = insert(:oauth_admin_token, user: moderator)
    conn = build_conn() |> assign(:user, moderator) |> assign(:token, token)
    user = insert(:user, is_admin: true)
    assert_rejected(%{context | conn: conn}, user.nickname)
  end

  test "privileged local moderators can receive assignments", %{conn: conn, id: id} do
    user = insert(:user, is_moderator: true)

    conn
    |> assign_report(id, user.nickname)
    |> json_response_and_validate_schema(:no_content)

    assert Activity.get_by_id(id).data["assigned_account"] == user.id
    assert [%ModerationLog{}] = Repo.all(ModerationLog)
  end

  test "malformed privilege lists fail closed", context do
    clear_config([:instance, :moderator_privileges], nil)
    user = insert(:user, is_moderator: true)
    refute EnsurePrivilegedPlug.privileged?(user, :reports_manage_reports)
    assert_rejected(context, user.nickname)
  end

  defp assert_rejected(context, nickname, error \\ "Account is not permitted to manage reports") do
    %{conn: conn, id: id} = context

    response =
      conn
      |> assign_report(id, nickname)
      |> json_response_and_validate_schema(:bad_request)

    assert [%{"id" => ^id, "error" => ^error}] = response
    assert Activity.get_by_id(id).data["assigned_account"] == nil
    assert Repo.all(ModerationLog) == []
  end

  defp assign_report(conn, id, nickname) do
    conn
    |> put_req_header("content-type", "application/json")
    |> post("/api/pleroma/admin/reports/assign_account", %{
      "reports" => [%{"id" => id, "assigned_account" => nickname}]
    })
  end
end

# End of report_assignment_access_test.exs
