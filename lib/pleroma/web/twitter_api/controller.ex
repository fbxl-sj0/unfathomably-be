# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: controller.ex. Handles account confirmation and legacy session management.
# OAuth grant exchange and token persistence are owned by the OAuth modules.

defmodule Pleroma.Web.TwitterAPI.Controller do
  use Pleroma.Web, :controller

  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.TwitterAPI.TokenView

  require Logger

  plug(:skip_auth when action == :confirm_email)

  plug(
    Pleroma.Web.Plugs.RateLimiter,
    [name: :account_confirmation_resend, bucket_name: :account_confirmation_completion]
    when action == :confirm_email
  )

  plug(OAuthScopesPlug, %{scopes: ["read:security"]} when action == :oauth_tokens)

  plug(
    OAuthScopesPlug,
    %{scopes: ["write:security"]} when action in [:revoke_token, :revoke_all_tokens]
  )

  action_fallback(:errors)

  def confirm_email(conn, %{"user_id" => uid, "token" => token}) do
    with %User{} = user <- User.get_cached_by_id(uid),
         true <- user.local do
      # Mail scanners and double-clicks can revisit a one-time link after it
      # already confirmed the account. That repeat has no state change to make.
      if user.is_confirmed do
        redirect(conn, to: "/")
      else
        with true <- user.confirmation_token == token,
             {:ok, _} <- User.confirm(user) do
          redirect(conn, to: "/")
        end
      end
    end
  end

  def oauth_tokens(%{assigns: %{user: user, token: current_token}} = conn, _params) do
    with oauth_tokens <- Token.get_user_tokens(user) do
      conn
      |> put_view(TokenView)
      |> render("index.json", %{tokens: oauth_tokens, current_token: current_token})
    end
  end

  def revoke_token(%{assigns: %{user: user}} = conn, %{"id" => id} = _params) do
    Token.delete_user_token(user, id)

    json_reply(conn, 201, "")
  end

  def revoke_all_tokens(%{assigns: %{user: user}} = conn, _params) do
    Token.delete_user_tokens(user)

    json_reply(conn, 201, "")
  end

  defp errors(conn, {:param_cast, _}) do
    conn
    |> put_status(400)
    |> json("Invalid parameters")
  end

  defp errors(conn, nil) do
    conn
    |> put_status(404)
    |> json("Not found")
  end

  defp errors(conn, false) do
    conn
    |> put_status(400)
    |> json("Bad request")
  end

  defp errors(conn, _) do
    conn
    |> put_status(400)
    |> json("Bad request")
  end

  defp json_reply(conn, status, json) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, json)
  end
end

# end of controller.ex
