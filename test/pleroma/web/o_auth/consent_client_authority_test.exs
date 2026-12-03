# Unfathomably BE
# ----------------
# File: o_auth/consent_client_authority_test.exs
# Purpose: Exercise real OAuth consent rendering and current-token authority.
# Responsibilities: False force-login compatibility, cross-client consent,
# revoked-token handling and preservation of valid same-client shortcuts.
# Does not authenticate external providers or issue production user activity.

defmodule Pleroma.Web.OAuth.ConsentClientAuthorityTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.OAuth.OAuthController
  alias Pleroma.Web.OAuth.OAuthView

  @callback_url "https://shared-client.example/callback"
  @oob "urn:ietf:wg:oauth:2.0:oob"

  setup %{conn: conn} do
    Gettext.put_locale(Pleroma.Web.Gettext, "en")
    user = insert(:user)

    app =
      insert(:oauth_app,
        client_name: "Native consent first client",
        redirect_uris: @callback_url <> " " <> @oob,
        scopes: ["read"]
      )

    other =
      insert(:oauth_app,
        client_name: "Native consent second client",
        redirect_uris: @callback_url <> " " <> @oob,
        scopes: ["read"]
      )

    token = insert(:oauth_token, user: user, app: app, scopes: ["read"])

    conn =
      conn
      |> Plug.Test.init_test_session(%{})
      |> Phoenix.Controller.fetch_flash()
      |> put_private(:phoenix_endpoint, Endpoint)
      |> Phoenix.Controller.put_view(OAuthView)
      |> Phoenix.Controller.put_layout(false)
      |> assign(:user, user)
      |> assign(:token, token)

    %{conn: conn, app: app, other: other, token: token}
  end

  for flag <- [false, "false", 0, "0", ""] do
    test "false force-login #{inspect(flag)} keeps consent bound to the requested client", %{
      conn: conn,
      other: other,
      token: token
    } do
      params = Map.put(request_params(other), "force_login", unquote(flag))
      response = OAuthController.authorize(conn, params)
      body = html_response(response, 200)
      assert body =~ other.client_name
      assert response.assigns.client_id == other.client_id
      assert response.assigns.app.id == other.id
      refute body =~ token.token
      assert get_resp_header(response, "location") == []
    end
  end

  test "a false flag preserves the same-client registered redirect shortcut", %{
    conn: conn,
    app: app,
    token: token
  } do
    params =
      request_params(app)
      |> Map.put("response_type", "token")
      |> Map.put("force_login", "false")

    response = OAuthController.authorize(conn, params)
    assert response.status == 302
    [location] = get_resp_header(response, "location")
    uri = URI.parse(location)
    assert uri.host == "shared-client.example"
    assert URI.decode_query(uri.query)["access_token"] == token.token
  end

  test "a true flag still requires the normal consent page", %{conn: conn, app: app, token: token} do
    params = Map.put(request_params(app), "force_login", "true")
    response = OAuthController.authorize(conn, params)
    body = html_response(response, 200)
    assert body =~ app.client_name
    refute body =~ token.token
    assert get_resp_header(response, "location") == []
  end

  test "a token revoked after request authentication cannot use the false-flag shortcut", %{
    conn: conn,
    app: app,
    token: token
  } do
    Repo.delete!(token)

    params =
      request_params(app)
      |> Map.put("response_type", "token")
      |> Map.put("force_login", "false")

    response = OAuthController.authorize(conn, params)

    body = html_response(response, 200)
    assert body =~ app.client_name
    refute body =~ token.token
    assert get_resp_header(response, "location") == []
  end

  test "a false flag cannot bypass the required client ID", %{conn: conn, app: app} do
    params = request_params(app) |> Map.delete("client_id") |> Map.put("force_login", "false")
    response = OAuthController.authorize(conn, params)
    assert response.status == 400
    assert get_resp_header(response, "location") == []
  end

  test "a different client cannot display the existing out-of-band bearer token", %{
    conn: conn,
    other: other,
    token: token
  } do
    params =
      request_params(other)
      |> Map.put("response_type", "token")
      |> Map.put("force_login", "false")
      |> Map.put("redirect_uri", @oob)

    response = OAuthController.authorize(conn, params)
    body = html_response(response, 200)
    assert body =~ other.client_name
    refute body =~ token.token
    assert response.assigns.app.id == other.id
  end

  test "a false flag follows the same client authority path as an absent flag", %{
    conn: conn,
    other: other
  } do
    params = request_params(other)
    ordinary = OAuthController.authorize(conn, params)
    explicit = OAuthController.authorize(conn, Map.put(params, "force_login", "false"))
    assert ordinary.status == 200
    assert explicit.status == 200
    assert ordinary.assigns.app.id == other.id
    assert explicit.assigns.app.id == other.id
  end

  defp request_params(app) do
    %{
      "client_id" => app.client_id,
      "redirect_uri" => @callback_url,
      "response_type" => "code",
      "scope" => "read"
    }
  end
end

# end of o_auth/consent_client_authority_test.exs
