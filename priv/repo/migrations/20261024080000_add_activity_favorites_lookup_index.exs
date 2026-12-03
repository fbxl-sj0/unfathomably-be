# Project: Unfathomably BE
# File: 20261024080000_add_activity_favorites_lookup_index.exs
# Purpose: Speed up favorite-date ordering and pagination.
# Responsibilities: Index the actor, object and ID of Like activities.
# This migration intentionally does not rewrite or delete activity data.

defmodule Pleroma.Repo.Migrations.AddActivityFavoritesLookupIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def change do
    create_if_not_exists(
      index(:activities, [:actor, "associated_object_id(data)", "id DESC"],
        name: :activities_favorites_lookup_index,
        where: "data->>'type' = 'Like'",
        concurrently: true
      )
    )
  end
end

# end of 20261024080000_add_activity_favorites_lookup_index.exs
