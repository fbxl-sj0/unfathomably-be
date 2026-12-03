# Project: Unfathomably block synchronization
# File: 20261017213000_create_block_synchronization_states.exs
# Purpose: Persist remote block revisions, including absent-row Undo operations.
# Responsibilities: Pair identity, cascading actor cleanup and retention index.
# This file does not backfill blocks or enable synchronization/disclosure.
defmodule Pleroma.Repo.Migrations.CreateBlockSynchronizationStates do
  use Ecto.Migration

  def change do
    create table(:block_synchronization_states, primary_key: false) do
      add(:source_id, references(:users, type: :uuid, on_delete: :delete_all), primary_key: true)
      add(:target_id, references(:users, type: :uuid, on_delete: :delete_all), primary_key: true)
      add(:revision, :uuid, null: false)
      add(:changed_at, :naive_datetime_usec, null: false)
    end

    create(index(:block_synchronization_states, [:target_id]))
    create(index(:block_synchronization_states, [:changed_at]))
  end
end

# end of 20261017213000_create_block_synchronization_states.exs
