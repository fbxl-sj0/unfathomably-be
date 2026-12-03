# Unfathomably session management
# File: 20261123180000_add_oauth_token_last_active.exs
# Adds a nullable last-use timestamp. Existing tokens have no recorded activity
# until their next authenticated request. The migration does not rewrite rows.

defmodule Pleroma.Repo.Migrations.AddOAuthTokenLastActive do
  use Ecto.Migration

  def up do
    # The rollout leaves the peer serving requests. If its workload prevents
    # taking the table lock promptly, let the migration fail and retry later.
    execute("SET LOCAL lock_timeout = '5s'")

    alter table(:oauth_tokens) do
      add(:last_active, :naive_datetime_usec)
    end
  end

  def down do
    execute("SET LOCAL lock_timeout = '5s'")

    alter table(:oauth_tokens) do
      remove(:last_active)
    end
  end
end

# end of 20261123180000_add_oauth_token_last_active.exs
