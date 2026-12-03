# Unfathomably BE
# File: 20261115013000_record_exhausted_actor_refresh.exs
# Purpose: Retain one timestamp when a remote actor exhausts automatic refresh retries.
# Responsibilities: Add optional retry state to existing accounts without backfilling.
# This migration does not modify existing actor data or federation settings.

defmodule Pleroma.Repo.Migrations.RecordExhaustedActorRefresh do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add(:last_actor_refresh_failure_at, :naive_datetime_usec)
    end
  end
end

# end of 20261115013000_record_exhausted_actor_refresh.exs
