# Unfathomably BE
#
# File: mfa.ex
# Purpose: Manage MFA setup, confirmation and recovery-code lifecycle.
# Responsibilities: Validate confirmation input and serialize verified settings changes.
# This file intentionally does NOT contain HTTP rendering or TOTP cryptographic implementation.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.MFA do
  @moduledoc """
  The MFA context.
  """

  import Ecto.Query, only: [from: 2]

  alias Pleroma.Repo
  alias Pleroma.User

  alias Pleroma.MFA.BackupCodes
  alias Pleroma.MFA.Changeset
  alias Pleroma.MFA.Settings
  alias Pleroma.MFA.TOTP
  alias Pleroma.Password.Pbkdf2

  @doc """
  Returns MFA methods the user has enabled.

  ## Examples

    iex> Pleroma.MFA.supported_method(User)
    "totp, u2f"
  """
  @spec supported_methods(User.t()) :: String.t()
  def supported_methods(user) do
    settings = fetch_settings(user)

    Settings.mfa_methods()
    |> Enum.reduce([], fn m, acc ->
      if method_enabled?(m, settings) do
        acc ++ [m]
      else
        acc
      end
    end)
    |> Enum.join(",")
  end

  @doc "Checks that user enabled MFA"
  def require?(user) do
    fetch_settings(user).enabled
  end

  @doc """
  Display MFA settings of user
  """
  def mfa_settings(user) do
    settings = fetch_settings(user)

    Settings.mfa_methods()
    |> Enum.map(fn m -> [m, method_enabled?(m, settings)] end)
    |> Enum.into(%{enabled: settings.enabled}, fn [a, b] -> {a, b} end)
  end

  @doc false
  def fetch_settings(%User{} = user) do
    user.multi_factor_authentication_settings || %Settings{}
  end

  @doc "Checks a current authenticator or recovery code before changing MFA settings."
  @spec verify_code(User.t(), term()) :: :ok | {:error, :invalid_token}
  def verify_code(%User{} = user, code)
      when is_binary(code) and byte_size(code) in 1..64 do
    case fetch_settings(user) do
      %Settings{
        enabled: true,
        totp: %Settings.TOTP{confirmed: true, secret: secret},
        backup_codes: codes
      }
      when is_binary(secret) and is_list(codes) ->
        if match?({:ok, :pass}, TOTP.validate_token(secret, code)) or
             Enum.any?(codes, &valid_backup_code?(code, &1)) do
          :ok
        else
          {:error, :invalid_token}
        end

      _ ->
        {:error, :invalid_token}
    end
  end

  def verify_code(_user, _code), do: {:error, :invalid_token}

  defp valid_backup_code?(code, "$pbkdf2" <> _ = hash) do
    Pbkdf2.verify_pass(code, hash)
  rescue
    _ -> false
  end

  defp valid_backup_code?(_code, _hash), do: false

  @doc "clears backup codes"
  def invalidate_backup_code(%User{} = user, hash_code) do
    %{backup_codes: codes} = fetch_settings(user)

    user
    |> Changeset.cast_backup_codes(codes -- [hash_code])
    |> User.update_and_set_cache()
  end

  @doc "generates backup codes"
  @spec generate_backup_codes(User.t()) :: {:ok, list(binary)} | {:error, String.t()}
  def generate_backup_codes(%User{} = user) do
    with codes <- BackupCodes.generate(),
         hashed_codes <- Enum.map(codes, &Pleroma.Password.Pbkdf2.hash_pwd_salt/1),
         changeset <- Changeset.cast_backup_codes(user, hashed_codes),
         {:ok, _} <- User.update_and_set_cache(changeset) do
      {:ok, codes}
    else
      {:error, msg} -> {:error, msg}
    end
  end

  @doc "Verifies the current factor and replaces recovery codes in one transaction."
  @spec generate_backup_codes(User.t(), term()) ::
          {:ok, list(binary)} | {:error, Ecto.Changeset.t() | atom()}
  def generate_backup_codes(%User{} = user, code) do
    verified_settings_change(user, code, &generate_backup_codes/1, true)
  end

  @doc """
  Generates secret key and set delivery_type to 'app' for TOTP method.
  """
  @spec setup_totp(User.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t() | String.t()}
  def setup_totp(user) do
    case fetch_settings(user) do
      %Settings{enabled: true} ->
        {:error, "TOTP is already enabled."}

      %Settings{totp: %Settings.TOTP{confirmed: true}} ->
        {:error, "TOTP is already enabled."}

      %Settings{totp: %Settings.TOTP{secret: secret}}
      when is_binary(secret) and byte_size(secret) > 0 ->
        # A setup GET must not replace a secret already scanned by an authenticator.
        {:ok, user}

      _ ->
        user
        |> Changeset.setup_totp(%{secret: TOTP.generate_secret(), delivery_type: "app"})
        |> User.update_and_set_cache()
    end
  end

  @doc """
  Confirms the TOTP method for user.

  `attrs`:
    `password` - current user password
    `code` - TOTP token
  """
  @spec confirm_totp(User.t(), map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t() | atom()}
  def confirm_totp(%User{} = user, attrs) do
    with :ok <- validate_totp_confirmation(user, attrs) do
      user
      |> Changeset.confirm_totp()
      |> User.update_and_set_cache()
    end
  end

  @doc """
  Confirms TOTP and atomically replaces the recovery codes.

  The plaintext codes are returned once so the enrolling client can keep them
  visible after confirmation. Only password hashes are stored with the user.
  """
  @spec confirm_totp_with_backup_codes(User.t(), map()) ::
          {:ok, User.t(), list(binary)} | {:error, Ecto.Changeset.t() | atom()}
  def confirm_totp_with_backup_codes(%User{} = user, attrs) do
    with :ok <- validate_totp_confirmation(user, attrs),
         codes <- BackupCodes.generate(),
         hashed_codes <- Enum.map(codes, &Pleroma.Password.Pbkdf2.hash_pwd_salt/1),
         {:ok, user} <-
           user
           |> Changeset.confirm_totp(hashed_codes)
           |> User.update_and_set_cache() do
      {:ok, user, codes}
    end
  end

  @doc """
  Disables the TOTP method for user.

  `attrs`:
    `password` - current user password
  """
  @spec disable_totp(User.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def disable_totp(%User{} = user) do
    user
    |> Changeset.disable_totp()
    |> Changeset.disable()
    |> User.update_and_set_cache()
  end

  @doc "Disables TOTP after checking the current persisted factor."
  @spec disable_totp(User.t(), term()) :: {:ok, User.t()} | {:error, term()}
  def disable_totp(%User{} = user, code) do
    verified_settings_change(user, code, &disable_totp/1, false)
  end

  @doc """
  Force disables all MFA methods for user.
  """
  @spec disable(User.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def disable(%User{} = user) do
    user
    |> Changeset.disable_totp()
    |> Changeset.disable(true)
    |> User.update_and_set_cache()
  end

  @doc "Disables all methods after checking the current persisted factor."
  @spec disable(User.t(), term()) :: {:ok, User.t()} | {:error, term()}
  def disable(%User{} = user, code) do
    verified_settings_change(user, code, &disable/1, false)
  end

  # Password confirmation remains the API's responsibility. Factor proof and
  # its settings mutation must share this SQL lock on both application nodes.
  # Disabling a method erases its recovery codes; regeneration replaces them.
  # A waiting request therefore cannot reuse the previous hashes or overwrite
  # a factor enrolled after the request's account snapshot was loaded.
  defp verified_settings_change(%User{local: true, id: id}, code, operation, required?)
       when is_binary(id) and id != "" do
    Repo.transaction(fn ->
      current = Repo.one(from(user in User, where: user.id == ^id, lock: "FOR UPDATE"))

      with %User{local: true} = current <- current,
           :ok <- verify_settings_change(current, code, required?),
           {:ok, result} <- operation.(current) do
        result
      else
        {:error, reason} -> Repo.rollback(reason)
        _ -> Repo.rollback(:invalid_token)
      end
    end)
  end

  defp verified_settings_change(_user, _code, _operation, _required?),
    do: {:error, :invalid_token}

  defp verify_settings_change(user, code, required?) do
    if required? or require?(user), do: verify_code(user, code), else: :ok
  end

  @doc """
  Checks if the user has MFA method enabled.
  """
  def method_enabled?(method, settings) do
    with {:ok, %{confirmed: true} = _} <- Map.fetch(settings, method) do
      true
    else
      _ -> false
    end
  end

  @doc """
  Checks if the user has enabled at least one MFA method.
  """
  def enabled?(settings) do
    Settings.mfa_methods()
    |> Enum.map(fn m -> method_enabled?(m, settings) end)
    |> Enum.any?()
  end

  # Confirmation can arrive before setup or with malformed request data.
  # Validate the pending settings before dereferencing them. The same bounded
  # code limit is used by verify_code/2; cryptographic validation remains TOTP's
  # responsibility and no backup codes are generated on a failed confirmation.
  defp validate_totp_confirmation(%User{} = user, attrs) do
    with %Settings{totp: %Settings.TOTP{secret: secret}} <- fetch_settings(user),
         true <- is_binary(secret) and byte_size(secret) > 0,
         %{"code" => code} when is_binary(code) and byte_size(code) in 1..64 <- attrs,
         {:ok, :pass} <- TOTP.validate_token(secret, code) do
      :ok
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_secret_and_token}
    end
  end
end

# end of mfa.ex
