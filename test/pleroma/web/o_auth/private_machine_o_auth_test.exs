# Unfathomably private_machine_o_auth_test.exs
# Exercise real private-instance routes and explicit credential ownership.
# Does not create MCP endpoints, contact providers or modify production data.
defmodule Pleroma.Web.OAuth.PrivateMachineOAuthTest do
  use Pleroma.Web.ConnCase, async: false
  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.Token
  import Pleroma.Factory

  setup do
    clear_config([:instance, :public], false)
    clear_config([:auth, :basic_auth], false)
    user = insert(:user)
    app = insert(:oauth_app, scopes: ["read", "write"])
    token = insert(:oauth_token, user: user, app: app, scopes: ["read:accounts"])
    %{user: user, app: app, token: token}
  end

  defp cookie(conn, token), do: Plug.Test.init_test_session(conn, %{oauth_token: token.token})
  defp bearer(conn, token), do: put_req_header(conn, "authorization", "Bearer " <> token.token)

  defp api_error(response, status) do
    assert %{"error" => _} = json_response(response, status)
    assert get_resp_header(response, "location") == []
    if status == 401, do: assert(get_resp_header(response, "www-authenticate") != [])
    response
  end

  test "a scoped bearer works without a browser session", %{conn: conn, token: token, user: user} do
    assert %{"id" => id} =
             conn
             |> bearer(token)
             |> get("/api/v1/accounts/verify_credentials")
             |> json_response(200)

    assert id == user.id
  end

  test "anonymous machine requests get JSON rather than a browser redirect", %{conn: conn} do
    conn |> get("/api/v1/accounts/verify_credentials") |> api_error(401)
  end

  test "legacy sessions work when no explicit header was supplied", %{
    conn: conn,
    token: token,
    user: user
  } do
    assert %{"id" => id} =
             conn
             |> cookie(token)
             |> get("/api/v1/accounts/verify_credentials")
             |> json_response(200)

    assert id == user.id
  end

  test "a session does not bypass endpoint scopes", %{conn: conn, app: app, user: user} do
    limited = insert(:oauth_token, user: user, app: app, scopes: ["write:statuses"])
    conn |> cookie(limited) |> get("/api/v1/accounts/verify_credentials") |> api_error(403)
  end

  @tag :counterfactual
  test "an explicit malformed header cannot select a valid browser session", %{
    conn: conn,
    token: token
  } do
    conn
    |> cookie(token)
    |> put_req_header("authorization", "Bearer")
    |> get("/api/v1/accounts/verify_credentials")
    |> api_error(401)
  end

  for kind <- [:other_scheme, :basic, :trailing_data, :comma, :duplicate] do
    @kind kind
    test "#{kind} headers cannot borrow a session or match a Bearer fragment", %{
      conn: conn,
      token: token
    } do
      header =
        case @kind do
          :other_scheme -> "Unknown Bearer " <> token.token
          :basic -> "Basic invalid"
          :trailing_data -> "Bearer " <> token.token <> " garbage"
          :comma -> "Bearer " <> token.token <> ", other"
          :duplicate -> "Bearer " <> token.token
        end

      conn = conn |> cookie(token) |> put_req_header("authorization", header)

      conn =
        if @kind == :duplicate,
          do: %{conn | req_headers: [{"authorization", "Bearer invalid"} | conn.req_headers]},
          else: conn

      conn |> get("/api/v1/accounts/verify_credentials") |> api_error(401)
    end
  end

  test "a valid explicit bearer owns identity instead of the cookie", %{
    conn: conn,
    app: app,
    token: token
  } do
    other = insert(:user)
    explicit = insert(:oauth_token, user: other, app: app, scopes: ["read:accounts"])

    assert %{"id" => id} =
             conn
             |> cookie(token)
             |> bearer(explicit)
             |> get("/api/v1/accounts/verify_credentials")
             |> json_response(200)

    assert id == other.id
  end

  test "private instance metadata stays discoverable", %{conn: conn} do
    assert %{"version" => _} = conn |> get("/api/v1/instance") |> json_response(200)
  end

  @tag :counterfactual
  test "token responses forbid cache reuse", %{conn: conn, app: app} do
    response =
      post(conn, "/oauth/token", %{
        grant_type: "client_credentials",
        client_id: app.client_id,
        client_secret: app.client_secret
      })

    assert %{"access_token" => _} = json_response(response, 200)
    assert get_resp_header(response, "cache-control") == ["no-store"]
    assert get_resp_header(response, "pragma") == ["no-cache"]
  end

  test "authorization code exchange needs no browser session", %{conn: conn, app: app, user: user} do
    auth = insert(:oauth_authorization, app: app, user: user, scopes: ["read:accounts"])

    response =
      post(conn, "/oauth/token", %{
        grant_type: "authorization_code",
        code: auth.token,
        redirect_uri: app.redirect_uris,
        client_id: app.client_id,
        client_secret: app.client_secret
      })

    assert %{"access_token" => token} = json_response(response, 200)
    assert %Token{user_id: id} = Repo.get_by(Token, token: token)
    assert id == user.id
  end

  test "refresh needs no browser session", %{conn: conn, app: app, token: token} do
    response =
      post(conn, "/oauth/token", %{
        grant_type: "refresh_token",
        refresh_token: token.refresh_token,
        client_id: app.client_id,
        client_secret: app.client_secret
      })

    assert %{"access_token" => _, "refresh_token" => _} = json_response(response, 200)
  end

  test "revocation needs no browser session", %{conn: conn, token: token} do
    response = post(conn, "/oauth/revoke", %{token: token.token})
    assert json_response(response, 200) == %{}
    refute Repo.get(Token, token.id)
    assert get_resp_header(response, "cache-control") == ["no-store"]
  end

  @tag :counterfactual
  test "an invalid authorization code is a normal machine error", %{conn: conn, app: app} do
    conn
    |> post("/oauth/token", %{
      grant_type: "authorization_code",
      code: "!",
      client_id: app.client_id,
      client_secret: app.client_secret
    })
    |> api_error(400)
  end

  for {name, value} <- [
        {"null", nil},
        {"array", []},
        {"map", %{}},
        {"integer", 1},
        {"bad escape", "%xx"},
        {"oversized", String.duplicate("a", 8_193)}
      ] do
    @value value
    test "invalid #{name} authorization code does not raise", %{conn: conn, app: app} do
      conn
      |> post("/oauth/token", %{
        grant_type: "authorization_code",
        code: @value,
        client_id: app.client_id,
        client_secret: app.client_secret
      })
      |> api_error(400)
    end
  end

  for {name, value} <- [
        {"null", nil},
        {"array", []},
        {"map", %{}},
        {"integer", 1},
        {"oversized", String.duplicate("a", 8_193)}
      ] do
    @value value
    test "invalid #{name} refresh token does not raise", %{conn: conn, app: app} do
      conn
      |> post("/oauth/token", %{
        grant_type: "refresh_token",
        refresh_token: @value,
        client_id: app.client_id,
        client_secret: app.client_secret
      })
      |> api_error(400)
    end
  end

  test "malformed revoked values are harmless invalid-token responses", %{conn: conn} do
    for value <- [nil, [], %{}, 1, String.duplicate("a", 8_193)] do
      assert conn |> post("/oauth/revoke", %{token: value}) |> json_response(200) == %{}
    end
  end

  test "missing or blank client secrets cannot exchange tokens", %{conn: conn, app: app} do
    for secret <- [nil, "", "wrong"] do
      conn
      |> post("/oauth/token", %{
        grant_type: "client_credentials",
        client_id: app.client_id,
        client_secret: secret
      })
      |> api_error(400)
    end
  end
end

# end of private_machine_o_auth_test.exs
