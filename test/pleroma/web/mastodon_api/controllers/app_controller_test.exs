# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: app_controller_test.exs
# Purpose: Exercise public OAuth application registration and verification.
# Responsibilities: Check storage validation, credential isolation, and API compatibility.
# Does not perform external authentication or create production applications.

defmodule Pleroma.Web.MastodonAPI.AppControllerTest do
  # VAPID configuration is application-global. Running these response-shape
  # assertions beside tests that temporarily clear it makes the expected and
  # rendered payload observe different process-global states.
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.App
  alias Pleroma.Web.Push

  import Pleroma.Factory

  test "apps/verify_credentials", %{conn: conn} do
    user_bound_token = insert(:oauth_token)
    app_bound_token = insert(:oauth_token, user: nil)
    refute app_bound_token.user

    for token <- [app_bound_token, user_bound_token] do
      conn =
        conn
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> get("/api/v1/apps/verify_credentials")

      app = Repo.preload(token, :app).app

      expected =
        %{
          "name" => app.client_name,
          "website" => app.website
        }
        |> Pleroma.Maps.put_if_present(
          "vapid_key",
          Push.vapid_config() |> Keyword.get(:public_key)
        )

      assert expected == json_response_and_validate_schema(conn, 200)
    end
  end

  describe "registration storage boundaries" do
    test "rejects overlong client metadata with a client error", %{conn: conn} do
      prefix = "https://client.example/"
      long_uri = prefix <> String.duplicate("a", 256 - String.length(prefix))

      for {field, value} <- [
            client_name: String.duplicate("a", 256),
            website: long_uri,
            redirect_uris: long_uri
          ] do
        response =
          conn
          |> put_req_header("content-type", "application/json")
          |> post(
            "/api/v1/apps",
            Map.put(%{client_name: "Boundary client", redirect_uris: "."}, field, value)
          )

        assert %{"error" => error} = json_response(response, 400)
        assert is_binary(error)
      end

      assert Repo.aggregate(App, :count) == 0
    end

    test "rejects null-containing names and websites without returning credentials", %{conn: conn} do
      for field <- [:client_name, :website] do
        attrs =
          Map.put(
            %{client_name: "Boundary client", redirect_uris: "."},
            field,
            "before" <> <<0>> <> "after"
          )

        response =
          conn
          |> put_req_header("content-type", "application/json")
          |> post("/api/v1/apps", attrs)

        assert %{"error" => error} = json_response(response, 422)
        assert is_binary(error)
      end

      assert Repo.aggregate(App, :count) == 0
    end

    test "rejects callback arrays whose joined value exceeds the storage limit", %{conn: conn} do
      callback = "myapp://" <> String.duplicate("a", 119)

      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/apps", %{
          client_name: "Boundary client",
          redirect_uris: [callback <> "a", callback]
        })

      assert %{"error" => _} = json_response(response, 422)
      assert Repo.aggregate(App, :count) == 0
    end

    test "preserves multibyte names at the storage boundary", %{conn: conn} do
      name = String.duplicate(<<0xC3, 0xA9>>, 255)

      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/apps", %{client_name: name, redirect_uris: "."})

      assert %{"name" => ^name} = json_response_and_validate_schema(response, 200)
      assert [%App{client_name: ^name}] = Repo.all(App)
    end

    test "rejects names whose code point count exceeds the database limit", %{conn: conn} do
      name = String.duplicate("e" <> <<0xCC, 0x81>>, 128)

      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/apps", %{client_name: name, redirect_uris: "."})

      assert %{"error" => _} = json_response(response, 422)
      assert Repo.aggregate(App, :count) == 0
    end

    test "accepts callback arrays that exactly fill the storage limit", %{conn: conn} do
      callback = "myapp://" <> String.duplicate("a", 119)
      callbacks = callback <> "\n" <> callback

      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/apps", %{
          client_name: "Boundary client",
          redirect_uris: [callback, callback]
        })

      assert %{"redirect_uri" => ^callbacks} = json_response_and_validate_schema(response, 200)
      assert [%App{redirect_uris: ^callbacks}] = Repo.all(App)
    end
  end

  test "creates an oauth app", %{conn: conn} do
    app_attrs = build(:oauth_app)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/apps", %{
        client_name: app_attrs.client_name,
        redirect_uris: app_attrs.redirect_uris
      })

    [app] = Repo.all(App)
    assert %{"client_secret" => secret} = response = json_response_and_validate_schema(conn, 200)
    assert App.client_secret_matches?(app, secret)

    expected =
      %{
        "name" => app.client_name,
        "website" => app.website,
        "client_id" => app.client_id,
        "client_secret" => secret,
        "id" => app.id |> to_string(),
        "redirect_uri" => app.redirect_uris
      }
      |> Pleroma.Maps.put_if_present("vapid_key", Push.vapid_config() |> Keyword.get(:public_key))

    assert expected == response
    assert app.user_id == nil
  end

  test "issues a client secret once and accepts it on both token exchange paths", %{conn: conn} do
    attrs = build(:oauth_app)

    assert %{"client_id" => client_id, "client_secret" => secret} =
             conn
             |> put_req_header("content-type", "application/json")
             |> post("/api/v1/apps", %{
               client_name: attrs.client_name,
               redirect_uris: attrs.redirect_uris
             })
             |> json_response_and_validate_schema(200)

    app = Repo.get_by!(App, client_id: client_id)
    assert %App{client_secret: "sha256$" <> _, issued_client_secret: nil} = app
    refute app.client_secret == secret

    for assigns <- [%{app: app}, %{app: app, admin: true}] do
      response = Pleroma.Web.MastodonAPI.AppView.render("show.json", assigns)
      refute Map.has_key?(response, :client_secret)
    end

    params = %{"grant_type" => "client_credentials"}

    assert %{"access_token" => _} =
             build_conn()
             |> post(
               "/oauth/token",
               Map.merge(params, %{"client_id" => client_id, "client_secret" => secret})
             )
             |> json_response(200)

    authorization = "Basic " <> Base.encode64(client_id <> ":" <> secret)

    assert %{"access_token" => _} =
             build_conn()
             |> put_req_header("authorization", authorization)
             |> post("/oauth/token", params)
             |> json_response(200)

    assert %{"error" => _} =
             build_conn()
             |> post(
               "/oauth/token",
               Map.merge(params, %{"client_id" => client_id, "client_secret" => app.client_secret})
             )
             |> json_response(400)
  end

  test "creates an oauth app with redirect_uris array", %{conn: conn} do
    app_attrs = build(:oauth_app)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/apps", %{
        client_name: app_attrs.client_name,
        redirect_uris: [app_attrs.redirect_uris]
      })

    [app] = Repo.all(App)
    assert %{"client_secret" => secret} = response = json_response_and_validate_schema(conn, 200)
    assert App.client_secret_matches?(app, secret)

    expected =
      %{
        "name" => app.client_name,
        "website" => app.website,
        "client_id" => app.client_id,
        "client_secret" => secret,
        "id" => app.id |> to_string(),
        "redirect_uri" => app.redirect_uris
      }
      |> Pleroma.Maps.put_if_present("vapid_key", Push.vapid_config() |> Keyword.get(:public_key))

    assert expected == response
    assert app.user_id == nil
  end

  test "public registration never returns another app's credentials", %{conn: conn} do
    existing =
      insert(:oauth_app,
        client_name: "Shared client name",
        redirect_uris: "https://client.example/callback"
      )

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/apps", %{
        client_name: existing.client_name,
        redirect_uris: "https://other.example/callback"
      })

    created = json_response_and_validate_schema(conn, 200)

    assert created["client_id"] != existing.client_id
    assert created["client_secret"] != existing.client_secret
    assert Repo.aggregate(App, :count) == 2
  end

  test "creates an oauth app with a user", %{conn: conn} do
    user = insert(:user)
    app_attrs = build(:oauth_app)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> assign(:user, user)
      |> post("/api/v1/apps", %{
        client_name: app_attrs.client_name,
        redirect_uris: app_attrs.redirect_uris
      })

    [app] = Repo.all(App)
    assert %{"client_secret" => secret} = response = json_response_and_validate_schema(conn, 200)
    assert App.client_secret_matches?(app, secret)

    expected =
      %{
        "name" => app.client_name,
        "website" => app.website,
        "client_id" => app.client_id,
        "client_secret" => secret,
        "id" => app.id |> to_string(),
        "redirect_uri" => app.redirect_uris
      }
      |> Pleroma.Maps.put_if_present("vapid_key", Push.vapid_config() |> Keyword.get(:public_key))

    assert expected == response
    assert app.user_id == user.id
  end

  test "only active staff can register apps requesting administrative scopes", %{conn: conn} do
    attrs = %{
      client_name: "Admin-scoped client",
      redirect_uris: ".",
      scopes: "admin:read"
    }

    anonymous_response =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/apps", attrs)

    assert json_response(anonymous_response, 400)["error"] == "unsupported_scopes"

    ordinary_user = insert(:user)

    user_response =
      conn
      |> assign(:user, ordinary_user)
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/apps", attrs)

    assert json_response(user_response, 400)["error"] == "unsupported_scopes"
    assert Repo.aggregate(App, :count) == 0

    administrator = insert(:user, is_admin: true)

    admin_response =
      conn
      |> assign(:user, administrator)
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/apps", attrs)

    assert %{"client_id" => client_id} = json_response_and_validate_schema(admin_response, 200)
    assert is_binary(client_id)
    assert [%App{user_id: user_id, scopes: ["admin:read"]}] = Repo.all(App)
    assert user_id == administrator.id
  end
end

# end of app_controller_test.exs
