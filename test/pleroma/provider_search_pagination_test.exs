# Unfathomably provider-assisted search pagination
# File: provider_search_pagination_test.exs
# Purpose: exercise ranking continuity across actual SQL account pages.
# Provider discovery is mocked; no external relay or production account is used.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.ProviderSearchPaginationTest do
  use Pleroma.DataCase

  alias Pleroma.FASP.AccountSearch
  alias Pleroma.Nostr.Search, as: NostrSearch
  alias Pleroma.User

  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  for provider <- [:fasp, :nostr] do
    @tag provider: provider
    test "#{provider} ranking visits each matching account exactly once", %{provider: provider} do
      viewer = insert(:user)

      accounts =
        for _index <- 1..4 do
          insert(:user, name: "Provider Pagination Fixture")
        end

      # Promote the oldest account so the provider order differs from the
      # ordinary descending-ID tie-breaker. This exposes skipped/duplicate
      # rows when the next offset is applied to a different ranking.
      promoted = hd(accounts)
      fasp_ids = if provider == :fasp, do: [promoted.id], else: []
      nostr_ids = if provider == :nostr, do: [promoted.id], else: []

      with_mocks [
        {AccountSearch, [:passthrough], [user_ids: fn _query, _limit -> fasp_ids end]},
        {NostrSearch, [:passthrough], [profile_user_ids: fn _query, _limit -> nostr_ids end]}
      ] do
        opts = [for_user: viewer, limit: 2]
        first = User.search("Provider Pagination Fixture", opts)
        second = User.search("Provider Pagination Fixture", Keyword.put(opts, :offset, 2))
        ids = Enum.map(first ++ second, & &1.id)

        assert Enum.map(first, & &1.id) |> Enum.member?(promoted.id)
        assert length(Enum.uniq(ids)) == 4
        assert Enum.sort(ids) == Enum.sort(Enum.map(accounts, & &1.id))
      end
    end
  end
end

# end of provider_search_pagination_test.exs
