# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: authentication_plug.ex
# Purpose: authenticate passwords against the current persisted account.
# Responsibilities: password verification and supported hash upgrades.
# This file does not grant endpoint scopes or implement account lifecycle policy.

defmodule Pleroma.Web.Plugs.AuthenticationPlug do
  @moduledoc "Password authentication plug."

  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.User

  import Plug.Conn

  require Logger

  def init(options), do: options

  def call(%{assigns: %{user: %User{}}} = conn, _), do: conn

  def call(
        %{
          assigns: %{
            auth_user: %{password_hash: _} = auth_user,
            auth_credentials: %{password: password}
          }
        } = conn,
        _
      ) do
    # Username discovery can be cached. Password changes and staff-role changes
    # on another HA node must take effect before these credentials are accepted.
    with %User{password_hash: password_hash} = current <- AuthHelper.current_user(auth_user),
         true <- checkpw(password, password_hash),
         {:ok, current} <- maybe_update_password(current, password) do
      conn
      |> assign(:user, current)
      |> AuthHelper.skip_oauth()
    else
      _ -> conn
    end
  end

  def call(conn, _), do: conn

  def checkpw(password, "$2" <> _ = password_hash) do
    # Handle bcrypt passwords for Mastodon migration
    Bcrypt.verify_pass(password, password_hash)
  end

  def checkpw(password, "$argon2" <> _ = password_hash) do
    # Handle argon2 passwords for Akkoma migration
    Argon2.verify_pass(password, password_hash)
  end

  def checkpw(password, "$pbkdf2" <> _ = password_hash) do
    Pleroma.Password.Pbkdf2.verify_pass(password, password_hash)
  end

  def checkpw(_password, _password_hash) do
    Logger.error("Password hash not recognized")
    false
  end

  def maybe_update_password(%User{password_hash: "$2" <> _} = user, password) do
    do_update_password(user, password)
  end

  def maybe_update_password(%User{password_hash: "$argon2" <> _} = user, password) do
    do_update_password(user, password)
  end

  def maybe_update_password(user, _), do: {:ok, user}

  defp do_update_password(user, password) do
    User.reset_password(user, %{password: password, password_confirmation: password})
  end
end

# end of authentication_plug.ex
