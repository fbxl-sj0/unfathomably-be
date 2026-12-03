# Unfathomably BE
# ----------------
#
# File: 20260922143000_add_atproto_subscriptions.exs
#
# Purpose:
#   Persist the bounded Bluesky follower graph for managed local identities.
#
# Responsibilities:
#   - associate imported follower identities with local target accounts
#   - record bridge ownership of projected follow relationships
#   - support safe last-seen reconciliation and cascade cleanup
#
# This file intentionally does NOT store follower feeds, credentials, or global
# AT Protocol repository events.

defmodule Pleroma.Repo.Migrations.AddAtprotoSubscriptions do
  use Ecto.Migration

  def change do
    create table(:atproto_subscriptions, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:target_user_id, references(:users, type: :uuid, on_delete: :delete_all), null: false)

      add(
        :follower_identity_id,
        references(:atproto_identities, type: :uuid, on_delete: :delete_all),
        null: false
      )

      add(:follower_did, :text, null: false)
      add(:owns_relationship, :boolean, null: false, default: false)
      add(:last_seen_at, :utc_datetime_usec, null: false)

      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:atproto_subscriptions, [:target_user_id, :follower_did]))
    create(index(:atproto_subscriptions, [:follower_identity_id]))
    create(index(:atproto_subscriptions, [:target_user_id, :last_seen_at]))
  end
end

# end of 20260922143000_add_atproto_subscriptions.exs
