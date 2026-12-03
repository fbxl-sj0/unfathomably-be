# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: authenticator.ex
# Purpose: Declare login, registration and password-confirmation contracts.
# Responsibilities: Keep provider-specific credential proof behind one API.
# Does not implement transport, account policy or HTTP rate limiting.

defmodule Pleroma.Web.Auth.Authenticator do
  alias Pleroma.User

  @callback get_user(Plug.Conn.t()) :: {:ok, user :: struct()} | {:error, any()}
  @callback create_from_registration(Plug.Conn.t(), registration :: struct()) ::
              {:ok, User.t()} | {:error, any()}
  @callback get_registration(Plug.Conn.t()) :: {:ok, registration :: struct()} | {:error, any()}
  @callback handle_error(Plug.Conn.t(), any()) :: any()
  @callback auth_template() :: String.t() | nil
  @callback oauth_consumer_template() :: String.t() | nil
  @callback change_password(Pleroma.User.t(), String.t(), String.t(), String.t()) ::
              {:ok, Pleroma.User.t()} | {:error, term()}

  @callback confirm_current_password(User.t(), String.t()) ::
              {:ok, User.t()} | {:error, term()}

  @optional_callbacks change_password: 4, confirm_current_password: 2
end

# end of authenticator.ex
