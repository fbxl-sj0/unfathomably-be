# Project: Unfathomably backend
# File: 20261023030000_delete_legacy_id_sequences.exs
# Purpose: Remove orphaned PostgreSQL sequences from the Flake ID migrations.
# Responsibilities: Drop only the obsolete users, activities, and chats ID sequences.
# This file does not change table IDs, defaults, or application-generated IDs.

defmodule Pleroma.Repo.Migrations.DeleteLegacyIdSequences do
  use Ecto.Migration

  def up do
    execute("DROP SEQUENCE IF EXISTS activities_id_seq")
    execute("DROP SEQUENCE IF EXISTS chats_id_seq")
    execute("DROP SEQUENCE IF EXISTS users_id_seq")
  end

  def down do
    execute("CREATE SEQUENCE IF NOT EXISTS activities_id_seq")
    execute("CREATE SEQUENCE IF NOT EXISTS chats_id_seq")
    execute("CREATE SEQUENCE IF NOT EXISTS users_id_seq")
  end
end

# end of 20261023030000_delete_legacy_id_sequences.exs
