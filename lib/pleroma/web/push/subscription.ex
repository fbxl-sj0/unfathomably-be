# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: subscription.ex. Stores per-token push endpoints and enforces account capacity.
# Delivery scheduling and outbound HTTP policy are handled by the push worker and HTTP adapter.

defmodule Pleroma.Web.Push.Subscription do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.HTTP.PublicAddress
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Push.Subscription

  @type t :: %__MODULE__{}

  # Keep the delivery budget large enough for existing browsers and devices.
  # Existing records above this limit can still be managed by their owners.
  @account_limit 20

  def account_limit, do: @account_limit

  schema "push_subscriptions" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    belongs_to(:token, Token)
    field(:endpoint, :string)
    field(:key_p256dh, :string)
    field(:key_auth, :string)
    field(:data, :map, default: %{})

    timestamps()
  end

  # credo:disable-for-next-line Credo.Check.Readability.MaxLineLength
  @supported_alert_types ~w[follow favourite mention status reblog poll pleroma:chat_mention pleroma:emoji_reaction]a

  defp alerts(%{data: %{alerts: alerts}}) when is_map(alerts) do
    alerts = Map.take(alerts, @supported_alert_types)
    %{"alerts" => alerts}
  end

  defp alerts(_params), do: %{"alerts" => %{}}

  def enabled?(subscription, "follow_request") do
    enabled?(subscription, "follow")
  end

  def enabled?(subscription, alert_type) do
    get_in(subscription.data, ["alerts", alert_type])
  end

  def create(
        %User{} = user,
        %Token{} = token,
        %{
          subscription: %{
            endpoint: endpoint,
            keys: %{auth: key_auth, p256dh: key_p256dh}
          }
        } = params
      ) do
    registration =
      changeset(%Subscription{user_id: user.id, token_id: token.id}, %{
        endpoint: endpoint,
        key_auth: ensure_base64_urlsafe(key_auth),
        key_p256dh: ensure_base64_urlsafe(key_p256dh),
        data: alerts(params)
      })

    if registration.valid? do
      Repo.transact(fn ->
        # Separate HA nodes can register different tokens for the same user.
        # Hold the account row lock through the capacity check and insert.
        account =
          from(u in User, where: u.id == ^user.id, select: u.id, lock: "FOR NO KEY UPDATE")

        subscriptions = from(s in Subscription, where: s.user_id == ^user.id)

        with id when not is_nil(id) <- Repo.one(account),
             :ok <- check_capacity(subscriptions, token.id) do
          Repo.insert(registration,
            on_conflict: {:replace, [:endpoint, :key_auth, :key_p256dh, :data, :updated_at]},
            conflict_target: [:user_id, :token_id],
            returning: true
          )
        else
          nil -> {:error, :not_found}
          {:error, _reason} = error -> error
        end
      end)
    else
      {:error, %{registration | action: :insert}}
    end
  end

  defp check_capacity(subscriptions, token_id) do
    refreshing? = Repo.exists?(where(subscriptions, token_id: ^token_id))

    if refreshing? or not Repo.exists?(offset(subscriptions, ^(@account_limit - 1))) do
      :ok
    else
      {:error, :subscription_limit}
    end
  end

  def changeset(%Subscription{} = subscription, attrs) do
    subscription
    |> cast(attrs, [:endpoint, :key_auth, :key_p256dh, :data])
    |> validate_required([:endpoint, :key_auth, :key_p256dh, :data])
    |> validate_length(:endpoint, max: 2_048)
    |> validate_change(:endpoint, &validate_endpoint/2)
  end

  @doc "Gets subsciption by user & token"
  @spec get(User.t(), Token.t()) :: {:ok, t()} | {:error, :not_found}
  def get(%User{id: user_id}, %Token{id: token_id}) do
    case Repo.get_by(Subscription, user_id: user_id, token_id: token_id) do
      nil -> {:error, :not_found}
      subscription -> {:ok, subscription}
    end
  end

  def update(user, token, params) do
    with {:ok, subscription} <- get(user, token) do
      subscription
      |> change(data: alerts(params))
      |> Repo.update()
    end
  end

  def delete(user, token) do
    with {:ok, subscription} <- get(user, token),
         do: Repo.delete(subscription)
  end

  def delete_if_exists(user, token) do
    case get(user, token) do
      {:error, _} -> {:ok, nil}
      {:ok, sub} -> Repo.delete(sub)
    end
  end

  # Some webpush clients (e.g. iOS Toot!) use an non urlsafe base64 as an encoding for the key.
  # However, the web push rfs specify to use base64 urlsafe, and the `web_push_encryption` library
  # we use requires the key to be properly encoded. So we just convert base64 to urlsafe base64.
  defp ensure_base64_urlsafe(string) do
    string
    |> String.replace("+", "-")
    |> String.replace("/", "_")
    |> String.replace("=", "")
  end

  defp validate_endpoint(:endpoint, endpoint) when is_binary(endpoint) do
    with {:ok, %URI{scheme: "https", host: host, userinfo: nil}}
         when is_binary(host) and host != "" <-
           URI.new(endpoint),
         true <- PublicAddress.public_url?(endpoint) do
      []
    else
      _ -> [endpoint: "must be a public HTTPS URL"]
    end
  end

  defp validate_endpoint(:endpoint, _endpoint), do: [endpoint: "must be a public HTTPS URL"]
end

# end of subscription.ex
