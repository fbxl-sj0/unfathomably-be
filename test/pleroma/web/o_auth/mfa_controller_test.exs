# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.OAuth.MFAControllerTest do
  use Pleroma.Web.ConnCase, async: false
  import Pleroma.Factory
  import Pleroma.Tests.Helpers, only: [clear_config: 2]

  alias Pleroma.MFA
  alias Pleroma.MFA.BackupCodes
  alias Pleroma.MFA.TOTP
  alias Pleroma.Repo
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.OAuthController

  setup %{conn: conn} do
    otp_secret = TOTP.generate_secret()

    user =
      insert(:user,
        multi_factor_authentication_settings: %MFA.Settings{
          enabled: true,
          backup_codes: [Pleroma.Password.Pbkdf2.hash_pwd_salt("test-code")],
          totp: %MFA.Settings.TOTP{secret: otp_secret, confirmed: true}
        }
      )

    app = insert(:oauth_app)
    {:ok, conn: conn, user: user, app: app}
  end

  describe "show" do
    setup %{conn: conn, user: user, app: app} do
      mfa_token =
        insert(:mfa_token,
          user: user,
          authorization: build(:oauth_authorization, app: app, scopes: ["write"])
        )

      {:ok, conn: conn, mfa_token: mfa_token}
    end

    test "GET /oauth/mfa without a challenge token responds with bad request", %{conn: conn} do
      conn = get(conn, "/oauth/mfa")

      assert conn.status == 400
      assert conn.resp_body == "Missing MFA challenge token"
    end

    test "GET /oauth/mfa renders mfa forms", %{conn: conn, mfa_token: mfa_token} do
      conn =
        get(
          conn,
          "/oauth/mfa",
          %{
            "mfa_token" => mfa_token.token,
            "state" => "a_state",
            "redirect_uri" => "http://localhost:8080/callback"
          }
        )

      assert response = html_response(conn, 200)
      assert response =~ "Two-factor authentication"
      assert response =~ mfa_token.token
      assert response =~ "http://localhost:8080/callback"
    end

    test "GET /oauth/mfa renders mfa recovery forms", %{conn: conn, mfa_token: mfa_token} do
      conn =
        get(
          conn,
          "/oauth/mfa",
          %{
            "mfa_token" => mfa_token.token,
            "state" => "a_state",
            "redirect_uri" => "http://localhost:8080/callback",
            "challenge_type" => "recovery"
          }
        )

      assert response = html_response(conn, 200)
      assert response =~ "Two-factor recovery"
      assert response =~ mfa_token.token
      assert response =~ "http://localhost:8080/callback"
    end
  end

  describe "verify" do
    setup %{conn: conn, user: user, app: app} do
      mfa_token =
        insert(:mfa_token,
          user: user,
          authorization: build(:oauth_authorization, app: app, scopes: ["write"])
        )

      {:ok, conn: conn, user: user, mfa_token: mfa_token, app: app}
    end

    test "POST /oauth/mfa/verify, verify totp code", %{
      conn: conn,
      user: user,
      mfa_token: mfa_token,
      app: app
    } do
      otp_token = TOTP.generate_token(user.multi_factor_authentication_settings.totp.secret)

      conn =
        conn
        |> post("/oauth/mfa/verify", %{
          "mfa" => %{
            "mfa_token" => mfa_token.token,
            "challenge_type" => "totp",
            "code" => otp_token,
            "state" => "a_state",
            "redirect_uri" => OAuthController.default_redirect_uri(app)
          }
        })

      target = redirected_to(conn)
      target_url = %URI{URI.parse(target) | query: nil} |> URI.to_string()
      query = URI.parse(target).query |> URI.query_decoder() |> Map.new()
      assert %{"state" => "a_state", "code" => code} = query
      assert target_url == OAuthController.default_redirect_uri(app)
      auth = Repo.get_by(Authorization, token: code)
      assert auth.scopes == ["write"]
    end

    test "POST /oauth/mfa/verify, verify recovery code", %{
      conn: conn,
      mfa_token: mfa_token,
      app: app
    } do
      conn =
        conn
        |> post("/oauth/mfa/verify", %{
          "mfa" => %{
            "mfa_token" => mfa_token.token,
            "challenge_type" => "recovery",
            "code" => "test-code",
            "state" => "a_state",
            "redirect_uri" => OAuthController.default_redirect_uri(app)
          }
        })

      target = redirected_to(conn)
      target_url = %URI{URI.parse(target) | query: nil} |> URI.to_string()
      query = URI.parse(target).query |> URI.query_decoder() |> Map.new()
      assert %{"state" => "a_state", "code" => code} = query
      assert target_url == OAuthController.default_redirect_uri(app)
      auth = Repo.get_by(Authorization, token: code)
      assert auth.scopes == ["write"]
    end
  end

  describe "external identity binding" do
    setup %{conn: conn, user: user, app: app} do
      registration = insert(:registration, user: nil)
      auth = insert(:oauth_authorization, user: user, app: app, scopes: ["write"])
      token = insert(:mfa_token, user: user, authorization: auth)

      conn =
        Plug.Test.init_test_session(conn, %{
          registration_id: registration.id,
          oauth_registration_binding: %{
            "registration_id" => registration.id,
            "user_id" => user.id,
            "authorization_id" => auth.id
          }
        })

      params = %{
        "mfa_token" => token.token,
        "challenge_type" => "totp",
        "code" => TOTP.generate_token(user.multi_factor_authentication_settings.totp.secret),
        "redirect_uri" => OAuthController.default_redirect_uri(app),
        "state" => "identity-link"
      }

      {:ok, conn: conn, registration: registration, auth: auth, params: params}
    end

    for type <- ["totp", "recovery"] do
      test "binds the original identity after valid #{type}", %{
        conn: conn,
        user: user,
        registration: registration,
        auth: auth,
        params: params
      } do
        params =
          if unquote(type) == "recovery",
            do: Map.merge(params, %{"challenge_type" => "recovery", "code" => "test-code"}),
            else: params

        conn = post(conn, "/oauth/mfa/verify", %{"mfa" => params})
        query = conn |> redirected_to() |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

        assert query == %{"code" => auth.token, "state" => "identity-link"}
        assert Repo.get!(Pleroma.Registration, registration.id).user_id == user.id
        assert get_session(conn, :oauth_registration_binding) == nil
        assert get_session(conn, :registration_id) == nil
      end
    end

    test "invalid code keeps the identity unbound and allows retry", %{
      conn: conn,
      registration: registration,
      params: params
    } do
      conn = post(conn, "/oauth/mfa/verify", %{"mfa" => Map.put(params, "code", "invalid")})

      assert html_response(conn, 401) =~ "Two-factor authentication failed"
      assert Repo.get!(Pleroma.Registration, registration.id).user_id == nil
      assert get_session(conn, :oauth_registration_binding)["registration_id"] == registration.id
      refute get_resp_header(conn, "location") != []
    end

    for field <- ["registration_id", "user_id", "authorization_id"] do
      test "rejects mismatched #{field} before consuming a recovery code", %{
        conn: conn,
        user: user,
        registration: registration,
        params: params
      } do
        marker = get_session(conn, :oauth_registration_binding)

        conn =
          put_session(conn, :oauth_registration_binding, Map.put(marker, unquote(field), "other"))

        params = Map.merge(params, %{"challenge_type" => "recovery", "code" => "test-code"})
        conn = post(conn, "/oauth/mfa/verify", %{"mfa" => params})

        assert html_response(conn, 401) =~ "Two-factor authentication failed"
        assert Repo.get!(Pleroma.Registration, registration.id).user_id == nil

        assert Repo.get!(Pleroma.User, user.id).multi_factor_authentication_settings.backup_codes ==
                 user.multi_factor_authentication_settings.backup_codes
      end
    end

    test "a fresh login clears a stale identity-link continuation", %{
      conn: conn,
      user: user,
      app: app,
      registration: registration
    } do
      conn =
        OAuthController.create_authorization(
          Phoenix.Controller.fetch_flash(conn),
          %{
            "authorization" => %{
              "client_id" => app.client_id,
              "redirect_uri" => OAuthController.default_redirect_uri(app),
              "scopes" => ["write"]
            }
          },
          user: user
        )

      assert html_response(conn, 200) =~ "Two-factor authentication"
      assert get_session(conn, :oauth_registration_binding) == nil
      assert Repo.get!(Pleroma.Registration, registration.id).user_id == nil
    end

    test "binding is idempotent for its owner but cannot replace that owner", %{
      user: user,
      registration: registration
    } do
      assert {:ok, first} = Pleroma.Registration.bind_if_unbound(registration, user)
      assert {:ok, second} = Pleroma.Registration.bind_if_unbound(registration, user)
      assert first.id == second.id

      assert {:error, :already_bound} =
               Pleroma.Registration.bind_if_unbound(registration, insert(:user))

      assert Repo.get!(Pleroma.Registration, registration.id).user_id == user.id
    end

    test "does not overwrite an identity bound while the challenge was pending", %{
      conn: conn,
      registration: registration,
      params: params
    } do
      other = insert(:user)
      {:ok, _} = Pleroma.Registration.bind_to_user(registration, other)
      conn = post(conn, "/oauth/mfa/verify", %{"mfa" => params})

      assert html_response(conn, 401) =~ "Two-factor authentication failed"
      assert Repo.get!(Pleroma.Registration, registration.id).user_id == other.id
      assert get_resp_header(conn, "location") == []
    end

    test "rejects an account deactivated after password verification", %{
      conn: conn,
      user: user,
      registration: registration,
      params: params
    } do
      user |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
      conn = post(conn, "/oauth/mfa/verify", %{"mfa" => params})

      assert html_response(conn, 401) =~ "Two-factor authentication failed"
      assert Repo.get!(Pleroma.Registration, registration.id).user_id == nil
      assert get_resp_header(conn, "location") == []
    end
  end

  describe "challenge/totp" do
    test "returns access token with valid code", %{conn: conn, user: user, app: app} do
      otp_token = TOTP.generate_token(user.multi_factor_authentication_settings.totp.secret)

      mfa_token =
        insert(:mfa_token,
          user: user,
          authorization: build(:oauth_authorization, app: app, scopes: ["write"])
        )

      response =
        conn
        |> post("/oauth/mfa/challenge", %{
          "mfa_token" => mfa_token.token,
          "challenge_type" => "totp",
          "code" => otp_token,
          "client_id" => app.client_id,
          "client_secret" => app.client_secret
        })
        |> json_response(:ok)

      ap_id = user.ap_id

      assert match?(
               %{
                 "access_token" => _,
                 "me" => ^ap_id,
                 "refresh_token" => _,
                 "scope" => "write",
                 "token_type" => "Bearer"
               },
               response
             )
    end

    test "returns errors when mfa token invalid", %{conn: conn, user: user, app: app} do
      otp_token = TOTP.generate_token(user.multi_factor_authentication_settings.totp.secret)

      response =
        conn
        |> post("/oauth/mfa/challenge", %{
          "mfa_token" => "XXX",
          "challenge_type" => "totp",
          "code" => otp_token,
          "client_id" => app.client_id,
          "client_secret" => app.client_secret
        })
        |> json_response(400)

      assert response == %{"error" => "Invalid code"}
    end

    test "returns error when otp code is invalid", %{conn: conn, user: user, app: app} do
      mfa_token = insert(:mfa_token, user: user)

      response =
        conn
        |> post("/oauth/mfa/challenge", %{
          "mfa_token" => mfa_token.token,
          "challenge_type" => "totp",
          "code" => "XXX",
          "client_id" => app.client_id,
          "client_secret" => app.client_secret
        })
        |> json_response(400)

      assert response == %{"error" => "Invalid code"}
    end

    test "returns error when client credentails is wrong ", %{conn: conn, user: user} do
      otp_token = TOTP.generate_token(user.multi_factor_authentication_settings.totp.secret)
      mfa_token = insert(:mfa_token, user: user)

      response =
        conn
        |> post("/oauth/mfa/challenge", %{
          "mfa_token" => mfa_token.token,
          "challenge_type" => "totp",
          "code" => otp_token,
          "client_id" => "xxx",
          "client_secret" => "xxx"
        })
        |> json_response(400)

      assert response == %{"error" => "Invalid code"}
    end
  end

  describe "challenge/recovery" do
    setup %{conn: conn} do
      app = insert(:oauth_app)
      {:ok, conn: conn, app: app}
    end

    test "returns access token with valid code", %{conn: conn, app: app} do
      otp_secret = TOTP.generate_secret()

      [code | _] = backup_codes = BackupCodes.generate()

      hashed_codes =
        backup_codes
        |> Enum.map(&Pleroma.Password.Pbkdf2.hash_pwd_salt(&1))

      user =
        insert(:user,
          multi_factor_authentication_settings: %MFA.Settings{
            enabled: true,
            backup_codes: hashed_codes,
            totp: %MFA.Settings.TOTP{secret: otp_secret, confirmed: true}
          }
        )

      mfa_token =
        insert(:mfa_token,
          user: user,
          authorization: build(:oauth_authorization, app: app, scopes: ["write"])
        )

      response =
        conn
        |> post("/oauth/mfa/challenge", %{
          "mfa_token" => mfa_token.token,
          "challenge_type" => "recovery",
          "code" => code,
          "client_id" => app.client_id,
          "client_secret" => app.client_secret
        })
        |> json_response(:ok)

      ap_id = user.ap_id

      assert match?(
               %{
                 "access_token" => _,
                 "me" => ^ap_id,
                 "refresh_token" => _,
                 "scope" => "write",
                 "token_type" => "Bearer"
               },
               response
             )

      error_response =
        conn
        |> post("/oauth/mfa/challenge", %{
          "mfa_token" => mfa_token.token,
          "challenge_type" => "recovery",
          "code" => code,
          "client_id" => app.client_id,
          "client_secret" => app.client_secret
        })
        |> json_response(400)

      assert error_response == %{"error" => "Invalid code"}
    end
  end

  test "browser and API MFA checks share a per-IP rate limit", %{conn: conn, app: app} do
    clear_config([:rate_limit, :mfa_challenge], {60_000, 1})
    conn = %{conn | remote_ip: {8, 8, 4, 4}}

    assert %{"error" => "Invalid code"} =
             conn
             |> post("/oauth/mfa/challenge", %{
               "mfa_token" => "invalid",
               "challenge_type" => "totp",
               "code" => "invalid",
               "client_id" => app.client_id,
               "client_secret" => app.client_secret
             })
             |> json_response(400)

    assert %{"error" => "Throttled"} =
             conn
             |> post("/oauth/mfa/verify", %{
               "mfa" => %{
                 "mfa_token" => "invalid",
                 "challenge_type" => "totp",
                 "code" => "invalid"
               }
             })
             |> json_response(429)
  end
end
