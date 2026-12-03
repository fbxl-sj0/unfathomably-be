# Project: Unfathomably OAuth security
# File: grant_proof_current_state_test.exs
# Purpose: Bind exchange proof to the current claimed authorization row.
# Responsibilities: Check redirect/PKCE changes and rollback of rejected claims.
# Does not contact an external authorization server or claim HA concurrency coverage.

defmodule Pleroma.Web.OAuth.GrantProofCurrentStateTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token

  import Pleroma.Factory

  @verifier String.duplicate("B", 43)
  @redirect "https://client.example/callback"

  test "a stale unprotected code cannot bypass its current PKCE challenge" do
    {app, auth} = grant()
    require_pkce(auth)
    assert {:error, :invalid_code_verifier} = Token.exchange_token(app, auth)
    refute Repo.get!(Authorization, auth.id).used
    assert Repo.all(Token) == []
  end

  test "the current PKCE verifier is accepted and consumes the code" do
    {app, auth} = grant()
    require_pkce(auth)
    assert {:ok, _token} = Token.exchange_token(app, auth, %{"code_verifier" => @verifier})
    assert Repo.get!(Authorization, auth.id).used
  end

  test "a stale unbound redirect cannot bypass its current redirect binding" do
    {app, auth} = grant()
    auth |> Ecto.Changeset.change(redirect_uri: @redirect) |> Repo.update!()
    assert {:error, :redirect_uri_mismatch} = Token.exchange_token(app, auth)
    refute Repo.get!(Authorization, auth.id).used
    assert Repo.all(Token) == []
  end

  test "the current redirect is accepted without rewriting its identity" do
    {app, auth} = grant()
    auth |> Ecto.Changeset.change(redirect_uri: @redirect) |> Repo.update!()
    assert {:ok, _token} = Token.exchange_token(app, auth, %{"redirect_uri" => @redirect})
    assert Repo.get!(Authorization, auth.id).used
  end

  defp require_pkce(auth) do
    auth
    |> Ecto.Changeset.change(code_challenge: @verifier, code_challenge_method: "plain")
    |> Repo.update!()
  end

  defp grant do
    app = insert(:oauth_app, scopes: ["read"])
    user = insert(:user)
    {:ok, auth} = Authorization.create_authorization(app, user, app.scopes)
    {app, auth}
  end
end

# end of grant_proof_current_state_test.exs
