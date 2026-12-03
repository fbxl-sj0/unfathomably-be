# Project: Unfathomably backend
# File: test/pleroma/web/admin_api/controllers/user_deletion_failure_test.exs
# Purpose: Protect account deletion responses and partial-batch audit records.
# Responsibilities: Cover pipeline failures, stopping behavior and missing targets.
# This file does not delete production accounts or create external activities.

defmodule Pleroma.Web.AdminAPI.UserDeletionFailureTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.ModerationLog
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Pipeline

  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :admin_privileges], [:users_delete])
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)

    conn =
      build_conn()
      |> assign(:user, admin)
      |> assign(:token, token)
      |> put_req_header("accept", "application/json")
      |> put_req_header("content-type", "application/json")

    %{admin: admin, conn: conn}
  end

  test "a rejected pipeline is not reported as successful deletion", %{
    admin: admin,
    conn: conn
  } do
    user = insert(:user)

    with_mock Pipeline, [:passthrough],
      common_pipeline: fn data, _options ->
        assert data["actor"] == admin.ap_id
        {:error, :rejected, []}
      end do
      response = delete(conn, "/api/pleroma/admin/users", %{"nicknames" => [user.nickname]})

      assert json_response(response, 400) == %{
               "error" => "Could not delete all requested accounts"
             }

      assert Repo.get!(User, user.id).is_active
      refute Repo.exists?(ModerationLog)
    end
  end

  test "a failed batch records completed removals and stops before later targets", %{
    admin: admin,
    conn: conn
  } do
    first = insert(:user)
    rejected = insert(:user)
    untouched = insert(:user)
    rejected_id = rejected.ap_id
    untouched_id = untouched.ap_id

    with_mock Pipeline, [:passthrough],
      common_pipeline: fn data, options ->
        case data["object"] do
          ^rejected_id ->
            {:error, :rejected, []}

          ^untouched_id ->
            send(self(), :unexpected_later_deletion)
            :meck.passthrough([data, options])

          _ ->
            :meck.passthrough([data, options])
        end
      end do
      response =
        delete(conn, "/api/pleroma/admin/users", %{
          "nicknames" => [first.nickname, rejected.nickname, untouched.nickname]
        })

      assert json_response(response, 400)["error"] ==
               "Could not delete all requested accounts"

      refute Repo.get!(User, first.id).is_active
      assert Repo.get!(User, rejected.id).is_active
      assert Repo.get!(User, untouched.id).is_active
      refute_received :unexpected_later_deletion

      assert ModerationLog.get_log_entry_message(Repo.one!(ModerationLog)) ==
               "@#{admin.nickname} deleted users: @#{first.nickname}"
    end
  end

  test "missing account targets return not found rather than a role-check exception", %{
    conn: conn
  } do
    response =
      delete(conn, "/api/pleroma/admin/users", %{"nicknames" => ["missing-delete-target"]})

    assert json_response(response, 404) == %{"error" => "Not found"}
    refute Repo.exists?(ModerationLog)
  end
end

# end of test/pleroma/web/admin_api/controllers/user_deletion_failure_test.exs
