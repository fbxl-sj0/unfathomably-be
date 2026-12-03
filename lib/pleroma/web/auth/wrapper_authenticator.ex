# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: wrapper_authenticator.ex
# Purpose: Dispatch authentication through the configured provider.
# Responsibilities: Bind sensitive confirmation to a current local account.
# Does not implement provider transport, credential storage or HTTP throttling.

defmodule Pleroma.Web.Auth.WrapperAuthenticator do
  @behaviour Pleroma.Web.Auth.Authenticator

  alias Pleroma.Helpers.AuthHelper
  alias Pleroma.User
  alias Pleroma.Web.Auth.PleromaAuthenticator

  defp implementation do
    Pleroma.Config.get(
      Pleroma.Web.Auth.Authenticator,
      Pleroma.Web.Auth.PleromaAuthenticator
    )
  end

  @impl true
  def get_user(plug), do: implementation().get_user(plug)

  @impl true
  def create_from_registration(plug, registration),
    do: implementation().create_from_registration(plug, registration)

  @impl true
  def get_registration(plug), do: implementation().get_registration(plug)

  @impl true
  def handle_error(plug, error),
    do: implementation().handle_error(plug, error)

  @impl true
  def auth_template do
    # Note: `config :pleroma, :auth_template, "..."` support is deprecated
    implementation().auth_template() ||
      Pleroma.Config.get([:auth, :auth_template], Pleroma.Config.get(:auth_template)) ||
      "show.html"
  end

  @impl true
  def oauth_consumer_template do
    implementation().oauth_consumer_template() ||
      Pleroma.Config.get([:auth, :oauth_consumer_template], "consumer.html")
  end

  @impl true
  def change_password(user, password, new_password, new_password_confirmation),
    do: implementation().change_password(user, password, new_password, new_password_confirmation)

  @impl true
  def confirm_current_password(%User{id: id} = user, password)
      when is_binary(password) and byte_size(password) > 0 do
    # A confirmation must not trust an old cached password, a provider's profile
    # snapshot, or an account deactivated while a directory request was running.
    with %User{local: true, is_active: true} = current <- AuthHelper.current_user(user),
         {:ok, %User{id: ^id}} <- confirm_with_backend(current, password),
         %User{local: true, is_active: true} = current <- AuthHelper.current_user(current) do
      {:ok, current}
    else
      _ -> {:error, :invalid_credentials}
    end
  end

  def confirm_current_password(_user, _password), do: {:error, :invalid_credentials}

  defp confirm_with_backend(user, password) do
    backend = implementation()
    Code.ensure_loaded!(backend)

    if function_exported?(backend, :confirm_current_password, 2) do
      backend.confirm_current_password(user, password)
    else
      # Older custom authenticators used the local password for these settings.
      # Preserve that fallback using the current row. Never synthesize a login
      # connection: get_user/1 may trust request metadata or provision accounts.
      PleromaAuthenticator.confirm_current_password(user, password)
    end
  end
end

# end of wrapper_authenticator.ex
