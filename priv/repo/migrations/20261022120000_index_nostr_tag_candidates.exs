# Unfathomably BE
# File: 20261022120000_index_nostr_tag_candidates.exs
# Purpose: Index selective Nostr tag lookups before candidate limits.
# Responsibilities: Add an online JSONB tags index usable by repair queries.
# Does not change event data, visibility policy, or queue state.

defmodule Pleroma.Repo.Migrations.IndexNostrTagCandidates do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def change do
    create_if_not_exists(
      index(:nostr_events, ["(data->'tags') jsonb_path_ops"],
        name: :nostr_events_tags_path_index,
        using: :gin,
        concurrently: true
      )
    )
  end
end

# end of 20261022120000_index_nostr_tag_candidates.exs
