# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.OAuthScopesPlug do
  import Plug.Conn
  import Pleroma.Web.Gettext

  alias Pleroma.Helpers.AuthHelper

  use Pleroma.Web, :plug

  # An empty conjunction otherwise matches every token. Controllers that
  # intentionally accept any authenticated token must say so explicitly.
  def init(%{scopes: _} = options), do: options

  @impl true
  def perform(%Plug.Conn{assigns: assigns} = conn, %{scopes: scopes} = options) do
    op = options[:op] || :|
    token = assigns[:token]

    matched_scopes = (token && filter_descendants(scopes, token.scopes)) || []

    cond do
      scopes == [] && op == :& && options[:allow_any_scope] != true ->
        error_message = dgettext("errors", "Insufficient permissions.")

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(:forbidden, Jason.encode!(%{error: error_message}))
        |> halt()

      token && op == :| && Enum.any?(matched_scopes) ->
        conn

      token && op == :& && matched_scopes == scopes ->
        conn

      options[:fallback] == :proceed_unauthenticated ->
        AuthHelper.drop_auth_info(conn)

      is_nil(token) ->
        error_message = dgettext("errors", "Invalid credentials.")

        conn
        |> put_resp_header("www-authenticate", ~s(Bearer realm="Unfathomably"))
        |> put_resp_content_type("application/json")
        |> send_resp(:unauthorized, Jason.encode!(%{error: error_message}))
        |> halt()

      true ->
        missing_scopes = scopes -- matched_scopes
        permissions = Enum.join(missing_scopes, " #{op} ")

        error_message =
          dgettext("errors", "Insufficient permissions: %{permissions}.",
            permissions: permissions
          )

        conn
        |> put_resp_content_type("application/json")
        |> send_resp(:forbidden, Jason.encode!(%{error: error_message}))
        |> halt()
    end
  end

  @doc "Keeps those of `scopes` which are descendants of `supported_scopes`"
  def filter_descendants(scopes, supported_scopes)
      when is_list(scopes) and is_list(supported_scopes) do
    Enum.filter(
      scopes,
      fn
        scope when is_binary(scope) ->
          Enum.any?(supported_scopes, fn
            supported_scope when is_binary(supported_scope) ->
              scope == supported_scope or String.starts_with?(scope, supported_scope <> ":")

            _unsupported_scope ->
              false
          end)

        _unsupported_scope ->
          false
      end
    )
  end

  def filter_descendants(_scopes, _supported_scopes), do: []
end
