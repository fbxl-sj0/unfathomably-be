# Project: Unfathomably backend
# File: 20261020170000_create_group_vote_settings.exs
# Purpose: Persist per-local-group vote policies.
# Responsibilities:
#   - store separate post/comment upvote/downvote modes
#   - preserve permissive behavior until moderators opt into a restriction
# This file intentionally does not contain application policy enforcement.

defmodule Pleroma.Repo.Migrations.CreateGroupVoteSettings do
  use Ecto.Migration

  def change do
    create table(:group_vote_settings, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:group_id, references(:users, type: :uuid, on_delete: :delete_all), null: false)
      add(:post_upvotes, :string, null: false, default: "all")
      add(:post_downvotes, :string, null: false, default: "all")
      add(:comment_upvotes, :string, null: false, default: "all")
      add(:comment_downvotes, :string, null: false, default: "all")

      timestamps()
    end

    create(unique_index(:group_vote_settings, [:group_id]))

    create(
      constraint(:group_vote_settings, :group_vote_settings_modes_check,
        check:
          "post_upvotes IN ('all', 'local', 'subscribed', 'disabled') AND " <>
            "post_downvotes IN ('all', 'local', 'subscribed', 'disabled') AND " <>
            "comment_upvotes IN ('all', 'local', 'subscribed', 'disabled') AND " <>
            "comment_downvotes IN ('all', 'local', 'subscribed', 'disabled')"
      )
    )
  end
end

# end of 20261020170000_create_group_vote_settings.exs
