# Project: Unfathomably account security
# File: 20261016120000_add_reauthentication_buckets.exs
# Purpose: Add shared, short-lived sensitive-action counters.
# Responsibilities: Bounded key layout and an indexed expiry path.
# Does not alter user/token tables or unrelated maintenance migrations.

defmodule Pleroma.Repo.Migrations.AddReauthenticationBuckets do
  use Ecto.Migration

  def change do
    # No foreign keys: expiry owns these disposable hashed identities, and
    # adding this table must not lock accounts during a rolling deployment.
    execute(
      """
      CREATE TABLE unfathomably_reauthentication_buckets (
        key bytea PRIMARY KEY CHECK (octet_length(key) = 32),
        attempts integer NOT NULL CHECK (attempts > 0),
        expires_at timestamptz NOT NULL
      )
      """,
      "DROP TABLE unfathomably_reauthentication_buckets"
    )

    execute(
      """
      CREATE INDEX unfathomably_reauthentication_expiry
      ON unfathomably_reauthentication_buckets (expires_at, key)
      """,
      "DROP INDEX unfathomably_reauthentication_expiry"
    )
  end
end

# end of 20261016120000_add_reauthentication_buckets.exs
