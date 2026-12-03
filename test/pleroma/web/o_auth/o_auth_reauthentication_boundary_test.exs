# Project: Unfathomably sensitive authorization
# File: o_auth_reauthentication_boundary_test.exs
# Purpose: Keep API credentials from becoming broader account authority.
# Responsibilities: Grant ceilings, explicit login and real refreshed cookies.
# Does not contact providers, follow callbacks or create production identities.

defmodule Pleroma.Web.OAuth.OAuthReauthenticationBoundaryTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory
  import Ecto.Query, only: [where: 2]

  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.Authorization

  setup do
    user = insert(:user)

    app =
      insert(:oauth_app,
        scopes: ["read", "write"],
        redirect_uris: "https://client.example/callback"
      )

    token = insert(:oauth_token, app: app, user: user, scopes: ["read"])
    {:ok, user: user, app: app, token: token}
  end

  for transport <- [:header, :query, :cookie] do
    test "a narrow #{transport} token cannot approve a broader grant without credentials", %{
      app: app,
      token: token
    } do
      response = submit(unquote(transport), token, request(app, "write"))
      assert grant_count(app) == 0
      assert get_resp_header(response, "location") == []
      assert response.status in [200, 400, 401, 403]
    end
  end

  test "a narrow token cannot authorize a broader different client", %{token: token} do
    other = insert(:oauth_app, scopes: ["write"], redirect_uris: "https://other.example/callback")
    submit(:header, token, request(other, "write"))
    assert grant_count(other) == 0
  end

  test "a different client requires fresh login even for the same read scope", %{token: token} do
    other = insert(:oauth_app, scopes: ["read"], redirect_uris: "https://other.example/callback")
    submit(:header, token, request(other, "read"))
    assert grant_count(other) == 0
  end

  test "omitted scope cannot widen to all registered client scopes", %{app: app, token: token} do
    submit(:header, token, Map.delete(request(app, "read"), "scope"))
    assert grant_count(app) == 0
  end

  test "explicit force_login requires credentials even within the token scope", %{
    app: app,
    token: token
  } do
    submit(:header, token, Map.put(request(app, "read"), "force_login", "true"))
    assert grant_count(app) == 0
  end

  test "an authenticated request cannot ignore an incorrect forced password", %{
    app: app,
    token: token,
    user: user
  } do
    attrs =
      Map.merge(request(app, "read"), %{
        "force_login" => "true",
        "name" => user.nickname,
        "password" => "incorrect"
      })

    submit(:header, token, attrs)
    assert grant_count(app) == 0
  end

  test "correct forced credentials still issue the requested grant", %{
    app: app,
    token: token,
    user: user
  } do
    attrs = Map.merge(request(app, "write"), credentials(user)) |> Map.put("force_login", "true")
    auth = submit(:header, token, attrs) |> granted(app)
    assert auth.user_id == user.id and auth.scopes == ["write"]
  end

  test "fresh credentials can authorize beyond a narrow current token", %{
    app: app,
    token: token,
    user: user
  } do
    auth =
      submit(:header, token, Map.merge(request(app, "write"), credentials(user))) |> granted(app)

    assert auth.user_id == user.id and auth.scopes == ["write"]
  end

  test "anonymous credential login still authorizes the account", %{app: app, user: user} do
    auth =
      build_conn()
      |> post("/oauth/authorize", %{
        "authorization" => Map.merge(request(app, "write"), credentials(user))
      })
      |> granted(app)

    assert auth.user_id == user.id and auth.scopes == ["write"]
  end

  for flag <- [nil, "false"] do
    test "existing root read consent permits read descendants with force_login #{inspect(flag)}",
         %{
           app: app,
           token: token,
           user: user
         } do
      attrs = request(app, "read:statuses")
      attrs = if unquote(flag), do: Map.put(attrs, "force_login", unquote(flag)), else: attrs
      auth = submit(:header, token, attrs) |> granted(app)
      assert auth.user_id == user.id and auth.scopes == ["read:statuses"]
    end
  end

  test "a real refresh-token cookie is not unrestricted human login proof", %{
    app: app,
    token: token
  } do
    response =
      build_conn()
      |> post("/oauth/token", %{
        "grant_type" => "refresh_token",
        "refresh_token" => token.refresh_token,
        "client_id" => app.client_id,
        "client_secret" => app.client_secret
      })

    assert json_response(response, 200)["scope"] == "read"
    response |> recycle() |> post("/oauth/authorize", %{"authorization" => request(app, "write")})
    assert grant_count(app) == 0
  end

  test "force_login renders actual password entry and preserves the flag", %{
    app: app,
    token: token
  } do
    response =
      build_conn()
      |> put_req_header("authorization", "Bearer " <> token.token)
      |> get("/oauth/authorize", Map.put(request(app, "read"), "force_login", "true"))

    document = response |> html_response(200) |> Floki.parse_document!()
    assert length(Floki.find(document, ~s(input[name="authorization[password]"]))) == 1

    assert Floki.attribute(document, ~s(input[name="authorization[force_login]"]), "value") == [
             "true"
           ]
  end

  test "fresh credential login grants the entered identity rather than the old bearer identity",
       %{
         app: app,
         token: token,
         user: user
       } do
    other = insert(:user)

    auth =
      submit(:header, token, Map.merge(request(app, "write"), credentials(other))) |> granted(app)

    assert auth.user_id == other.id
    refute auth.user_id == user.id
  end

  defp request(app, scope),
    do: %{
      "client_id" => app.client_id,
      "redirect_uri" => app.redirect_uris,
      "response_type" => "code",
      "scope" => scope,
      "state" => "reauth-boundary"
    }

  defp credentials(user), do: %{"name" => user.nickname, "password" => "test"}

  defp submit(:header, token, attrs),
    do:
      build_conn()
      |> put_req_header("authorization", "Bearer " <> token.token)
      |> post("/oauth/authorize", %{"authorization" => attrs})

  defp submit(:query, token, attrs),
    do:
      post(build_conn(), "/oauth/authorize?access_token=" <> token.token, %{
        "authorization" => attrs
      })

  defp submit(:cookie, token, attrs),
    do:
      build_conn()
      |> Plug.Test.init_test_session(%{})
      |> AuthHelper.put_session_token(token.token)
      |> post("/oauth/authorize", %{"authorization" => attrs})

  defp granted(response, app) do
    callback = response |> redirected_to() |> URI.parse()
    query = URI.decode_query(callback.query)
    assert query["state"] == "reauth-boundary"
    Repo.get_by!(Authorization, app_id: app.id, token: query["code"])
  end

  defp grant_count(app), do: Repo.aggregate(where(Authorization, app_id: ^app.id), :count, :id)
end

# end of o_auth_reauthentication_boundary_test.exs
