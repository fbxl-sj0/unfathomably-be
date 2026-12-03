# Project: Unfathomably BE
# File: auth_completion_rate_limit_test.exs
# Purpose: Protect token-based account recovery and confirmation endpoints.
# Responsibilities: Verify per-client throttling of one-time credential actions.
# Does not test email delivery, proxy trust configuration, or federation.

defmodule Pleroma.Web.AuthCompletionRateLimitTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.PasswordResetToken
  alias Pleroma.Repo
  alias Pleroma.User

  import Pleroma.Factory

  setup do
    clear_config([:rate_limit, :password_reset], {3_600_000, 1})
    clear_config([:rate_limit, :account_confirmation_resend], {3_600_000, 1})

    :ok
  end

  test "password reset completion is limited per client IP" do
    user = insert(:user)
    {:ok, token} = PasswordResetToken.create_token(user)

    params = %{
      data: %{
        "token" => token.token,
        "password" => "another sufficiently long password",
        "password_confirmation" => "another sufficiently long password"
      }
    }

    ip = client_ip()

    assert post(conn_from(ip), "/api/pleroma/password_reset", params).status == 200
    assert post(conn_from(ip), "/api/pleroma/password_reset", params).status == 429
  end

  test "email confirmation completion is limited per client IP" do
    {:ok, user} =
      insert(:user)
      |> User.confirmation_changeset(set_confirmation: false)
      |> Repo.update()

    path = "/api/account/confirm_email/#{user.id}/#{user.confirmation_token}"
    ip = client_ip()

    assert get(conn_from(ip), path).status == 302
    assert get(conn_from(ip), path).status == 429
  end

  test "public confirmation email resend is limited per client IP" do
    user = insert(:user, is_confirmed: false)
    ip = client_ip()
    path = "/api/v1/pleroma/accounts/confirmation_resend?email=#{URI.encode_www_form(user.email)}"

    assert post(conn_from(ip), path).status == 204
    assert post(conn_from(ip), path).status == 429
  end

  defp client_ip do
    {198, 51, 100, rem(System.unique_integer([:positive]), 250)}
  end

  defp conn_from(ip), do: %{build_conn() | remote_ip: ip}
end

# end of auth_completion_rate_limit_test.exs
