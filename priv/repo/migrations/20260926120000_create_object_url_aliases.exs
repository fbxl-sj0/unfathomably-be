# Unfathomably native object URL aliases
# ---------------------------------------
# File: 20260926120000_create_object_url_aliases.exs
# Purpose: Persist verified human-URL to ActivityPub-object bindings.
# Responsibilities: Provide a unique URL key and a canonical object lookup.
# This file intentionally does not migrate or rewrite existing object data.

defmodule Pleroma.Repo.Migrations.CreateObjectUrlAliases do
  use Ecto.Migration

  def change do
    create table(:object_url_aliases) do
      add(:url, :text, null: false)
      add(:object_ap_id, :text, null: false)
      add(:verified_at, :utc_datetime_usec, null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:object_url_aliases, [:url]))
    create(index(:object_url_aliases, [:object_ap_id]))
    create(index(:object_url_aliases, [:verified_at]))
  end
end

# end of 20260926120000_create_object_url_aliases.exs
