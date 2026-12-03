# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: two_factor_authentication_controller_test.exs
# Purpose: Exercise owner-scoped MFA settings and credential confirmation.
# Responsibilities: HTTP permissions and real OTP/recovery-code workflows.
# Does not use a wall-clock race or weaken production cryptographic validation.

defmodule Pleroma.Web.PleromaAPI.TwoFactorAuthenticationControllerTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import Pleroma.Factory
  alias Pleroma.MFA.Settings
  alias Pleroma.MFA.TOTP

  # Erlang's timestamp tuple supplies the same fixed clock to generation and
  # verification. Keep the original pot implementation and acceptance window;
  # only replace its time input. Serial tests isolate the module-wide mock.
  @totp_timestamp {1_700, 0, 0}

  setup_with_mocks [
    {:pot, [:passthrough],
     [
       totp: fn secret -> :pot.totp(secret, timestamp: @totp_timestamp) end,
       valid_totp: fn token, secret, options ->
         :meck.passthrough([token, secret, Keyword.put(options, :timestamp, @totp_timestamp)])
       end
     ]}
  ] do
    :ok
  end

  describe "GET /api/pleroma/accounts/mfa/settings" do
    test "returns user mfa settings for new user", %{conn: conn} do
      token = insert(:oauth_token, scopes: ["read", "follow"])
      token2 = insert(:oauth_token, scopes: ["write"])

      assert conn
             |> put_req_header("authorization", "Bearer #{token.token}")
             |> get("/api/pleroma/accounts/mfa")
             |> json_response(:ok) == %{
               "settings" => %{"enabled" => false, "totp" => false}
             }

      assert conn
             |> put_req_header("authorization", "Bearer #{token2.token}")
             |> get("/api/pleroma/accounts/mfa")
             |> json_response(403) == %{
               "error" => "Insufficient permissions: read:security."
             }
    end

    test "returns user mfa settings with enabled totp", %{conn: conn} do
      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            enabled: true,
            totp: %Settings.TOTP{secret: "XXX", delivery_type: "app", confirmed: true}
          }
        )

      token = insert(:oauth_token, scopes: ["read", "follow"], user: user)

      assert conn
             |> put_req_header("authorization", "Bearer #{token.token}")
             |> get("/api/pleroma/accounts/mfa")
             |> json_response(:ok) == %{
               "settings" => %{"enabled" => true, "totp" => true}
             }
    end
  end

  describe "GET /api/pleroma/accounts/mfa/backup_codes" do
    test "does not rotate recovery codes before TOTP confirmation", %{conn: conn} do
      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            backup_codes: ["1", "2", "3"],
            totp: %Settings.TOTP{secret: "secret"}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      token2 = insert(:oauth_token, scopes: ["read"])

      assert %{"error" => _} =
               conn
               |> put_req_header("authorization", "Bearer #{token.token}")
               |> get("/api/pleroma/accounts/mfa/backup_codes")
               |> json_response(405)

      settings = refresh_record(user).multi_factor_authentication_settings
      assert settings.totp.secret == "secret"
      assert settings.backup_codes == ["1", "2", "3"]

      assert conn
             |> put_req_header("authorization", "Bearer #{token2.token}")
             |> get("/api/pleroma/accounts/mfa/backup_codes")
             |> json_response(403) == %{
               "error" => "Insufficient permissions: write:security."
             }
    end

    test "does not create recovery codes during an unfinished setup", %{conn: conn} do
      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            backup_codes: [],
            totp: %Settings.TOTP{secret: TOTP.generate_secret(), confirmed: false}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)

      assert %{"error" => _} =
               conn
               |> put_req_header("authorization", "Bearer #{token.token}")
               |> get("/api/pleroma/accounts/mfa/backup_codes")
               |> json_response(405)

      assert refresh_record(user).multi_factor_authentication_settings.backup_codes == []
    end
  end

  describe "POST /api/pleroma/accounts/mfa/backup_codes" do
    test "requires the current factor before replacing active recovery codes", %{conn: conn} do
      old_hash = Pleroma.Password.Pbkdf2.hash_pwd_salt("saved-code")

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            enabled: true,
            backup_codes: [old_hash],
            totp: %Settings.TOTP{
              secret: TOTP.generate_secret(),
              delivery_type: "app",
              confirmed: true
            }
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      auth_conn = put_req_header(conn, "authorization", "Bearer #{token.token}")

      assert %{"error" => _} =
               auth_conn
               |> get("/api/pleroma/accounts/mfa/backup_codes")
               |> json_response(405)

      assert %{"error" => "invalid_token"} =
               auth_conn
               |> post("/api/pleroma/accounts/mfa/backup_codes", %{password: "test"})
               |> json_response(422)

      assert refresh_record(user).multi_factor_authentication_settings.backup_codes == [
               old_hash
             ]

      assert %{"codes" => codes} =
               auth_conn
               |> post("/api/pleroma/accounts/mfa/backup_codes", %{
                 password: "test",
                 code: "saved-code"
               })
               |> json_response(:ok)

      assert is_list(codes) and codes != []
      refute old_hash in refresh_record(user).multi_factor_authentication_settings.backup_codes
    end
  end

  describe "GET /api/pleroma/accounts/mfa/setup/totp" do
    test "reuses a pending secret across setup requests", %{conn: conn} do
      user = insert(:user)
      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      auth_conn = put_req_header(conn, "authorization", "Bearer #{token.token}")

      first = auth_conn |> get("/api/pleroma/accounts/mfa/setup/totp") |> json_response(:ok)
      second = auth_conn |> get("/api/pleroma/accounts/mfa/setup/totp") |> json_response(:ok)

      assert second == first
      assert refresh_record(user).multi_factor_authentication_settings.totp.secret == first["key"]
    end

    test "does not replace an active authenticator", %{conn: conn} do
      secret = TOTP.generate_secret()

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            enabled: true,
            totp: %Settings.TOTP{secret: secret, delivery_type: "app", confirmed: true}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)

      assert %{"error" => "TOTP is already enabled."} =
               conn
               |> put_req_header("authorization", "Bearer #{token.token}")
               |> get("/api/pleroma/accounts/mfa/setup/totp")
               |> json_response(422)

      settings = refresh_record(user).multi_factor_authentication_settings
      assert settings.enabled
      assert settings.totp.secret == secret
      assert settings.totp.confirmed
    end

    test "return errors when method is invalid", %{conn: conn} do
      user = insert(:user)
      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)

      response =
        conn
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> get("/api/pleroma/accounts/mfa/setup/torf")
        |> json_response(400)

      assert response == %{"error" => "undefined method"}
    end

    test "returns key and provisioning_uri", %{conn: conn} do
      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{backup_codes: ["1", "2", "3"]}
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      token2 = insert(:oauth_token, scopes: ["read"])

      response =
        conn
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> get("/api/pleroma/accounts/mfa/setup/totp")
        |> json_response(:ok)

      user = refresh_record(user)
      mfa_settings = user.multi_factor_authentication_settings
      secret = mfa_settings.totp.secret
      refute mfa_settings.enabled
      assert mfa_settings.backup_codes == ["1", "2", "3"]

      assert response == %{
               "key" => secret,
               "provisioning_uri" => TOTP.provisioning_uri(secret, "#{user.email}")
             }

      assert conn
             |> put_req_header("authorization", "Bearer #{token2.token}")
             |> get("/api/pleroma/accounts/mfa/setup/totp")
             |> json_response(403) == %{
               "error" => "Insufficient permissions: write:security."
             }
    end
  end

  describe "GET /api/pleroma/accounts/mfa/confirm/totp" do
    test "returns success result", %{conn: conn} do
      secret = TOTP.generate_secret()
      code = TOTP.generate_token(secret)

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            backup_codes: ["1", "2", "3"],
            totp: %Settings.TOTP{secret: secret}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      token2 = insert(:oauth_token, scopes: ["read"])

      response =
        conn
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> post("/api/pleroma/accounts/mfa/confirm/totp", %{password: "test", code: code})
        |> json_response(:ok)

      assert [<<_::bytes-size(6)>>, <<_::bytes-size(6)>>] = response["codes"]

      settings = refresh_record(user).multi_factor_authentication_settings
      assert settings.enabled
      assert settings.totp.secret == secret
      assert settings.totp.confirmed
      refute settings.backup_codes == ["1", "2", "3"]
      refute settings.backup_codes == response["codes"]
      assert length(settings.backup_codes) == length(response["codes"])

      assert conn
             |> put_req_header("authorization", "Bearer #{token2.token}")
             |> post("/api/pleroma/accounts/mfa/confirm/totp", %{password: "test", code: code})
             |> json_response(403) == %{
               "error" => "Insufficient permissions: write:security."
             }
    end

    test "returns error if password incorrect", %{conn: conn} do
      secret = TOTP.generate_secret()
      code = TOTP.generate_token(secret)

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            backup_codes: ["1", "2", "3"],
            totp: %Settings.TOTP{secret: secret}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)

      response =
        conn
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> post("/api/pleroma/accounts/mfa/confirm/totp", %{password: "xxx", code: code})
        |> json_response(422)

      settings = refresh_record(user).multi_factor_authentication_settings
      refute settings.enabled
      refute settings.totp.confirmed
      assert settings.backup_codes == ["1", "2", "3"]
      assert response == %{"error" => "Invalid password."}
    end

    test "returns error if code incorrect", %{conn: conn} do
      secret = TOTP.generate_secret()

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            backup_codes: ["1", "2", "3"],
            totp: %Settings.TOTP{secret: secret}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      token2 = insert(:oauth_token, scopes: ["read"])

      response =
        conn
        |> put_req_header("authorization", "Bearer #{token.token}")
        |> post("/api/pleroma/accounts/mfa/confirm/totp", %{password: "test", code: "code"})
        |> json_response(422)

      settings = refresh_record(user).multi_factor_authentication_settings
      refute settings.enabled
      refute settings.totp.confirmed
      assert settings.backup_codes == ["1", "2", "3"]
      assert response == %{"error" => "invalid_token"}

      assert conn
             |> put_req_header("authorization", "Bearer #{token2.token}")
             |> post("/api/pleroma/accounts/mfa/confirm/totp", %{password: "test", code: "code"})
             |> json_response(403) == %{
               "error" => "Insufficient permissions: write:security."
             }
    end
  end

  describe "DELETE /api/pleroma/accounts/mfa/totp" do
    test "requires a second factor and clears recovery hashes", %{conn: conn} do
      recovery_hash = Pleroma.Password.Pbkdf2.hash_pwd_salt("saved-code")

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            enabled: true,
            backup_codes: [recovery_hash],
            totp: %Settings.TOTP{
              secret: TOTP.generate_secret(),
              delivery_type: "app",
              confirmed: true
            }
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)
      token2 = insert(:oauth_token, scopes: ["read"])
      auth_conn = put_req_header(conn, "authorization", "Bearer #{token.token}")

      for method <- ["totp", "mfa"] do
        assert %{"error" => "invalid_token"} =
                 auth_conn
                 |> delete("/api/pleroma/accounts/mfa/#{method}", %{password: "test"})
                 |> json_response(422)

        assert %{"error" => "invalid_token"} =
                 auth_conn
                 |> delete("/api/pleroma/accounts/mfa/#{method}", %{
                   password: "test",
                   code: "not-a-code"
                 })
                 |> json_response(422)
      end

      assert refresh_record(user).multi_factor_authentication_settings.enabled

      assert auth_conn
             |> delete("/api/pleroma/accounts/mfa/totp", %{
               password: "test",
               code: "saved-code"
             })
             |> json_response(:ok)

      settings = refresh_record(user).multi_factor_authentication_settings
      refute settings.enabled
      assert settings.totp.secret == nil
      refute settings.totp.confirmed
      assert settings.backup_codes == []

      assert conn
             |> put_req_header("authorization", "Bearer #{token2.token}")
             |> delete("/api/pleroma/accounts/mfa/totp", %{password: "test"})
             |> json_response(403) == %{
               "error" => "Insufficient permissions: write:security."
             }
    end

    test "accepts a current authenticator code", %{conn: conn} do
      secret = TOTP.generate_secret()
      code = TOTP.generate_token(secret)

      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            enabled: true,
            totp: %Settings.TOTP{secret: secret, delivery_type: "app", confirmed: true}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)

      assert conn
             |> put_req_header("authorization", "Bearer #{token.token}")
             |> delete("/api/pleroma/accounts/mfa/totp", %{password: "test", code: code})
             |> json_response(:ok)

      refute refresh_record(user).multi_factor_authentication_settings.enabled
    end

    test "still clears an unfinished TOTP setup with the password alone", %{conn: conn} do
      user =
        insert(:user,
          multi_factor_authentication_settings: %Settings{
            totp: %Settings.TOTP{secret: TOTP.generate_secret(), confirmed: false}
          }
        )

      token = insert(:oauth_token, scopes: ["write", "follow"], user: user)

      assert conn
             |> put_req_header("authorization", "Bearer #{token.token}")
             |> delete("/api/pleroma/accounts/mfa/totp", %{password: "test"})
             |> json_response(:ok)
    end
  end
end

# end of two_factor_authentication_controller_test.exs
