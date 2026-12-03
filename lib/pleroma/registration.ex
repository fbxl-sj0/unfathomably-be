# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: registration.ex
# Purpose: Persist provider-scoped identity bindings and safe form prefills.
# Responsibilities: Binding constraints and text-only metadata accessors.
# Does not verify provider callbacks or establish email ownership.

defmodule Pleroma.Registration do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Pleroma.Registration
  alias Pleroma.Repo
  alias Pleroma.User

  @primary_key {:id, FlakeId.Ecto.CompatType, autogenerate: true}

  schema "registrations" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    field(:provider, :string)
    field(:uid, :string)
    field(:info, :map, default: %{})

    timestamps()
  end

  def nickname(registration, default \\ nil),
    do: text_field(registration, "nickname", default)

  def email(registration, default \\ nil),
    do: text_field(registration, "email", default)

  def name(registration, default \\ nil),
    do: text_field(registration, "name", default)

  def description(registration, default \\ nil),
    do: text_field(registration, "description", default)

  # Older callbacks could persist structured values or null metadata. These
  # accessors also protect existing rows without rewriting identity bindings.
  defp text_field(%Registration{info: info}, key, default) when is_map(info) do
    case Map.get(info, key, default) do
      value when is_binary(value) -> if String.valid?(value), do: value, else: default
      nil -> nil
      _ -> default
    end
  end

  defp text_field(_registration, _key, default), do: default

  def changeset(registration, params \\ %{}) do
    registration
    |> cast(params, [:user_id, :provider, :uid, :info])
    |> validate_required([:provider, :uid])
    |> foreign_key_constraint(:user_id)
    |> unique_constraint(:uid, name: :registrations_provider_uid_index)
  end

  def bind_to_user(registration, user) do
    registration
    |> changeset(%{user_id: (user && user.id) || nil})
    |> Repo.update()
  end

  @doc "Binds a verified login without replacing another account's existing identity binding."
  def bind_if_unbound(%Registration{id: id}, %User{id: user_id} = user)
      when not is_nil(id) and not is_nil(user_id) do
    Repo.transaction(fn ->
      case Repo.one(from(r in Registration, where: r.id == ^id, lock: "FOR UPDATE")) do
        %Registration{user_id: nil} = current ->
          case bind_to_user(current, user) do
            {:ok, bound} -> bound
            {:error, reason} -> Repo.rollback(reason)
          end

        %Registration{user_id: ^user_id} = current ->
          current

        %Registration{} ->
          Repo.rollback(:already_bound)

        nil ->
          Repo.rollback(:not_found)
      end
    end)
  end

  def bind_if_unbound(_registration, _user), do: {:error, :not_found}

  def get_by_provider_uid(provider, uid) do
    Repo.get_by(Registration,
      provider: to_string(provider),
      uid: to_string(uid)
    )
  end
end

# end of registration.ex
