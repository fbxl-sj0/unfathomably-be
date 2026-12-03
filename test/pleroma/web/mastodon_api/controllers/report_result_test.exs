# Unfathomably client API: report_result_test.exs
# Prove failed moderation service results are not acknowledged as successful reports.
# Stubs service failures only; does not implement foreign chat review semantics.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.ReportResultTest do
  use Pleroma.Web.ConnCase, async: false

  import Ecto.Changeset
  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Web.CommonAPI

  setup do
    user = insert(:user)
    target = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["write:reports"])

    conn =
      build_conn()
      |> assign(:user, user)
      |> assign(:token, token)
      |> put_req_header("content-type", "application/json")

    %{conn: conn, target: target}
  end

  test "a rejected service result is a client error", context do
    with_mock CommonAPI, [:passthrough],
      report: fn _user, _params -> {:error, "Report rejected"} end do
      conn =
        post(context.conn, "/api/v1/reports", %{account_id: context.target.id, comment: "report"})

      assert json_response(conn, :bad_request) == %{"error" => "Report rejected"}
    end
  end

  test "a visibility rejection does not acknowledge or disclose a report", context do
    with_mock CommonAPI, [:passthrough],
      report: fn _user, _params -> {:error, :visibility_error} end do
      conn =
        post(context.conn, "/api/v1/reports", %{account_id: context.target.id, comment: "report"})

      assert json_response(conn, :not_found) == %{"error" => "Record not found"}
    end
  end

  test "a storage changeset failure is not a successful report", context do
    failed = %Activity{} |> change() |> add_error(:data, "Report could not be saved")

    with_mock CommonAPI, [:passthrough], report: fn _user, _params -> {:error, failed} end do
      conn =
        post(context.conn, "/api/v1/reports", %{account_id: context.target.id, comment: "report"})

      assert json_response(conn, :unprocessable_entity)["error"] =~ "Report could not be saved"
    end
  end
end

# end of report_result_test.exs
