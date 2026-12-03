# Project: Unfathomably search maintenance
# File: 20261023120000_allow_search_repair_checkpoint.exs
# Purpose: Permit a separate resumable checkpoint for SQL-side index repair.
# Responsibilities: Expand only the maintenance-state name constraint.
# This migration does not scan, rewrite or delete search documents.

defmodule Pleroma.Repo.Migrations.AllowSearchRepairCheckpoint do
  use Ecto.Migration

  def up do
    drop(constraint(:search_index_cleanup_states, :search_index_cleanup_name))

    create(
      constraint(:search_index_cleanup_states, :search_index_cleanup_name,
        check: "name IN ('objects', 'objects_repair')"
      )
    )
  end

  def down do
    execute("DELETE FROM search_index_cleanup_states WHERE name = 'objects_repair'")
    drop(constraint(:search_index_cleanup_states, :search_index_cleanup_name))

    create(
      constraint(:search_index_cleanup_states, :search_index_cleanup_name,
        check: "name = 'objects'"
      )
    )
  end
end

# end of 20261023120000_allow_search_repair_checkpoint.exs
