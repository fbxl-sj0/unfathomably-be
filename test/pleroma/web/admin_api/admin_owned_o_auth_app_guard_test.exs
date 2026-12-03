# Project: Unfathomably
# File: admin_owned_o_auth_app_guard_test.exs
# Purpose: Cover administrator-owned OAuth app boundaries for moderators.
# Responsibilities: Verify protected and permitted item-level requests.
# Does not test authentication or the OAuth scope plug.

defmodule Pleroma.Web.AdminAPI.AdminOwnedOAuthAppGuardTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.App
  alias Pleroma.Web.Plugs.AdminOwnedOAuthAppGuard
  alias Plug.Conn
  alias Plug.Test

  test "moderators cannot access an administrator-owned OAuth app" do
    administrator = insert(:user, is_admin: true)
    moderator = insert(:user, is_moderator: true)
    app = insert(:oauth_app, user: administrator)

    conn = guarded_conn("PATCH", app, moderator)

    assert conn.halted
    assert conn.status == 403
    assert Repo.get!(App, app.id).client_name == app.client_name
  end

  test "moderators retain access to ordinary accounts' OAuth apps" do
    owner = insert(:user)
    moderator = insert(:user, is_moderator: true)
    app = insert(:oauth_app, user: owner)

    conn = guarded_conn("PATCH", app, moderator)

    refute conn.halted
    assert conn.status == nil
  end

  test "administrators retain access to administrator-owned OAuth apps" do
    administrator = insert(:user, is_admin: true)
    app = insert(:oauth_app, user: administrator)

    conn = guarded_conn("DELETE", app, administrator)

    refute conn.halted
    assert conn.status == nil
  end

  defp guarded_conn(method, app, user) do
    Test.conn(method, "/api/pleroma/admin/oauth_app/#{app.id}")
    |> Conn.assign(:user, user)
    |> Map.put(:params, %{"id" => to_string(app.id)})
    |> AdminOwnedOAuthAppGuard.call([])
  end
end

# end of admin_owned_o_auth_app_guard_test.exs
