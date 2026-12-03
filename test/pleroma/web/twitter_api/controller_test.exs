# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: controller_test.exs. Covers confirmation links and scoped session management.
# The OAuth grant tests cover token issuance and exchange.

defmodule Pleroma.Web.TwitterAPI.ControllerTest do
  use Pleroma.Web.ConnCase, async: true

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token

  import Pleroma.Factory

  describe "GET /api/account/confirm_email/:id/:token" do
    setup do
      {:ok, user} =
        insert(:user)
        |> User.confirmation_changeset(set_confirmation: false)
        |> Repo.update()

      refute user.is_confirmed

      [user: user]
    end

    test "it redirects to root url", %{conn: conn, user: user} do
      conn = get(conn, "/api/account/confirm_email/#{user.id}/#{user.confirmation_token}")

      assert 302 == conn.status
    end

    test "it confirms the user account", %{conn: conn, user: user} do
      get(conn, "/api/account/confirm_email/#{user.id}/#{user.confirmation_token}")

      user = User.get_cached_by_id(user.id)

      assert user.is_confirmed
      refute user.confirmation_token
    end

    test "it redirects when a confirmation link is opened again", %{conn: conn, user: user} do
      path = "/api/account/confirm_email/#{user.id}/#{user.confirmation_token}"

      assert 302 == get(conn, path).status
      assert 302 == get(build_conn(), path).status
    end

    test "it returns 404 if user cannot be found by id", %{conn: conn, user: user} do
      conn = get(conn, "/api/account/confirm_email/0/#{user.confirmation_token}")

      assert 404 == conn.status
    end

    test "it returns 400 if token is invalid", %{conn: conn, user: user} do
      conn = get(conn, "/api/account/confirm_email/#{user.id}/wrong_token")

      assert 400 == conn.status
    end
  end

  describe "GET /api/oauth_tokens" do
    setup do
      token = insert(:oauth_token, scopes: ["read", "write"]) |> Repo.preload(:user)

      %{token: token}
    end

    test "renders list", %{token: token} do
      unused = insert(:oauth_token, user: token.user)

      response =
        build_conn()
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> get("/api/oauth_tokens")

      sessions = Map.new(json_response(response, 200), &{&1["id"], &1})
      current = Map.fetch!(sessions, token.id)

      assert Enum.sort(Map.keys(current)) ==
               Enum.sort([
                 "id",
                 "app_name",
                 "valid_until",
                 "scopes",
                 "last_active",
                 "is_current_token"
               ])

      assert {:ok, _, 0} = DateTime.from_iso8601(current["last_active"])
      assert current["is_current_token"] == true
      assert Map.fetch!(sessions, unused.id)["last_active"] == nil
      assert Map.fetch!(sessions, unused.id)["is_current_token"] == false
    end

    test "revoke token", %{token: token} do
      response =
        build_conn()
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> delete("/api/oauth_tokens/#{token.id}")

      tokens = Token.get_user_tokens(token.user)

      assert tokens == []
      assert response.status == 201
    end

    test "revoke all tokens", %{token: token} do
      insert(:oauth_token, user: token.user)
      insert(:oauth_token, user: token.user)

      response =
        build_conn()
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> delete("/api/oauth_tokens")

      tokens = Token.get_user_tokens(token.user)

      assert tokens == []
      assert response.status == 201
    end

    test "scope checks separate session reads and revocation", %{token: token} do
      reader = insert(:oauth_token, user: token.user, scopes: ["read:security"])
      writer = insert(:oauth_token, user: token.user, scopes: ["write:security"])
      status_reader = insert(:oauth_token, user: token.user, scopes: ["read:statuses"])

      read_conn = put_req_header(build_conn(), "authorization", "Bearer #{reader.token}")
      write_conn = put_req_header(build_conn(), "authorization", "Bearer #{writer.token}")
      status_conn = put_req_header(build_conn(), "authorization", "Bearer #{status_reader.token}")

      assert get(read_conn, "/api/oauth_tokens").status == 200
      assert get(write_conn, "/api/oauth_tokens").status == 403
      assert get(status_conn, "/api/oauth_tokens").status == 403
      assert delete(read_conn, "/api/oauth_tokens/#{token.id}").status == 403
      assert delete(read_conn, "/api/oauth_tokens").status == 403
      assert Repo.get(Token, token.id)

      assert delete(write_conn, "/api/oauth_tokens/#{token.id}").status == 201
      refute Repo.get(Token, token.id)
      assert delete(write_conn, "/api/oauth_tokens").status == 201
      assert Token.get_user_tokens(token.user) == []
    end
  end
end

# end of controller_test.exs
