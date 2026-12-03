# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: o_auth_plug_test.exs
# Purpose: Cover Unfathomably OAuth credential source and authentication handling.
# Responsibilities: Check malformed inputs, valid tokens, and revocation behavior.
# Does not issue network requests or use production credentials.

defmodule Pleroma.Web.Plugs.OAuthPlugTest do
  use Pleroma.Web.ConnCase, async: true

  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.OAuth.Token.Strategy.Revoke
  alias Pleroma.Web.Plugs.OAuthPlug
  alias Plug.Session

  import Pleroma.Factory

  setup %{conn: conn} do
    user = insert(:user)
    {:ok, oauth_token} = Token.create(insert(:oauth_app, scopes: ["read", "write"]), user)
    %{user: user, token: oauth_token, conn: conn}
  end

  test "it does nothing if a user is assigned", %{conn: conn} do
    conn = assign(conn, :user, %Pleroma.User{})
    ret_conn = OAuthPlug.call(conn, %{})

    assert ret_conn == conn
  end

  test "with valid token (uppercase) in auth header, it assigns the user", %{conn: conn} = opts do
    conn =
      conn
      |> put_req_header("authorization", "BEARER #{opts[:token].token}")
      |> OAuthPlug.call(%{})

    assert conn.assigns[:user] == opts[:user]
  end

  test "records user token activity once per hour across stale reads", %{conn: conn, token: token} do
    authenticate = fn ->
      conn
      |> put_req_header("authorization", "Bearer #{token.token}")
      |> OAuthPlug.call(%{})
    end

    assert token.last_active == nil
    assigned = authenticate.().assigns.token
    assert %NaiveDateTime{} = assigned.last_active
    assert Repo.reload!(token).last_active == assigned.last_active
    assert Repo.reload!(token).updated_at == token.updated_at
    assert authenticate.().assigns.token.last_active == assigned.last_active

    # A peer can have read the same stale token before the other node wrote.
    assert Token.record_activity(token).last_active == nil
    assert Repo.reload!(token).last_active == assigned.last_active

    stale = NaiveDateTime.add(assigned.last_active, -3_601, :second)
    token |> Ecto.Changeset.change(last_active: stale) |> Repo.update!()
    assert NaiveDateTime.after?(authenticate.().assigns.token.last_active, stale)
  end

  test "with valid token (downcase) in auth header, it assigns the user", %{conn: conn} = opts do
    conn =
      conn
      |> put_req_header("authorization", "bearer #{opts[:token].token}")
      |> OAuthPlug.call(%{})

    assert conn.assigns[:user] == opts[:user]
  end

  test "with valid token (downcase) in url parameters, it assigns the user", opts do
    conn =
      :get
      |> build_conn("/?access_token=#{opts[:token].token}")
      |> put_req_header("content-type", "application/json")
      |> fetch_query_params()
      |> OAuthPlug.call(%{})

    assert conn.assigns[:user] == opts[:user]
  end

  test "with valid token (downcase) in body parameters, it assigns the user", opts do
    conn =
      :post
      |> build_conn("/api/v1/statuses", access_token: opts[:token].token, status: "test")
      |> OAuthPlug.call(%{})

    assert conn.assigns[:user] == opts[:user]
  end

  test "with valid token belonging to a deactivated user, it does not assign the user", opts do
    {:ok, _user} = Pleroma.User.set_activation(opts[:user], false)

    conn =
      opts[:conn]
      |> put_req_header("authorization", "bearer #{opts[:token].token}")
      |> OAuthPlug.call(%{})

    refute conn.assigns[:user]
    refute conn.assigns[:token]
  end

  test "with invalid token, it does not assign the user", %{conn: conn} do
    conn =
      conn
      |> put_req_header("authorization", "bearer TTTTT")
      |> OAuthPlug.call(%{})

    refute conn.assigns[:user]
  end

  test "malformed token parameters do not raise or authenticate another token source", opts do
    for value <- [nil, true, 42, [], [opts.token.token], %{"token" => opts.token.token}, ""] do
      conn =
        %{opts.conn | params: %{"access_token" => value}}
        |> put_req_header("authorization", "Bearer #{opts.token.token}")
        |> OAuthPlug.call(%{})

      refute conn.assigns[:user]
      refute conn.assigns[:token]
    end
  end

  test "an array token in the query string is not passed to Ecto" do
    conn =
      :get
      |> build_conn("/?access_token[]=invalid")
      |> fetch_query_params()
      |> OAuthPlug.call(%{})

    refute conn.assigns[:user]
    refute conn.assigns[:token]
  end

  describe "with :oauth_token in session, " do
    setup %{token: oauth_token, conn: conn} do
      session_opts = [
        store: :cookie,
        key: "_test",
        signing_salt: "cooldude"
      ]

      conn =
        conn
        |> Session.call(Session.init(session_opts))
        |> fetch_session()
        |> AuthHelper.put_session_token(oauth_token.token)

      %{conn: conn}
    end

    test "if session-stored token matches a valid OAuth token, assigns :user and :token", %{
      conn: conn,
      user: user,
      token: oauth_token
    } do
      conn = OAuthPlug.call(conn, %{})

      assert conn.assigns.user && conn.assigns.user.id == user.id
      assert conn.assigns.token && conn.assigns.token.id == oauth_token.id
    end

    test "if session-stored token matches an expired OAuth token, does nothing", %{
      conn: conn,
      token: oauth_token
    } do
      expired_valid_until = NaiveDateTime.add(NaiveDateTime.utc_now(), -3600 * 24, :second)

      oauth_token
      |> Ecto.Changeset.change(valid_until: expired_valid_until)
      |> Pleroma.Repo.update()

      ret_conn = OAuthPlug.call(conn, %{})
      assert ret_conn == conn
    end

    test "malformed session credentials do not raise", %{conn: conn} do
      for value <- [nil, true, 42, [], %{"token" => "invalid"}, ""] do
        result =
          conn
          |> put_session(:oauth_token, value)
          |> OAuthPlug.call(%{})

        refute result.assigns[:user]
        refute result.assigns[:token]
      end
    end

    test "if session-stored token matches a revoked OAuth token, does nothing", %{
      conn: conn,
      token: oauth_token
    } do
      Revoke.revoke(oauth_token)

      ret_conn = OAuthPlug.call(conn, %{})
      assert ret_conn == conn
    end
  end
end

# end of o_auth_plug_test.exs
