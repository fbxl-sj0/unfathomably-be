# Unfathomably backend local-state maintenance
#
# File: 20260921120000_add_local_state_cleanup_indexes.exs
#
# Purpose:
#
#   Add small ordered indexes for the bounded local-state janitor.
#
# Responsibilities:
#
#   * locate expired OAuth records without scanning credential tables
#   * locate abandoned unconfirmed registrations without scanning remote users
#   * locate expired account backups in retention order
#
# This migration intentionally does NOT remove records or change retention.

defmodule Pleroma.Repo.Migrations.AddLocalStateCleanupIndexes do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS oauth_tokens_expiration_cleanup_index
    ON oauth_tokens (valid_until, id)
    """)

    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS oauth_authorizations_expiration_cleanup_index
    ON oauth_authorizations (valid_until, id)
    """)

    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS oauth_authorizations_used_cleanup_index
    ON oauth_authorizations (updated_at, id)
    WHERE used = true
    """)

    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS users_unconfirmed_cleanup_index
    ON users (inserted_at, id)
    WHERE local = true
      AND is_confirmed = false
      AND is_approved = true
      AND is_active = true
      AND is_admin = false
      AND is_moderator = false
      AND note_count = 0
    """)

    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS backups_expiration_cleanup_index
    ON backups (inserted_at, id)
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS backups_expiration_cleanup_index")
    execute("DROP INDEX CONCURRENTLY IF EXISTS users_unconfirmed_cleanup_index")
    execute("DROP INDEX CONCURRENTLY IF EXISTS oauth_authorizations_used_cleanup_index")
    execute("DROP INDEX CONCURRENTLY IF EXISTS oauth_authorizations_expiration_cleanup_index")
    execute("DROP INDEX CONCURRENTLY IF EXISTS oauth_tokens_expiration_cleanup_index")
  end
end

# end of 20260921120000_add_local_state_cleanup_indexes.exs
