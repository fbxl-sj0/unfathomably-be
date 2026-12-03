# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: two_factor_authentication_controller.ex
# Purpose: Expose owner-scoped MFA setup and settings changes.
# Responsibilities: Enforce OAuth scopes, password proof, and verified mutation APIs.
# Does not verify TOTP cryptography or implement privileged administrative recovery.

defmodule Pleroma.Web.PleromaAPI.TwoFactorAuthenticationController do
  @moduledoc "The module represents actions to manage MFA"
  use Pleroma.Web, :controller

  alias Pleroma.MFA
  alias Pleroma.MFA.TOTP
  alias Pleroma.Web.CommonAPI.Utils
  alias Pleroma.Web.ControllerHelper
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(OAuthScopesPlug, %{scopes: ["read:security"]} when action in [:settings])

  plug(
    OAuthScopesPlug,
    %{scopes: ["write:security"]} when action in [:setup, :confirm, :disable, :backup_codes]
  )

  plug(
    Pleroma.Web.Plugs.SensitiveReauthentication,
    [] when action in [:confirm, :disable, :backup_codes]
  )

  defp json_response(conn, status, json), do: ControllerHelper.json_response(conn, status, json)

  @doc """
  Gets user multi factor authentication settings

  ## Endpoint
  GET /api/pleroma/accounts/mfa

  """
  def settings(%{assigns: %{user: user}} = conn, _params) do
    json(conn, %{settings: MFA.mfa_settings(user)})
  end

  @doc """
  Prepare setup mfa method

  ## Endpoint
  GET /api/pleroma/accounts/mfa/setup/[:method]

  """
  def setup(%{assigns: %{user: user}} = conn, %{"method" => "totp"} = _params) do
    with {:ok, user} <- MFA.setup_totp(user),
         %{secret: secret} = _ <- user.multi_factor_authentication_settings.totp do
      provisioning_uri = TOTP.provisioning_uri(secret, "#{user.email}")

      json(conn, %{provisioning_uri: provisioning_uri, key: secret})
    else
      {:error, message} ->
        json_response(conn, :unprocessable_entity, %{error: message})
    end
  end

  def setup(conn, _params) do
    json_response(conn, :bad_request, %{error: "undefined method"})
  end

  @doc """
  Confirms setup and enable mfa method

  ## Endpoint
  POST /api/pleroma/accounts/mfa/confirm/:method

  - params:
  `code` - confirmation code
  `password` - current password
  """
  def confirm(
        %{assigns: %{user: user}} = conn,
        %{"method" => "totp", "password" => _, "code" => _} = params
      ) do
    with {:ok, _user} <- Utils.confirm_current_password(user, params["password"]),
         {:ok, _user, codes} <- MFA.confirm_totp_with_backup_codes(user, params) do
      json(conn, %{codes: codes})
    else
      {:error, message} ->
        json_response(conn, :unprocessable_entity, %{error: message})
    end
  end

  def confirm(conn, _) do
    json_response(conn, :bad_request, %{error: "undefined mfa method"})
  end

  @doc """
  Disable mfa method and disable mfa if need.
  """
  def disable(%{assigns: %{user: user}} = conn, %{"method" => "totp"} = params) do
    with {:ok, user} <- confirm_password(user, params["password"]),
         {:ok, _user} <- MFA.disable_totp(user, params["code"]) do
      json(conn, %{})
    else
      {:error, message} ->
        json_response(conn, :unprocessable_entity, %{error: message})
    end
  end

  def disable(%{assigns: %{user: user}} = conn, %{"method" => "mfa"} = params) do
    with {:ok, user} <- confirm_password(user, params["password"]),
         {:ok, _user} <- MFA.disable(user, params["code"]) do
      json(conn, %{})
    else
      {:error, message} ->
        json_response(conn, :unprocessable_entity, %{error: message})
    end
  end

  def disable(conn, _) do
    json_response(conn, :bad_request, %{error: "undefined mfa method"})
  end

  @doc "Regenerates recovery codes after password and current MFA verification."
  def backup_codes(%{method: "POST", assigns: %{user: user}} = conn, params) do
    with {:ok, user} <- confirm_password(user, params["password"]),
         {:ok, codes} <- MFA.generate_backup_codes(user, params["code"]) do
      json(conn, %{codes: codes})
    else
      {:error, message} ->
        json_response(conn, :unprocessable_entity, %{error: message})
    end
  end

  # Confirmation returns the initial recovery codes after TOTP validation.
  # A read request must never mint or rotate them, even during setup.
  def backup_codes(%{method: "GET"} = conn, _params) do
    json_response(conn, :method_not_allowed, %{
      error:
        "Recovery codes are returned after TOTP confirmation. Use POST to replace active codes."
    })
  end

  defp confirm_password(user, password) when is_binary(password),
    do: Utils.confirm_current_password(user, password)

  defp confirm_password(user, _password), do: Utils.confirm_current_password(user, "")
end

# end of two_factor_authentication_controller.ex
