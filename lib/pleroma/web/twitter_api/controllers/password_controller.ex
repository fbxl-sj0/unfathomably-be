# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.TwitterAPI.PasswordController do
  @moduledoc """
  The module containts functions for reset password.
  """

  use Pleroma.Web, :controller

  alias Pleroma.Web.ControllerHelper

  require Logger
  alias Pleroma.PasswordResetToken
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.TwitterAPI.TwitterAPI

  plug(Pleroma.Web.Plugs.RateLimiter, [name: :request] when action == :request)
  plug(:assign_reset_identity when action == :request)

  plug(
    Pleroma.Web.Plugs.RateLimiter,
    [name: :password_reset, identity: :params, params: ["reset_identity"]]
    when action == :request
  )

  plug(
    Pleroma.Web.Plugs.RateLimiter,
    [name: :password_reset, bucket_name: :password_reset_completion]
    when action == :do_reset
  )

  defp assign_reset_identity(conn, _opts) do
    params = if is_map(conn.params), do: conn.params, else: %{}

    identity =
      Enum.find([params["email"], params["nickname"]], fn value ->
        is_binary(value) and String.trim(value) != ""
      end)

    # The rate limiter hashes parameter identities. Keep empty requests scoped
    # to their client address instead of assigning every client one bucket.
    identity = if identity, do: String.trim(identity), else: "invalid:#{inspect(conn.remote_ip)}"

    %{conn | params: Map.put(params, "reset_identity", identity)}
  end

  defp json_response(conn, status, json), do: ControllerHelper.json_response(conn, status, json)

  @doc "POST /auth/password"
  def request(conn, params) do
    nickname_or_email = params["email"] || params["nickname"]

    TwitterAPI.password_reset(nickname_or_email)

    json_response(conn, :no_content, "")
  end

  def reset(conn, %{"token" => token}) do
    with %{used: false} = token <- Repo.get_by(PasswordResetToken, %{token: token}),
         false <- PasswordResetToken.expired?(token),
         %User{} = user <- User.get_cached_by_id(token.user_id) do
      render(conn, "reset.html", %{
        token: token,
        user: user
      })
    else
      _e -> render(conn, "invalid_token.html")
    end
  end

  def do_reset(conn, %{"data" => data}) do
    with {:ok, _} <- PasswordResetToken.reset_password(data["token"], data) do
      render(conn, "reset_success.html")
    else
      _e -> render(conn, "reset_failed.html")
    end
  end
end
