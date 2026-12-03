# Project: Unfathomably OAuth security
# File: grant_mutation_authority_test.exs
# Purpose: Protect authorization claims and current-account token issuance.
# Responsibilities: Exercise stale claims, changed owners/scopes, and transaction rollback.
# Does not claim multi-connection HA proof or contact an external authorization server.

defmodule Pleroma.Web.OAuth.GrantMutationAuthorityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token

  import Mock
  import Pleroma.Factory

  test "the same fetched authorization code can be consumed only once" do
    {_app, _user, auth} = grant()
    assert {:ok, current} = Authorization.use_token(auth)
    assert current.used
    assert {:error, "already used"} = Authorization.use_token(auth)
  end

  test "a different application cannot consume the original application's code" do
    {app, _user, auth} = grant()
    other = insert(:oauth_app)
    assert {:error, :invalid_grant} = Token.exchange_token(other, auth)
    refute Repo.get!(Authorization, auth.id).used
    assert {:ok, _token} = Token.exchange_token(app, auth)
  end

  test "a deleted authorization does not mint credentials from its old struct" do
    {app, _user, auth} = grant()
    Repo.delete!(auth)
    assert {:error, "token not found"} = Token.exchange_token(app, auth)
    assert Repo.all(Token) == []
  end

  test "a stored expired code is refused even when the fetched snapshot was valid" do
    {app, _user, auth} = grant()

    auth
    |> Ecto.Changeset.change(valid_until: NaiveDateTime.add(NaiveDateTime.utc_now(), -1))
    |> Repo.update!()

    assert {:error, "token expired"} = Token.exchange_token(app, auth)
    refute Repo.get!(Authorization, auth.id).used
    assert Repo.all(Token) == []
  end

  test "a fresh claim returns the current persisted scopes" do
    {app, _user, auth} = grant()
    auth |> Ecto.Changeset.change(scopes: ["read"]) |> Repo.update!()
    assert {:ok, token} = Token.exchange_token(app, auth)
    assert token.scopes == ["read"]
  end

  test "a changed authorization owner cannot lend its code to the stale owner" do
    {app, _user, auth} = grant()
    other = insert(:user)
    auth |> Ecto.Changeset.change(user_id: other.id) |> Repo.update!()
    assert {:error, "token not found"} = Token.exchange_token(app, auth)
    refute Repo.get!(Authorization, auth.id).used
    assert Repo.all(Token) == []
  end

  test "failed token insertion does not consume the authorization" do
    {app, _user, auth} = grant()

    # Empty scopes are valid. Fail the token write itself after the SQL claim,
    # leaving the real transaction and authorization update in place.
    insert = fn
      %Ecto.Changeset{data: %Token{}} = changeset ->
        {:error, Ecto.Changeset.add_error(changeset, :token, "controlled insertion failure")}

      changeset ->
        :meck.passthrough([changeset])
    end

    with_mock Repo, [:passthrough], insert: insert do
      assert {:error, %Ecto.Changeset{}} = Token.exchange_token(app, auth)
    end

    refute Repo.get!(Authorization, auth.id).used
    assert Repo.all(Token) == []
  end

  test "an exchanged authorization cannot be replayed through the old snapshot" do
    {app, _user, auth} = grant()
    assert {:ok, token} = Token.exchange_token(app, auth)
    assert {:error, "already used"} = Token.exchange_token(app, auth)
    assert Enum.map(Repo.all(Token), & &1.id) == [token.id]
  end

  test "a disabled SQL account cannot exchange its previously issued code" do
    {app, user, auth} = grant()
    user |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
    assert {:error, :invalid_grant} = Token.exchange_token(app, auth)
    refute Repo.get!(Authorization, auth.id).used
    assert Repo.all(Token) == []
  end

  test "a missing SQL account does not issue a user-bound token" do
    app = insert(:oauth_app)
    user = insert(:user)
    Repo.delete!(user)
    assert {:error, :invalid_grant} = Token.create(app, user)
    assert Repo.all(Token) == []
  end

  test "a caller's stale inactive flag does not override the current account" do
    app = insert(:oauth_app, scopes: ~w[read write])
    user = insert(:user)
    assert {:ok, token} = Token.create(app, %{user | is_active: false})
    assert token.user_id == user.id
  end

  test "app-only client-credentials tokens remain supported" do
    app = insert(:oauth_app, scopes: ~w[read write])
    assert {:ok, token} = Token.create(app, %User{})
    assert token.user_id == nil
    assert token.app_id == app.id
  end

  for {field, value} <- [
        {:is_active, false},
        {:password_reset_pending, true},
        {:is_approved, false},
        {:is_confirmed, false}
      ] do
    test "user-bound tokens use current #{field} state" do
      app = insert(:oauth_app)
      user = insert(:user)
      user |> Ecto.Changeset.change([{unquote(field), unquote(value)}]) |> Repo.update!()
      assert {:error, :invalid_grant} = Token.create(app, user)
      assert Repo.all(Token) == []
    end
  end

  defp grant do
    app = insert(:oauth_app, scopes: ["read", "write"])
    user = insert(:user)
    {:ok, auth} = Authorization.create_authorization(app, user, app.scopes)
    {app, user, auth}
  end
end

# end of grant_mutation_authority_test.exs
