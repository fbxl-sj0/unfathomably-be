# Unfathomably password-reset controller tests.
# File: password_controller_rate_limit_test.exs
# Verifies target-based throttling across client addresses.
# This file does not test token generation or email delivery.
defmodule Pleroma.Web.TwitterAPI.PasswordControllerRateLimitTest do
  use Pleroma.Web.ConnCase, async: false

  setup do
    clear_config([:rate_limit, :request], {1_800_000, 100})
    clear_config([:rate_limit, :password_reset], {1_800_000, 1})
    :ok
  end

  test "email case and client address cannot bypass the target limit" do
    email = "reset-#{System.unique_integer([:positive])}@example.net"

    %{build_conn() | remote_ip: {198, 51, 100, 10}}
    |> post("/auth/password", %{"email" => email})
    |> response(204)

    %{build_conn() | remote_ip: {198, 51, 100, 11}}
    |> post("/auth/password", %{"email" => String.upcase(email)})
    |> response(429)
  end

  test "different reset targets do not exhaust each other's limit" do
    suffix = System.unique_integer([:positive])

    %{build_conn() | remote_ip: {198, 51, 100, 12}}
    |> post("/auth/password", %{"email" => "first-#{suffix}@example.net"})
    |> response(204)

    %{build_conn() | remote_ip: {198, 51, 100, 12}}
    |> post("/auth/password", %{"email" => "second-#{suffix}@example.net"})
    |> response(204)
  end
end

# end of password_controller_rate_limit_test.exs
