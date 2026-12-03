# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: o_auth_plug.ex
# Purpose: Resolve OAuth credentials into authenticated Unfathomably assignments.
# Responsibilities: Read token sources and check token and account validity.
# Does not issue tokens or decide endpoint scopes.

defmodule Pleroma.Web.Plugs.OAuthPlug do
  @moduledoc "Performs OAuth authentication by token from params / headers / cookies."

  import Plug.Conn
  import Ecto.Query

  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.App
  alias Pleroma.Web.OAuth.Token

  @realm_reg ~r/\ABearer:?[ \t]+(\S+)[ \t]*\z/iu

  def init(options), do: options

  def call(%{assigns: %{user: %User{}}} = conn, _), do: conn

  def call(conn, _) do
    with {:ok, token_str} <- fetch_token_str(conn) do
      with {:ok, user, user_token} <- fetch_user_and_token(token_str),
           false <- Token.is_expired?(user_token) do
        conn
        |> assign(:token, Token.record_activity(user_token))
        |> assign(:user, user)
      else
        _ ->
          with {:ok, app, app_token} <- fetch_app_and_token(token_str),
               false <- Token.is_expired?(app_token) do
            conn
            |> assign(:token, app_token)
            |> assign(:app, app)
          else
            _ -> conn
          end
      end
    else
      _ -> conn
    end
  end

  # Gets user by token
  #
  @spec fetch_user_and_token(String.t()) :: {:ok, User.t(), Token.t()} | nil
  defp fetch_user_and_token(token) do
    token_query =
      from(t in Token,
        join: user in User,
        on: user.id == t.user_id,
        where: t.token == ^token and user.is_active == true,
        select: {user, t}
      )

    # The token lookup already goes to PostgreSQL. Resolve its account in the
    # same query so a peer node's stale cache cannot preserve disabled accounts
    # or revoked staff privileges. App-only tokens remain in their own branch.
    with {%User{} = user, %Token{} = token_record} <- Repo.one(token_query) do
      {:ok, user, token_record}
    else
      _ -> nil
    end
  end

  @spec fetch_app_and_token(String.t()) :: {:ok, App.t(), Token.t()} | nil
  defp fetch_app_and_token(token) do
    query =
      from(t in Token,
        where: t.token == ^token and is_nil(t.user_id),
        join: app in assoc(t, :app),
        preload: [app: app]
      )

    with %Token{app: app} = token_record <- Repo.one(query) do
      {:ok, app, token_record}
    end
  end

  # Gets token string from conn (in params / headers / session)
  #
  @spec fetch_token_str(Plug.Conn.t()) :: :no_token_found | {:ok, String.t()}
  defp fetch_token_str(%Plug.Conn{params: %{"access_token" => access_token}} = _conn)
       when is_binary(access_token) do
    checked_token(access_token)
  end

  # Plug accepts array and object parameters too. These are not credentials
  # and must not reach a string-typed Ecto query or fall back to another user.
  defp fetch_token_str(%Plug.Conn{params: %{"access_token" => _}}), do: :no_token_found

  defp fetch_token_str(%Plug.Conn{} = conn) do
    # An explicit credential owns the request, even when malformed. Do not
    # silently select another identity from a cookie or ambiguous headers.
    case get_req_header(conn, "authorization") do
      [] -> fetch_token_from_session(conn)
      [header] -> fetch_token_from_header(header)
      _ -> :no_token_found
    end
  end

  # Streaming uses the same credential grammar and bounds as REST. This pure
  # parser does not authenticate a user or alter request headers/session state.
  @doc false
  @spec fetch_token_from_header(term()) :: :no_token_found | {:ok, String.t()}
  def fetch_token_from_header(header) when is_binary(header) do
    if String.valid?(header) and not String.contains?(header, ["\r", "\n"]) do
      case Regex.run(@realm_reg, String.trim(header)) do
        [_, token] -> checked_token(token)
        _ -> :no_token_found
      end
    else
      :no_token_found
    end
  end

  def fetch_token_from_header(_header), do: :no_token_found

  defp checked_token(token) do
    if Token.Utils.valid_token_value?(token), do: {:ok, token}, else: :no_token_found
  end

  @spec fetch_token_from_session(Plug.Conn.t()) :: :no_token_found | {:ok, String.t()}
  defp fetch_token_from_session(conn) do
    case AuthHelper.get_session_token(conn) do
      token -> checked_token(token)
    end
  end
end

# end of o_auth_plug.ex
