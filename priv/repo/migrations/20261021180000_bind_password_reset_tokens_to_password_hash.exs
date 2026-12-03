# Unfathomably BE
# File: 20261021180000_bind_password_reset_tokens_to_password_hash.exs
# Purpose: bind reset tokens to the password state from which they were issued.
# Responsibilities: add the digest field and retire pre-upgrade reset links.
# Does not contain: user password data or token-generation logic.

defmodule Pleroma.Repo.Migrations.BindPasswordResetTokensToPasswordHash do
  use Ecto.Migration

  def up do
    alter table(:password_reset_tokens) do
      add(:password_hash_digest, :binary)
    end

    execute("UPDATE password_reset_tokens SET used = TRUE WHERE used = FALSE")
  end

  def down do
    execute("UPDATE password_reset_tokens SET used = TRUE WHERE used = FALSE")

    alter table(:password_reset_tokens) do
      remove(:password_hash_digest)
    end
  end
end

# End of 20261021180000_bind_password_reset_tokens_to_password_hash.exs
