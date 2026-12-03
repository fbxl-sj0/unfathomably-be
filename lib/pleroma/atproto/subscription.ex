# Unfathomably BE
# ----------------
#
# File: atproto/subscription.ex
#
# Purpose:
#   Track Bluesky followers imported for managed local AT Protocol identities.
#
# Responsibilities:
#   - associate one remote AT identity with one followed local account
#   - record whether the bridge created the local follow relationship
#   - retain the last successful AppView observation for safe reconciliation
#
# This file intentionally does NOT create relationships, query an AppView, or
# retain AT Protocol credentials.

defmodule Pleroma.ATProto.Subscription do
  use Ecto.Schema

  import Ecto.Changeset

  alias Pleroma.ATProto.Identity
  alias Pleroma.User

  @primary_key {:id, FlakeId.Ecto.CompatType, autogenerate: true}

  schema "atproto_subscriptions" do
    field(:follower_did, :string)
    field(:owns_relationship, :boolean, default: false)
    field(:last_seen_at, :utc_datetime_usec)

    belongs_to(:target_user, User, type: FlakeId.Ecto.CompatType)
    belongs_to(:follower_identity, Identity, type: FlakeId.Ecto.CompatType)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(subscription, attrs) do
    subscription
    |> cast(attrs, [
      :target_user_id,
      :follower_identity_id,
      :follower_did,
      :owns_relationship,
      :last_seen_at
    ])
    |> validate_required([
      :target_user_id,
      :follower_identity_id,
      :follower_did,
      :owns_relationship,
      :last_seen_at
    ])
    |> validate_change(:follower_did, &validate_did/2)
    |> validate_length(:follower_did, max: 2_048)
    |> unique_constraint([:target_user_id, :follower_did])
  end

  defp validate_did(:follower_did, did) do
    if Pleroma.ATProto.Validation.valid_did?(did),
      do: [],
      else: [follower_did: "is not a valid AT DID"]
  end
end

# end of atproto/subscription.ex
