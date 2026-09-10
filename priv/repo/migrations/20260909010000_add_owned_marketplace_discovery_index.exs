# Project: Unfathomably
# File: 20260909010000_add_owned_marketplace_discovery_index.exs
# Purpose: Index owner-scoped marketplace discovery without excluding private ads.
# Covers the existing owner expression and newest-first listing order.
# Does not change listing visibility, ownership checks, or stored content.

defmodule Pleroma.Repo.Migrations.AddOwnedMarketplaceDiscoveryIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def change do
    # The public discovery indexes deliberately omit private objects. Reusing
    # those predicates for "My listings" would hide legitimate private ads.
    # Keep this index sparse by classifying the object, not by its visibility.
    create_if_not_exists(
      index(
        :objects,
        ["COALESCE(data->>'actor', data->>'attributedTo')", "id DESC"],
        name: :objects_owned_marketplace_recent_index,
        where: "unfathomably_native_family(data) = 'marketplace'",
        concurrently: true
      )
    )
  end
end

# end of 20260909010000_add_owned_marketplace_discovery_index.exs
