# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.MFA.Changeset do
  alias Pleroma.MFA
  alias Pleroma.MFA.Settings
  alias Pleroma.User

  def disable(%Ecto.Changeset{} = changeset, force \\ false) do
    %Settings{} =
      settings =
      changeset
      |> Ecto.Changeset.apply_changes()
      |> MFA.fetch_settings()

    if force || not MFA.enabled?(settings) do
      put_change(changeset, %Settings{settings | enabled: false})
    else
      changeset
    end
  end

  def disable_totp(%User{} = user) do
    %Settings{} = settings = MFA.fetch_settings(user)

    user
    |> put_change(%Settings{settings | totp: %Settings.TOTP{}, backup_codes: []})
  end

  def confirm_totp(%User{} = user, backup_codes \\ nil) do
    %Settings{} = settings = MFA.fetch_settings(user)
    %Settings.TOTP{} = totp = settings.totp
    totp_settings = %Settings.TOTP{totp | confirmed: true}

    settings =
      if is_list(backup_codes) do
        %Settings{settings | backup_codes: backup_codes}
      else
        settings
      end

    user
    |> put_change(%Settings{settings | totp: totp_settings, enabled: true})
  end

  def setup_totp(%User{} = user, attrs) do
    %Settings{} = mfa_settings = MFA.fetch_settings(user)

    totp_settings =
      %Settings.TOTP{}
      |> Ecto.Changeset.cast(attrs, [:secret, :delivery_type])

    user
    |> put_change(%Settings{mfa_settings | totp: Ecto.Changeset.apply_changes(totp_settings)})
  end

  def cast_backup_codes(%User{} = user, codes) do
    %Settings{} = settings = MFA.fetch_settings(user)

    user
    |> put_change(%Settings{settings | backup_codes: codes})
  end

  defp put_change(%User{} = user, settings) do
    user
    |> Ecto.Changeset.change()
    |> put_change(settings)
  end

  defp put_change(%Ecto.Changeset{} = changeset, settings) do
    changeset
    |> Ecto.Changeset.put_change(:multi_factor_authentication_settings, settings)
  end
end
