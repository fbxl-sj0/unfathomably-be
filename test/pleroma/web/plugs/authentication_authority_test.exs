# Unfathomably BE: persisted authentication authority
# File: authentication_authority_test.exs
# Purpose: reject stale account/password authority across independently cached nodes.
# Responsibilities: real token, approval, role, password and deletion regressions.
# This file does not use production credentials or contact remote services.

defmodule Pleroma.Web.Plugs.AuthenticationAuthorityTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Plugs.AdminSecretAuthenticationPlug
  alias Pleroma.Web.Plugs.AuthenticationPlug
  alias Pleroma.Web.Plugs.OAuthPlug
  alias Pleroma.Web.Plugs.UserEnabledPlug
  alias Pleroma.Web.Plugs.UserIsAdminPlug

  import Ecto.Query
  import Pleroma.Factory

  setup do
    clear_config([:instance, :account_activation_required], false)
    clear_config([:instance, :account_approval_required], false)
    :ok
  end

  test "OAuth rejects an account disabled behind another node's active cache", %{conn: conn} do
    user = insert(:user)
    token = token_for(user)
    assert %User{is_active: true} = User.get_cached_by_id(user.id)
    update_row(user, is_active: false)

    result = bearer(conn, token)
    refute result.assigns[:user]
    refute result.assigns[:token]
    refute result.assigns[:app]
  end

  test "OAuth accepts a reactivated account despite an inactive cached snapshot", %{conn: conn} do
    user = insert(:user)
    token = token_for(user)
    update_row(user, is_active: false)
    User.invalidate_cache(user)
    assert %User{is_active: false} = User.get_cached_by_id(user.id)
    update_row(user, is_active: true)

    result = bearer(conn, token)
    assert result.assigns.user.id == user.id
    assert result.assigns.user.is_active
    assert result.assigns.token.id == token.id
  end

  test "OAuth uses current staff roles instead of the account cache", %{conn: conn} do
    user = insert(:user, is_admin: true, is_moderator: true)
    token = token_for(user)
    assert %User{is_admin: true} = User.get_cached_by_id(user.id)
    update_row(user, is_admin: false, is_moderator: false)

    result = bearer(conn, token)
    assert result.assigns.user.id == user.id
    refute result.assigns.user.is_admin
    refute result.assigns.user.is_moderator
  end

  test "OAuth session authorization sees a revoked confirmation", %{conn: conn} do
    clear_config([:instance, :account_activation_required], true)
    user = insert(:user, is_confirmed: true)
    token = token_for(user)
    assert %User{is_confirmed: true} = User.get_cached_by_id(user.id)
    update_row(user, is_confirmed: false)

    result = conn |> bearer(token) |> UserEnabledPlug.call(%{})
    refute result.assigns.user
    refute result.assigns.token
  end

  test "the common account boundary drops a stale disabled user and token", %{conn: conn} do
    user = insert(:user)
    token = token_for(user)
    update_row(user, is_active: false)

    result =
      conn |> assign(:user, user) |> assign(:token, token) |> UserEnabledPlug.call(%{})

    refute result.assigns.user
    refute result.assigns.token
    assert result.private.authentication_ignored
  end

  test "the common account boundary rejects a deleted account", %{conn: conn} do
    user = insert(:user)
    Repo.delete!(user)

    result = conn |> assign(:user, user) |> assign(:token, :stale) |> UserEnabledPlug.call(%{})
    refute result.assigns.user
    refute result.assigns.token
  end

  test "the common boundary cannot keep a revoked administrator role", %{conn: conn} do
    user = insert(:user, is_admin: true)
    update_row(user, is_admin: false)

    result = conn |> assign(:user, user) |> UserEnabledPlug.call(%{})
    refute result.assigns.user.is_admin
    denied = UserIsAdminPlug.call(result, %{})
    assert denied.status == 403
    assert denied.halted
  end

  test "the common boundary returns currently granted roles", %{conn: conn} do
    user = insert(:user, is_admin: false, is_moderator: false)
    update_row(user, is_admin: true, is_moderator: true)

    result = conn |> assign(:user, user) |> UserEnabledPlug.call(%{})
    assert result.assigns.user.is_admin
    assert result.assigns.user.is_moderator
    refute result.halted
  end

  test "the common boundary sees current approval rather than a stale approval", %{conn: conn} do
    clear_config([:instance, :account_approval_required], true)
    user = insert(:user, is_approved: true)
    update_row(user, is_approved: false)

    result = conn |> assign(:user, user) |> UserEnabledPlug.call(%{})
    refute result.assigns.user
  end

  test "an unsaved or malformed account identifier cannot become authenticated", %{conn: conn} do
    for id <- [nil, 1, ""] do
      user = %User{id: id, is_active: true, is_admin: true}
      result = conn |> assign(:user, user) |> UserEnabledPlug.call(%{})
      refute result.assigns.user
    end
  end

  test "password authentication rejects a password changed behind discovery's cache", %{
    conn: conn
  } do
    user = insert(:user, password_hash: Pleroma.Password.Pbkdf2.hash_pwd_salt("old-password"))
    update_row(user, password_hash: Pleroma.Password.Pbkdf2.hash_pwd_salt("new-password"))

    result = password(conn, user, "old-password")
    refute result.assigns[:user]
  end

  test "password authentication accepts the current password and roles", %{conn: conn} do
    user =
      insert(:user,
        is_admin: true,
        password_hash: Pleroma.Password.Pbkdf2.hash_pwd_salt("old-password")
      )

    update_row(user,
      is_admin: false,
      password_hash: Pleroma.Password.Pbkdf2.hash_pwd_salt("new-password")
    )

    result = password(conn, user, "new-password")
    assert result.assigns.user.id == user.id
    refute result.assigns.user.is_admin
    assert is_nil(result.assigns.token)
  end

  test "password authentication does not resurrect a deleted account", %{conn: conn} do
    user = insert(:user, password_hash: Pleroma.Password.Pbkdf2.hash_pwd_salt("password"))
    Repo.delete!(user)

    refute password(conn, user, "password").assigns[:user]
  end

  test "the current-user helper never accepts an unsaved identity" do
    assert is_nil(AuthHelper.current_user(%User{}))
    assert is_nil(AuthHelper.current_user(%User{id: 1}))
    assert is_nil(AuthHelper.current_user(%{id: "1"}))
    assert is_nil(AuthHelper.current_user(nil))
  end

  test "the explicitly verified admin secret retains its virtual administrator", %{conn: conn} do
    clear_config(:admin_token, "private-test-secret")

    result =
      conn
      |> put_req_header("x-admin-token", "private-test-secret")
      |> AdminSecretAuthenticationPlug.call(%{})
      |> UserEnabledPlug.call(%{})

    assert result.assigns.user.is_admin
    assert is_nil(result.assigns.user.id)
    refute result.private[:authentication_ignored]
  end

  test "a preassigned virtual administrator does not imply a verified secret", %{conn: conn} do
    clear_config(:admin_token, "private-test-secret")

    result =
      conn
      |> assign(:user, %User{is_admin: true})
      |> AdminSecretAuthenticationPlug.call(%{})
      |> UserEnabledPlug.call(%{})

    refute result.assigns.user
    refute result.private[:admin_secret_authenticated_user]
  end

  test "changing a verified virtual identity invalidates its secret binding", %{conn: conn} do
    clear_config(:admin_token, "private-test-secret")

    verified =
      conn
      |> put_req_header("x-admin-token", "private-test-secret")
      |> AdminSecretAuthenticationPlug.call(%{})

    changed = %{verified.assigns.user | is_moderator: true}
    result = verified |> assign(:user, changed) |> UserEnabledPlug.call(%{})
    refute result.assigns.user
  end

  test "a virtual secret binding cannot override a persisted account's revoked role", %{
    conn: conn
  } do
    user = insert(:user, is_admin: true)
    update_row(user, is_admin: false)

    result =
      conn
      |> assign(:user, user)
      |> put_private(:admin_secret_authenticated_user, user)
      |> UserEnabledPlug.call(%{})

    refute result.assigns.user.is_admin
  end

  test "a supplied secret parameter cannot forge the request-private binding", %{conn: conn} do
    clear_config(:admin_token, "private-test-secret")
    user = %User{is_admin: true}

    result =
      %{conn | params: %{"admin_secret_authenticated_user" => user}}
      |> assign(:user, user)
      |> UserEnabledPlug.call(%{})

    refute result.assigns.user
  end

  defp token_for(user) do
    {:ok, token} = Token.create(insert(:oauth_app, scopes: ["read", "write"]), user)
    token
  end

  defp bearer(conn, token),
    do: conn |> put_req_header("authorization", "Bearer #{token.token}") |> OAuthPlug.call(%{})

  defp password(conn, user, value) do
    conn
    |> assign(:auth_user, user)
    |> assign(:auth_credentials, %{password: value})
    |> AuthenticationPlug.call(%{})
  end

  # A direct update deliberately bypasses this node's cache invalidation, just
  # as a database change on a separately cached HA peer can do.
  defp update_row(user, fields) do
    {1, nil} = Repo.update_all(from(u in User, where: u.id == ^user.id), set: fields)
    :ok
  end
end

# end of authentication_authority_test.exs
