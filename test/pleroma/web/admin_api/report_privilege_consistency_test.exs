# Unfathomably moderation: report_privilege_consistency_test.exs
# Compare report notifications, detail/list access and configured staff privileges.
# All reports, users and tokens are isolated fixtures, not production operations.

defmodule Pleroma.Web.AdminAPI.ReportPrivilegeConsistencyTest do
  use Pleroma.Web.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Mock
  import Pleroma.Factory

  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Plugs.EnsurePrivilegedPlug

  setup do
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    clear_config([:instance, :moderator_privileges], [:reports_manage_reports])
    :ok
  end

  defp make_report(comment \\ "Report <3 & evidence") do
    reporter = insert(:user)
    target = insert(:user)

    {:ok, report} =
      CommonAPI.report(reporter, %{account_id: target.id, comment: comment, status_ids: []})

    # Report creation queues notification work. Exercise that worker's public
    # notification entry point synchronously without sending a device alert.
    {:ok, _notifications} = Notification.create_notifications(report, do_send: false)

    report
  end

  defp recipients(report) do
    Repo.all(from(n in Notification, where: n.activity_id == ^report.id, select: n.user_id))
    |> Enum.sort()
  end

  defp staff_conn(user) do
    token =
      insert(:oauth_token,
        user: user,
        scopes: ["admin:read:reports", "admin:write:reports", "read:notifications"]
      )

    build_conn()
    |> assign(:user, user)
    |> assign(:token, token)
  end

  test "notification recipients match active local report management privileges" do
    admin = insert(:user, is_admin: true)
    moderator = insert(:user, is_moderator: true)
    inactive_admin = insert(:user, is_admin: true, is_active: false)
    inactive_moderator = insert(:user, is_moderator: true, is_active: false)
    ordinary = insert(:user)
    users = [admin, moderator, inactive_admin, inactive_moderator, ordinary]

    expected =
      users
      |> Enum.filter(&EnsurePrivilegedPlug.privileged?(&1, :reports_manage_reports))
      |> Enum.map(& &1.id)
      |> Enum.sort()

    assert expected == Enum.sort([admin.id, moderator.id])
    assert recipients(make_report()) == expected
  end

  test "revoked moderator report privileges exclude report notifications" do
    admin = insert(:user, is_admin: true)
    insert(:user, is_moderator: true)
    clear_config([:instance, :moderator_privileges], [])
    assert recipients(make_report()) == [admin.id]
  end

  test "explicit moderator-only report policy does not hard-code administrators" do
    insert(:user, is_admin: true)
    moderator = insert(:user, is_moderator: true)
    clear_config([:instance, :admin_privileges], [])
    assert recipients(make_report()) == [moderator.id]
  end

  test "no report role grants produce no report notifications" do
    insert(:user, is_admin: true)
    insert(:user, is_moderator: true)
    clear_config([:instance, :admin_privileges], [])
    clear_config([:instance, :moderator_privileges], [])
    assert recipients(make_report()) == []
  end

  test "malformed report role grants fail closed rather than crashing" do
    insert(:user, is_admin: true)
    insert(:user, is_moderator: true)
    clear_config([:instance, :admin_privileges], "reports_manage_reports")
    clear_config([:instance, :moderator_privileges], nil)
    assert recipients(make_report()) == []
  end

  test "remote cached actors cannot receive local staff notifications" do
    admin = insert(:user, is_admin: true)
    insert(:user, local: false, is_admin: true)
    insert(:user, local: false, is_moderator: true)
    assert recipients(make_report()) == [admin.id]
  end

  for {role, field} <- [{"administrator", :is_admin}, {"moderator", :is_moderator}] do
    test "#{role} report detail, list and total follow the configured report policy" do
      user = insert(:user, %{unquote(field) => true})
      report = make_report()
      conn = staff_conn(user)

      assert get(conn, "/api/pleroma/admin/reports/#{report.id}")
             |> json_response_and_validate_schema(200)
             |> Map.fetch!("id") == report.id

      legacy = get(conn, "/api/pleroma/admin/reports") |> json_response_and_validate_schema(200)
      assert legacy["total"] == 1
      assert Enum.map(legacy["reports"], & &1["id"]) == [report.id]

      native = get(conn, "/api/v1/admin/reports") |> json_response_and_validate_schema(200)
      assert Enum.map(native, & &1["id"]) == [report.id]

      assert get(conn, "/api/v1/admin/reports/#{report.id}")
             |> json_response_and_validate_schema(200)
             |> Map.fetch!("id") == report.id
    end
  end

  for {description, attributes} <- [
        {"ordinary account", %{}},
        {"inactive administrator", %{is_admin: true, is_active: false}},
        {"remote administrator", %{is_admin: true, local: false}}
      ] do
    test "#{description} cannot read report detail, list or total" do
      user = insert(:user, unquote(Macro.escape(attributes)))
      report = make_report()
      conn = staff_conn(user)

      for path <- [
            "/api/pleroma/admin/reports",
            "/api/pleroma/admin/reports/#{report.id}",
            "/api/v1/admin/reports",
            "/api/v1/admin/reports/#{report.id}"
          ] do
        response = get(conn, path)
        assert response.status in [401, 403]
        refute response.resp_body =~ report.id
      end
    end
  end

  test "revoked report privilege hides existing report notifications in list reads" do
    user = insert(:user, is_admin: true)
    report = make_report()
    assert recipients(report) == [user.id]
    clear_config([:instance, :admin_privileges], [])

    response =
      staff_conn(user)
      |> get("/api/v1/notifications", %{"types" => ["pleroma:report"]})
      |> json_response_and_validate_schema(200)

    assert response == []
  end

  test "revoked report privilege hides an existing notification detail" do
    user = insert(:user, is_admin: true)
    report = make_report()
    notification = Repo.one!(from(n in Notification, where: n.activity_id == ^report.id))
    clear_config([:instance, :admin_privileges], [])

    response = get(staff_conn(user), "/api/v1/notifications/#{notification.id}")
    assert response.status in [403, 404]
    refute response.resp_body =~ report.id
  end

  test "denied mutations cannot resolve a report" do
    user = insert(:user, is_moderator: true)
    report = make_report()
    clear_config([:instance, :moderator_privileges], [])
    response = post(staff_conn(user), "/api/v1/admin/reports/#{report.id}/resolve")
    assert response.status == 403
    assert Pleroma.Activity.get_report(report.id).data["state"] == "open"
  end

  test "native report detail retains legacy HTML and explicit literal comment text" do
    user = insert(:user, is_admin: true)
    report = make_report("Flag <3 & spam")

    detail =
      get(staff_conn(user), "/api/v1/admin/reports/#{report.id}")
      |> json_response_and_validate_schema(200)

    assert detail["pleroma"]["comment_plaintext"] == "Flag <3 & spam"
    assert is_binary(detail["comment"])
  end

  test "revoked report privilege removes private reports from unread counts" do
    user = insert(:user, is_admin: true)
    make_report()
    assert Notification.unread_notifications_count(user) == 1
    clear_config([:instance, :admin_privileges], [])
    assert Notification.unread_notifications_count(user) == 0
  end

  test "a direct notification caller cannot bypass report recipient privileges" do
    user = insert(:user)
    report = make_report()
    assert Notification.create_notification(report, user, do_send: false) == nil
    assert Notification.unread_notifications_count(user) == 0
  end

  test "stream dispatch rechecks report privilege before websocket or push fanout" do
    insert(:user, is_admin: true)
    report = make_report()
    notification = Repo.one!(from(n in Notification, where: n.activity_id == ^report.id))
    clear_config([:instance, :admin_privileges], [])

    with_mock Pleroma.Web.Streamer, [:passthrough],
      stream: fn _, _ -> raise "revoked report notification was streamed" end do
      with_mock Pleroma.Web.Push, [:passthrough],
        send: fn _ -> raise "revoked report notification was pushed" end do
        assert Notification.stream(notification).id == notification.id
      end
    end
  end

  test "role reinstatement can reveal retained report history without regenerating it" do
    user = insert(:user, is_admin: true)
    report = make_report()
    clear_config([:instance, :admin_privileges], [])
    assert Notification.for_user(user) == []
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    assert Enum.map(Notification.for_user(user), & &1.activity_id) == [report.id]
    assert recipients(report) == [user.id]
  end
end

# end of report_privilege_consistency_test.exs
