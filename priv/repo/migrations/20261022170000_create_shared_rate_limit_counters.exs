# Project: Unfathomably request protection
# File: 20261022170000_create_shared_rate_limit_counters.exs
# Purpose: Create storage for cluster-shared hashed rate-limit counters.
# Responsibilities: Enforce unique key hashes and index bounded expiry cleanup.
# Does not contain: Raw caller IP addresses or endpoint-specific policy.
defmodule Pleroma.Repo.Migrations.CreateSharedRateLimitCounters do
  use Ecto.Migration

  def change do
    create table(:shared_rate_limit_counters, primary_key: false) do
      add(:key_hash, :binary, primary_key: true)
      add(:hits, :integer, null: false, default: 1)
      add(:expires_at, :timestamptz, null: false)
    end

    create(index(:shared_rate_limit_counters, [:expires_at]))
    create(constraint(:shared_rate_limit_counters, :positive_hits, check: "hits > 0"))
  end
end

# End of 20261022170000_create_shared_rate_limit_counters.exs
