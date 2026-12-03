# Project: Unfathomably BE administrator tools
# File: captcha_test_controller.ex
# Purpose: Let local administrators validate the configured CAPTCHA challenge flow.
# Responsibilities: Authorize, rate limit, generate and verify diagnostic challenges.
# This file does not create accounts, expose provider secrets, or change signup policy.

defmodule Pleroma.Web.AdminAPI.CaptchaTestController do
  use Pleroma.Web, :controller

  alias Pleroma.Captcha
  alias Pleroma.User
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.Plugs.RateLimiter

  @max_token_bytes 256
  @max_solution_bytes 512
  @max_answer_data_bytes 65_536

  plug(OAuthScopesPlug, %{scopes: ["admin:write"]})
  plug(:require_local_admin)
  plug(RateLimiter, name: :captcha_configuration_test)

  def challenge(conn, _params) do
    case Captcha.new_for_configuration_test() do
      %{type: type, token: token, url: url, answer_data: answer_data} = captcha
      when is_atom(type) and is_binary(token) and byte_size(token) in 1..@max_token_bytes and
             is_binary(url) and byte_size(url) in 1..1_048_576 and is_binary(answer_data) and
             byte_size(answer_data) <= @max_answer_data_bytes ->
        json(conn, Map.take(captcha, [:type, :token, :url, :answer_data, :seconds_valid]))

      _ ->
        conn
        |> put_status(:bad_gateway)
        |> json(%{error: "The CAPTCHA provider could not create a valid challenge."})
    end
  end

  def verify(conn, %{
        "captcha_token" => token,
        "captcha_solution" => solution,
        "captcha_answer_data" => answer_data
      })
      when is_binary(token) and byte_size(token) in 1..@max_token_bytes and
             is_binary(solution) and byte_size(solution) in 1..@max_solution_bytes and
             is_binary(answer_data) and byte_size(answer_data) in 1..@max_answer_data_bytes do
    case Captcha.validate(token, solution, answer_data) do
      :ok ->
        json(conn, %{success: true, message: "The CAPTCHA challenge was accepted."})

      {:error, :expired} ->
        json(conn, %{success: false, message: "The challenge expired. Request a new image."})

      {:error, :already_used} ->
        json(conn, %{
          success: false,
          message: "The challenge was already used. Request a new image."
        })

      {:error, _reason} ->
        json(conn, %{
          success: false,
          message: "The answer was not accepted. Check it and try again."
        })
    end
  end

  def verify(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "A valid challenge token, answer and challenge data are required."})
  end

  defp require_local_admin(
         %{assigns: %{user: %User{local: true, is_active: true, is_admin: true}}} = conn,
         _opts
       ),
       do: conn

  defp require_local_admin(conn, _opts) do
    conn
    |> put_status(:forbidden)
    |> json(%{error: "Local administrator access is required."})
    |> halt()
  end
end

# end of captcha_test_controller.ex
