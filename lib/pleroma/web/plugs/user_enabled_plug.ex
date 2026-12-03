# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: user_enabled_plug.ex
# Purpose: enforce current account status after request authentication.
# Responsibilities: persisted activation/approval checks and current role assignments.
# This file does not verify credentials or grant API scopes.

defmodule Pleroma.Web.Plugs.UserEnabledPlug do
  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.User

  def init(options) do
    options
  end

  def call(%{assigns: %{user: %User{} = user}} = conn, _) do
    # This is the common boundary for OAuth, password and preassigned users.
    # Do not fall back to a cached user if the row disappeared or lookup failed;
    # database errors must propagate rather than silently keeping authentication.
    case current_user(conn, user) do
      %User{} = current ->
        if User.account_status(current) == :active,
          do: Plug.Conn.assign(conn, :user, current),
          else: AuthHelper.drop_auth_info(conn)

      nil ->
        AuthHelper.drop_auth_info(conn)
    end
  end

  def call(conn, _) do
    conn
  end

  # Only the operator-secret plug can establish this request-private exception.
  # Changing the identity, role or activation fields invalidates the binding.
  defp current_user(
         %{private: %{admin_secret_authenticated_user: administrator}},
         %User{id: nil, is_admin: true, is_active: true} = user
       )
       when administrator == user,
       do: user

  defp current_user(_conn, user), do: AuthHelper.current_user(user)
end

# end of user_enabled_plug.ex
