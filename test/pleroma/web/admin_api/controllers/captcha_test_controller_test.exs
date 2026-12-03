# Project: Unfathomably BE administrator CAPTCHA checks
# File: captcha_test_controller_test.exs
# Purpose: Verify provider diagnostics without changing registration state.
# Responsibilities: Authorization, disabled-policy challenge generation and safe provider failures.
# This file does not contact real CAPTCHA providers or create user accounts.

defmodule Pleroma.Web.AdminAPI.CaptchaTestControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User

  @challenge_path "/api/pleroma/admin/captcha_test/challenge"
  @verify_path "/api/pleroma/admin/captcha_test/verify"

  setup do
    clear_config([Pleroma.Captcha, :enabled], false)
    clear_config([Pleroma.Captcha, :method], Pleroma.Captcha.Mock)

    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)

    conn =
      build_conn()
      |> assign(:user, admin)
      |> assign(:token, token)

    {:ok, %{admin: admin, conn: conn}}
  end

  test "generates and verifies a challenge while signup enforcement is disabled", %{conn: conn} do
    users_before = Repo.aggregate(User, :count)

    challenge = conn |> post(@challenge_path) |> json_response(200)

    assert challenge["type"] == "mock"
    assert challenge["url"] == "https://example.org/captcha.png"
    assert is_binary(challenge["answer_data"])
    refute challenge["answer_data"] == Pleroma.Captcha.Mock.solution()

    result =
      conn
      |> post(@verify_path, %{
        "captcha_token" => challenge["token"],
        "captcha_solution" => Pleroma.Captcha.Mock.solution(),
        "captcha_answer_data" => challenge["answer_data"]
      })
      |> json_response(200)

    assert result["success"]
    assert Repo.aggregate(User, :count) == users_before
    refute Pleroma.Captcha.enabled?()
  end

  test "denies a non-administrator even with an administrative OAuth scope" do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["admin:write"])

    conn =
      build_conn()
      |> assign(:user, user)
      |> assign(:token, token)
      |> post(@challenge_path)

    assert conn.status in [403, 404]
  end

  test "rejects oversized or missing verification fields", %{conn: conn} do
    response =
      conn
      |> post(@verify_path, %{"captcha_token" => String.duplicate("x", 257)})
      |> json_response(400)

    assert response["error"] =~ "challenge"
  end

  test "normalizes malformed KoCaptcha responses into a provider error", %{conn: conn} do
    clear_config([Pleroma.Captcha, :method], Pleroma.Captcha.Kocaptcha)
    clear_config([Pleroma.Captcha.Kocaptcha, :endpoint], "https://captcha.example")

    Tesla.Mock.mock(fn
      %{method: :get, url: "https://captcha.example/new"} ->
        %Tesla.Env{status: 200, body: "not-json"}
    end)

    response = conn |> post(@challenge_path) |> json_response(502)

    assert response["error"] =~ "could not create"
  end

  test "rejects a KoCaptcha image URL that changes its host", %{conn: conn} do
    clear_config([Pleroma.Captcha, :method], Pleroma.Captcha.Kocaptcha)
    clear_config([Pleroma.Captcha.Kocaptcha, :endpoint], "https://captcha.example")

    Tesla.Mock.mock(fn
      %{method: :get, url: "https://captcha.example/new"} ->
        %Tesla.Env{
          status: 200,
          body:
            Jason.encode!(%{
              "token" => "test-token",
              "url" => "//attacker.example/captcha.gif",
              "md5" => "0123456789abcdef0123456789abcdef"
            })
        }
    end)

    response = conn |> post(@challenge_path) |> json_response(502)

    assert response["error"] =~ "could not create"
  end
end

# end of captcha_test_controller_test.exs
