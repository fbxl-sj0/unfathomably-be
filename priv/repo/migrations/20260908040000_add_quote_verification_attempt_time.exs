# Unfathomably BE: quote authorization recovery
# File: 20260908040000_add_quote_verification_attempt_time.exs
# Persist retry pacing independently of disposable Oban history. This migration
# does not change quote permissions or mark any unverified quote as accepted.

defmodule Pleroma.Repo.Migrations.AddQuoteVerificationAttemptTime do
  use Ecto.Migration

  def change do
    alter table(:quote_authorizations) do
      add(:verification_attempted_at, :naive_datetime)
    end
  end
end

# end of 20260908040000_add_quote_verification_attempt_time.exs
