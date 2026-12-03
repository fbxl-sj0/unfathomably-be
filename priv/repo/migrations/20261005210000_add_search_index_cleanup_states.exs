# Unfathomably search maintenance
# File: 20261005210000_add_search_index_cleanup_states.exs
# Purpose: Create a single bounded maintenance checkpoint, not another index.
# Does not copy objects, search documents or historical job payloads.

defmodule Pleroma.Repo.Migrations.AddSearchIndexCleanupStates do
  use Ecto.Migration

  def change do
    create table(:search_index_cleanup_states, primary_key: false) do
      add(:name, :text, primary_key: true)
      add(:offset, :bigint, null: false, default: 0)
      add(:pending_task_id, :bigint)
      add(:pending_document_ids, {:array, :text}, null: false, default: [])
      timestamps()
    end

    create(
      constraint(:search_index_cleanup_states, :search_index_cleanup_name,
        check: "name = 'objects'"
      )
    )

    create(
      constraint(:search_index_cleanup_states, :search_index_cleanup_offset,
        check: "\"offset\" >= 0 AND (pending_task_id IS NULL OR pending_task_id >= 0)"
      )
    )

    create(
      constraint(:search_index_cleanup_states, :search_index_cleanup_pending,
        check:
          "cardinality(pending_document_ids) <= 500 AND " <>
            "((pending_task_id IS NULL) = (cardinality(pending_document_ids) = 0))"
      )
    )
  end
end

# end of 20261005210000_add_search_index_cleanup_states.exs
