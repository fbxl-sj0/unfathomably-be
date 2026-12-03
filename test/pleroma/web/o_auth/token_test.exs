# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: token_test.exs
# Purpose: Exercise token exchange, revocation and bounded credential retention.
# Responsibilities: Use registered callbacks while testing credential lifetimes.
# This file intentionally does NOT contact real OAuth clients.

defmodule Pleroma.Web.OAuth.TokenTest do
  use Pleroma.DataCase, async: true
  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.App
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token

  import Pleroma.Factory

  test "exchanges a auth token for an access token, preserving `scopes`" do
    {:ok, app} =
      Repo.insert(
        App.register_changeset(%App{}, %{
          client_name: "client",
          scopes: ["read", "write"],
          redirect_uris: "https://client.example/callback"
        })
      )

    user = insert(:user)

    {:ok, auth} = Authorization.create_authorization(app, user, ["read"])
    assert auth.scopes == ["read"]

    {:ok, token} = Token.exchange_token(app, auth)

    assert token.app_id == app.id
    assert token.user_id == user.id
    assert token.scopes == auth.scopes
    assert String.length(token.token) > 10
    assert String.length(token.refresh_token) > 10

    auth = Repo.get(Authorization, auth.id)
    {:error, "already used"} = Token.exchange_token(app, auth)
  end

  test "deletes all tokens of a user" do
    {:ok, app1} =
      Repo.insert(
        App.register_changeset(%App{}, %{
          client_name: "client1",
          scopes: ["scope"],
          redirect_uris: "https://client.example/callback"
        })
      )

    {:ok, app2} =
      Repo.insert(
        App.register_changeset(%App{}, %{
          client_name: "client2",
          scopes: ["scope"],
          redirect_uris: "https://client.example/callback"
        })
      )

    user = insert(:user)

    {:ok, auth1} = Authorization.create_authorization(app1, user)
    {:ok, auth2} = Authorization.create_authorization(app2, user)

    {:ok, _token1} = Token.exchange_token(app1, auth1)
    {:ok, _token2} = Token.exchange_token(app2, auth2)

    {tokens, _} = Token.delete_user_tokens(user)

    assert tokens == 2
  end

  test "deactivating a user revokes their OAuth credentials" do
    app = insert(:oauth_app, scopes: ["read", "write"])
    user = insert(:user)
    other_user = insert(:user)

    {:ok, authorization} = Authorization.create_authorization(app, user)
    {:ok, token} = Token.create(app, user)
    {:ok, other_token} = Token.create(app, other_user)

    assert {:ok, _} = Pleroma.User.set_activation(user, false)
    assert Repo.get(Token, token.id) == nil
    assert Repo.get(Authorization, authorization.id) == nil
    assert Repo.get(Token, other_token.id)
    assert {:error, :not_found} = Token.get_by_token(token.token)

    assert {:ok, _} = Pleroma.User.set_activation(user, true)
    assert Repo.get(Token, token.id) == nil
  end

  test "prunes only the oldest active tokens above the per-user limit" do
    app = insert(:oauth_app, scopes: ["read", "write"])
    user = insert(:user)
    other_user = insert(:user)

    tokens =
      for _ <- 1..4 do
        {:ok, token} = Token.create(app, user)
        token
      end

    {:ok, other_token} = Token.create(app, other_user)

    assert Token.prune_excess_active_tokens(2) == 2

    remaining_ids = user |> Token.get_user_tokens() |> Enum.map(& &1.id) |> MapSet.new()
    expected_ids = tokens |> Enum.reverse() |> Enum.take(2) |> Enum.map(& &1.id) |> MapSet.new()

    assert remaining_ids == expected_ids
    assert Enum.map(Token.get_user_tokens(other_user), & &1.id) == [other_token.id]
  end
end

# end of token_test.exs
