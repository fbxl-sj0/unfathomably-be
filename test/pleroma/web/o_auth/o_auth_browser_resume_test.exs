# Project: Unfathomably browser authorization
# File: o_auth_browser_resume_test.exs
# Purpose: Preserve the requested grant through login and existing sessions.
# Responsibilities: Form fields, PKCE exchange, consent and framing boundaries.
# Does not follow external callbacks, create production users, or test MCP.

defmodule Pleroma.Web.OAuth.OAuthBrowserResumeTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory
  import Ecto.Query, only: [where: 2]

  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.Authorization

  setup do
    app =
      insert(:oauth_app,
        redirect_uris: "https://client.example/callback",
        scopes: ["read:statuses", "read:notifications"]
      )

    verifier = String.duplicate("v", 43)
    challenge = :crypto.hash(:sha256, verifier) |> Base.url_encode64(padding: false)

    params = %{
      "client_id" => app.client_id,
      "redirect_uri" => app.redirect_uris,
      "response_type" => "code",
      "scope" => Enum.join(app.scopes, " "),
      "state" => "state & \"quoted\" + /?=#",
      "code_challenge" => challenge,
      "code_challenge_method" => "S256"
    }

    {:ok, app: app, params: params, verifier: verifier}
  end

  test "anonymous login form resumes the complete code request after credentials are supplied", %{
    app: app,
    params: params,
    verifier: verifier
  } do
    response = get(build_conn(), "/oauth/authorize", params)
    assert_form(response, params)
    refute response.resp_body =~ app.client_secret
    assert authorization_count(app) == 0
    assert get_resp_header(response, "location") == []

    user = insert(:user)
    attrs = Map.merge(params, %{"name" => user.nickname, "password" => "test"})

    callback =
      build_conn()
      |> post("/oauth/authorize", %{"authorization" => attrs})
      |> redirected_to()
      |> URI.parse()

    query = URI.decode_query(callback.query)
    assert query["state"] == params["state"]
    refute Map.has_key?(query, "access_token")
    auth = Repo.get_by!(Authorization, app_id: app.id, token: query["code"])
    assert auth.user_id == user.id
    assert auth.redirect_uri == params["redirect_uri"]
    assert auth.code_challenge == params["code_challenge"]
    assert auth.code_challenge_method == "S256"
    assert MapSet.new(auth.scopes) == MapSet.new(app.scopes)

    exchange = %{
      "grant_type" => "authorization_code",
      "client_id" => app.client_id,
      "client_secret" => app.client_secret,
      "redirect_uri" => params["redirect_uri"],
      "code" => auth.token
    }

    assert %{"error" => _} =
             build_conn() |> post("/oauth/token", exchange) |> json_response(400)

    refute Repo.get!(Authorization, auth.id).used

    result =
      build_conn()
      |> post("/oauth/token", Map.put(exchange, "code_verifier", verifier))
      |> json_response(200)

    assert is_binary(result["access_token"])
    assert MapSet.new(String.split(result["scope"])) == MapSet.new(app.scopes)
    assert Repo.get!(Authorization, auth.id).used
  end

  test "anonymous consent without login credentials cannot create a grant", %{
    app: app,
    params: params
  } do
    response = post(build_conn(), "/oauth/authorize", %{"authorization" => params})
    assert response.status in [200, 400, 401, 403]
    assert get_resp_header(response, "location") == []
    assert authorization_count(app) == 0
  end

  for force_login <- [nil, "false"] do
    test "existing client session retains code/PKCE consent with force_login #{inspect(force_login)}",
         %{app: app, params: params, verifier: verifier} do
      user = insert(:user)
      token = insert(:oauth_token, user: user, app: app, scopes: ["read"])

      params =
        if unquote(force_login),
          do: Map.put(params, "force_login", unquote(force_login)),
          else: params

      response = authenticated(token) |> get("/oauth/authorize", params)
      assert_form(response, params)
      assert get_resp_header(response, "location") == []
      assert authorization_count(app) == 0

      response =
        authenticated(token)
        |> post("/oauth/authorize", %{
          "authorization" => Map.put(params, "scope", ["read:statuses"])
        })

      callback = response |> redirected_to() |> URI.parse()
      query = URI.decode_query(callback.query)
      assert callback.host == "client.example"
      assert query["state"] == params["state"]
      refute Map.has_key?(query, "access_token")
      auth = Repo.get_by!(Authorization, app_id: app.id, token: query["code"])
      assert auth.scopes == ["read:statuses"]
      assert auth.code_challenge == params["code_challenge"]
      assert auth.code_challenge_method == "S256"
      assert auth.redirect_uri == params["redirect_uri"]

      exchange = %{
        "grant_type" => "authorization_code",
        "client_id" => app.client_id,
        "client_secret" => app.client_secret,
        "redirect_uri" => params["redirect_uri"],
        "code" => auth.token,
        "code_verifier" => String.duplicate("w", 43)
      }

      assert %{"error" => _} =
               build_conn() |> post("/oauth/token", exchange) |> json_response(400)

      refute Repo.get!(Authorization, auth.id).used

      result =
        build_conn()
        |> post("/oauth/token", Map.put(exchange, "code_verifier", verifier))
        |> json_response(200)

      assert is_binary(result["access_token"])
      assert result["scope"] == "read:statuses"
      assert Repo.get!(Authorization, auth.id).used
    end
  end

  test "existing sessions also retain consent for out-of-band code requests", %{
    app: app,
    params: params
  } do
    app =
      app |> Ecto.Changeset.change(redirect_uris: "urn:ietf:wg:oauth:2.0:oob") |> Repo.update!()

    token = insert(:oauth_token, app: app, scopes: ["read"])
    params = Map.put(params, "redirect_uri", app.redirect_uris)
    response = authenticated(token) |> get("/oauth/authorize", params)
    assert_form(response, params)
    assert authorization_count(app) == 0
  end

  test "code consent preserves an allowed native callback port without leaking a bearer", %{
    app: app,
    params: params
  } do
    app =
      app |> Ecto.Changeset.change(redirect_uris: "http://127.0.0.1/callback") |> Repo.update!()

    token = insert(:oauth_token, app: app, scopes: ["read"])
    params = Map.put(params, "redirect_uri", "http://127.0.0.1:43123/callback")
    assert_form(authenticated(token) |> get("/oauth/authorize", params), params)

    callback =
      authenticated(token)
      |> post("/oauth/authorize", %{"authorization" => params})
      |> redirected_to()
      |> URI.parse()

    assert callback.host == "127.0.0.1" and callback.port == 43_123
    query = URI.decode_query(callback.query)
    assert is_binary(query["code"])
    refute Map.has_key?(query, "access_token")
  end

  for enabled <- [false, true] do
    test "authorization framing and cache protection survive general HTTP security #{enabled}", %{
      params: params
    } do
      clear_config([:http_security, :enabled], unquote(enabled))
      response = get(build_conn(), "/oauth/authorize", params)
      assert response.status == 200
      assert get_resp_header(response, "x-frame-options") == ["DENY"]
      assert get_resp_header(response, "cache-control") == ["private, no-store"]
      policies = get_resp_header(response, "content-security-policy")
      assert "frame-ancestors 'none'" in policies

      if unquote(enabled) do
        assert Enum.any?(policies, &String.contains?(&1, "default-src"))
      end
    end
  end

  defp authenticated(token),
    do: build_conn() |> put_req_header("authorization", "Bearer " <> token.token)

  defp assert_form(response, params) do
    html = html_response(response, 200)
    document = Floki.parse_document!(html)

    for field <-
          ~w(client_id redirect_uri response_type state code_challenge code_challenge_method) do
      assert Floki.attribute(document, ~s(input[name="authorization[#{field}]"]), "value") == [
               params[field]
             ]
    end

    checked =
      Floki.attribute(document, ~s(input[name="authorization[scope][]"][checked]), "value")

    assert Enum.sort(checked) == Enum.sort(String.split(params["scope"]))
  end

  defp authorization_count(app),
    do: Repo.aggregate(where(Authorization, app_id: ^app.id), :count, :id)
end

# end of o_auth_browser_resume_test.exs
