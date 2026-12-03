# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably BE
# File: password_reset_token.ex
# Purpose: issue and redeem local password-reset tokens.
# Responsibilities: token lifetime, one-use state, and binding to the current
# account password state.
# Does not contain: email rendering or password hashing policy.

defmodule Pleroma.PasswordResetToken do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.PasswordResetToken
  alias Pleroma.Repo
  alias Pleroma.User

  schema "password_reset_tokens" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    field(:token, :string)
    field(:used, :boolean, default: false)
    field(:password_hash_digest, :binary)

    timestamps()
  end

  def create_token(%User{local: true, password_hash: password_hash} = user)
      when is_binary(password_hash) and byte_size(password_hash) > 0 do
    token = Pleroma.Crypto.Random.urlsafe(:high)

    reset_token = %PasswordResetToken{
      user_id: user.id,
      used: false,
      token: token,
      password_hash_digest: password_hash_digest(password_hash)
    }

    Repo.insert(reset_token)
  end

  def create_token(%User{}), do: {:error, :password_not_set}

  def used_changeset(struct) do
    struct
    |> cast(%{}, [])
    |> put_change(:used, true)
  end

  @spec reset_password(binary(), map()) :: {:ok, User.t()} | {:error, binary()}
  def reset_password(token, data) do
    result =
      Repo.transaction(fn ->
        # Serialize competing redemption attempts and observe password changes
        # committed by another active-active node before authorizing the reset.
        with %{used: false} = reset_token <-
               Repo.one(
                 from(record in PasswordResetToken,
                   where: record.token == ^token,
                   lock: "FOR UPDATE"
                 )
               ),
             false <- expired?(reset_token),
             %User{} = user <-
               Repo.one(
                 from(record in User,
                   where: record.id == ^reset_token.user_id,
                   lock: "FOR UPDATE"
                 )
               ),
             true <- password_hash_matches?(reset_token.password_hash_digest, user.password_hash),
             {:ok, _user} <- User.reset_password(user, data),
             {:ok, reset_token} <- Repo.update(used_changeset(reset_token)) do
          reset_token
        else
          _reason -> Repo.rollback(:invalid_token)
        end
      end)

    case result do
      {:ok, reset_token} -> {:ok, reset_token}
      {:error, _reason} -> {:error, token}
    end
  end

  def expired?(%__MODULE__{inserted_at: inserted_at}) do
    validity = Pleroma.Config.get([:instance, :password_reset_token_validity], 0)

    now = NaiveDateTime.utc_now()

    difference = NaiveDateTime.diff(now, inserted_at)

    difference > validity
  end

  defp password_hash_digest(password_hash),
    do: :crypto.hash(:sha256, password_hash)

  defp password_hash_matches?(digest, password_hash)
       when is_binary(digest) and byte_size(digest) == 32 and is_binary(password_hash) do
    Plug.Crypto.secure_compare(digest, password_hash_digest(password_hash))
  end

  defp password_hash_matches?(_digest, _password_hash), do: false
end

# End of password_reset_token.ex
