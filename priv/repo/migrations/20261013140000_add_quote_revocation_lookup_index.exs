# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: 20261013140000_add_quote_revocation_lookup_index.exs
# Purpose: Index author-bound lookups for accepted quote-authorization stamps.
# Responsibilities: Concurrent creation and removal of the lookup index.
# This file does not revoke grants or schedule production migration execution.

defmodule Pleroma.Repo.Migrations.AddQuoteRevocationLookupIndex do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def up do
    # Every stamp-only Delete must prove a previously accepted grant. Index
    # negative lookups too, rather than scanning the ledger for unknown URIs.
    execute("""
    CREATE INDEX CONCURRENTLY IF NOT EXISTS quote_authorizations_revocation_lookup
    ON quote_authorizations (authorization_ap_id, quoted_actor)
    WHERE state = 'accepted'
    """)
  end

  def down do
    execute("DROP INDEX CONCURRENTLY IF EXISTS quote_authorizations_revocation_lookup")
  end
end

# end of 20261013140000_add_quote_revocation_lookup_index.exs
