# Unfathomably BE
# File: admin_scope_permissions_test.exs
# Purpose: Keep OAuth administrative scopes bounded by the current staff role.
# Responsibilities: Cover scope authorization and token issuance boundaries.
# Does not exercise browser consent rendering or remote client behavior.

defmodule Pleroma.Web.OAuth.AdminScopePermissionsTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Web.OAuth.Scopes
  alias Pleroma.Web.OAuth.Token

  test "ordinary scopes remain available to accounts and app-only clients" do
    user = insert(:user)

    assert {:ok, ["read"]} = Scopes.validate_user_scopes(user, ["read"])
    assert {:ok, ["read"]} = Scopes.validate_user_scopes(nil, ["read"])
  end

  test "only active staff may authorize administrative scopes" do
    scopes = ["admin:read", "admin:write:accounts"]
    administrator = insert(:user, is_admin: true)
    moderator = insert(:user, is_moderator: true)
    inactive_administrator = insert(:user, is_admin: true, is_active: false)
    ordinary_user = insert(:user)

    assert {:ok, ^scopes} = Scopes.validate_user_scopes(administrator, scopes)
    assert {:ok, ^scopes} = Scopes.validate_user_scopes(moderator, scopes)

    assert {:error, :unsupported_scopes} =
             Scopes.validate_user_scopes(inactive_administrator, scopes)

    assert {:error, :unsupported_scopes} = Scopes.validate_user_scopes(ordinary_user, scopes)
    assert {:error, :unsupported_scopes} = Scopes.validate_user_scopes(nil, scopes)
  end

  test "token creation rechecks administrative scopes against the locked user role" do
    app = insert(:oauth_app, scopes: ["admin:read"])
    ordinary_user = insert(:user)
    administrator = insert(:user, is_admin: true)

    assert {:error, :unsupported_scopes} =
             Token.create(app, ordinary_user, %{scopes: app.scopes})

    assert {:ok, %{scopes: ["admin:read"]}} =
             Token.create(app, administrator, %{scopes: app.scopes})
  end
end

# end of admin_scope_permissions_test.exs
