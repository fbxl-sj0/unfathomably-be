# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: pleroma_authenticator.ex
# Purpose: Authenticate local credentials and provision verified provider identities.
# Responsibilities: Validate registration data and commit account binding atomically.
# Does not validate provider callbacks or implement the provider HTTP transport.

defmodule Pleroma.Web.Auth.PleromaAuthenticator do
  import Ecto.Query

  alias Pleroma.Config
  alias Pleroma.Emails.Mailer
  alias Pleroma.Emails.UserEmail
  alias Pleroma.Registration
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Plugs.AuthenticationPlug

  import Pleroma.Web.Auth.Helpers, only: [fetch_credentials: 1, fetch_user: 1]

  @behaviour Pleroma.Web.Auth.Authenticator

  # Both identity columns are varchar(255). PostgreSQL counts code points,
  # not grapheme clusters; four bytes per code point bounds UTF-8 validation.
  @identity_characters 255
  @identity_bytes @identity_characters * 4

  def confirm_current_password(%User{local: true, password_hash: hash} = user, password)
      when is_binary(hash) and byte_size(hash) > 0 and is_binary(password) and
             byte_size(password) > 0 do
    # The wrapper supplies a fresh persisted account; retain the same supported
    # hash upgrades as ordinary login without performing another user lookup.
    if AuthenticationPlug.checkpw(password, hash),
      do: AuthenticationPlug.maybe_update_password(user, password),
      else: {:error, :invalid_credentials}
  end

  def confirm_current_password(_user, _password), do: {:error, :invalid_credentials}

  def get_user(%Plug.Conn{} = conn) do
    with {:ok, {name, password}} <- fetch_credentials(conn),
         {_, %User{} = user} <- {:user, fetch_user(name)},
         {_, true} <- {:checkpw, AuthenticationPlug.checkpw(password, user.password_hash)},
         {:ok, user} <- AuthenticationPlug.maybe_update_password(user, password) do
      {:ok, user}
    else
      {:error, _reason} = error -> error
      error -> {:error, error}
    end
  end

  @doc """
  Gets or creates Pleroma.Registration record from Ueberauth assigns.
  Note: some strategies (like `keycloak`) might need extra configuration to fill `uid` from callback response —
    see [`docs/config.md`](docs/config.md).
  """
  def get_registration(%Plug.Conn{assigns: %{ueberauth_auth: %{uid: nil}}}),
    do: {:error, :missing_uid}

  def get_registration(%Plug.Conn{
        assigns: %{ueberauth_auth: %{provider: provider, uid: uid} = auth}
      })
      when (is_atom(provider) or is_binary(provider)) and
             (is_binary(uid) or is_integer(uid)) and not is_nil(provider) and
             provider not in [true, false] do
    with {:ok, provider} <- provider_identity(provider),
         {:ok, uid} <- provider_identity(uid) do
      get_or_create_registration(provider, uid, auth)
    end
  end

  def get_registration(%Plug.Conn{assigns: %{ueberauth_auth: _}}),
    do: {:error, :invalid_provider_identity}

  def get_registration(%Plug.Conn{} = _conn), do: {:error, :missing_credentials}

  defp provider_identity(value) do
    value = to_string(value)

    if byte_size(value) <= @identity_bytes and String.valid?(value) and
         length(String.to_charlist(value)) <= @identity_characters and String.trim(value) != "" and
         not String.match?(value, ~r/[\x00-\x1F\x7F]/u) do
      {:ok, value}
    else
      {:error, :invalid_provider_identity}
    end
  end

  defp get_or_create_registration(provider, uid, auth) do
    registration = Registration.get_by_provider_uid(provider, uid)

    if registration do
      {:ok, registration}
    else
      info = Map.get(auth, :info)
      info = if is_map(info), do: info, else: %{}

      changeset =
        Registration.changeset(%Registration{}, %{
          provider: provider,
          uid: uid,
          info: %{
            "nickname" => provider_text(info, :nickname),
            "email" => provider_text(info, :email),
            "name" => provider_text(info, :name),
            "description" => provider_text(info, :description)
          }
        })

      # Concurrent callbacks must use the committed provider/UID identity,
      # not an uninserted struct returned by ON CONFLICT DO NOTHING.
      with {:ok, _} <-
             Repo.insert(changeset,
               on_conflict: :nothing,
               conflict_target: [:provider, :uid]
             ),
           %Registration{} = registration <- Registration.get_by_provider_uid(provider, uid) do
        {:ok, registration}
      else
        {:error, _} = error ->
          error

        nil ->
          {:error, Ecto.Changeset.add_error(changeset, :uid, "registration no longer exists")}
      end
    end
  end

  # Provider metadata is a form prefill, not proof of email ownership. Keep
  # structured claims out of HTML fields and native registration attributes.
  defp provider_text(info, key) do
    case Map.get(info, key) do
      value when is_binary(value) -> if String.valid?(value), do: value, else: nil
      _ -> nil
    end
  end

  @doc "Creates Pleroma.User record basing on params and Pleroma.Registration record."
  def create_from_registration(
        %Plug.Conn{params: %{"authorization" => registration_attrs}},
        %Registration{} = registration
      ) do
    # This lock is shared by both application nodes. Keep account insertion
    # and provider binding in one transaction so a retry cannot create an
    # orphan account or replace the identity established by another callback.
    Repo.transaction(fn ->
      current =
        if registration.id do
          Repo.one(
            from(r in Registration,
              where: r.id == ^registration.id,
              lock: "FOR UPDATE"
            )
          )
        end

      case current do
        %Registration{user_id: user_id} = current when not is_nil(user_id) ->
          case Repo.get(User, user_id) do
            %User{} = user -> user
            nil -> rollback_registration(current, "linked account no longer exists")
          end

        %Registration{} = current ->
          create_registered_user(registration_attrs, current)

        nil ->
          rollback_registration(registration, "registration no longer exists")
      end
    end)
  end

  defp rollback_registration(registration, message) do
    registration
    |> Registration.changeset()
    |> Ecto.Changeset.add_error(:id, message)
    |> Repo.rollback()
  end

  defp create_registered_user(registration_attrs, registration) do
    nickname = value([registration_attrs["nickname"], Registration.nickname(registration)])
    email = value([registration_attrs["email"], Registration.email(registration)])
    name = value([registration_attrs["name"], Registration.name(registration)]) || nickname
    bio = value([registration_attrs["bio"], Registration.description(registration)]) || ""

    random_password = :crypto.strong_rand_bytes(64) |> Base.encode64()
    activation_required = Config.get([:instance, :account_activation_required], false)

    changeset =
      User.register_changeset(
        %User{},
        %{
          email: email,
          nickname: nickname,
          name: name,
          bio: bio,
          password: random_password,
          password_confirmation: random_password
        },
        external: true
      )

    changeset =
      if activation_required,
        do: Ecto.Changeset.validate_required(changeset, [:email]),
        else: changeset

    with {:ok, new_user} <-
           Repo.insert(changeset),
         {:ok, _} <- Registration.bind_to_user(registration, new_user),
         {:ok, _} <- enqueue_external_confirmation(new_user) do
      new_user
    else
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp enqueue_external_confirmation(%User{is_confirmed: false} = user) do
    # Mailer enqueues through Oban/Repo. The job commits with the binding and
    # cannot deliver for a failed or rolled-back provisioning transaction.
    user |> UserEmail.account_confirmation_email() |> Mailer.deliver_async()
  end

  defp enqueue_external_confirmation(_user), do: {:ok, :not_required}

  # Leave invalid non-text values to the changeset instead of invoking the
  # String.Chars protocol on untrusted form fields before validation.
  defp value(list), do: Enum.find(list, &(&1 not in [nil, ""]))

  def handle_error(%Plug.Conn{} = _conn, error) do
    error
  end

  def auth_template, do: nil

  def oauth_consumer_template, do: nil

  @doc "Changes Pleroma.User password in the database"
  def change_password(user, password, new_password, new_password) do
    case CommonAPI.Utils.confirm_current_password(user, password) do
      {:ok, user} ->
        with {:ok, _user} <-
               User.reset_password(user, %{
                 password: new_password,
                 password_confirmation: new_password
               }) do
          {:ok, user}
        end

      error ->
        error
    end
  end

  def change_password(_, _, _, _), do: {:error, :password_confirmation}
end

# end of pleroma_authenticator.ex
