# Project: Unfathomably backend search
# File: indexed_content_search_test.exs
# Purpose: Preserve result order and caller settings during indexed content search.
# Uses the disposable database and does not need a production RUM extension.

defmodule Pleroma.Search.IndexedContentSearchTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Search.DatabaseSearch
  alias Pleroma.Web.CommonAPI

  test "uses the English index probe without changing rank or caller settings" do
    user = insert(:user)

    {:ok, older} = CommonAPI.post(user, %{status: "violet comet violet comet violet comet"})
    {:ok, recent} = CommonAPI.post(user, %{status: "violet comet"})

    CommonAPI.post(user, %{status: "ordinary body", spoiler_text: "violet comet"})
    CommonAPI.post(user, %{status: "violet comet violet comet", visibility: "private"})

    clear_config([:database, :rum_enabled], false)
    query = ~s(content: "violet comet")
    baseline = DatabaseSearch.search(user, query, limit: 2)
    assert Enum.map(baseline, & &1.id) == [older.id, recent.id]

    clear_config([:database, :rum_enabled], true)

    assert {:ok, :checked} =
             Repo.transact(fn ->
               Repo.query!("""
               SELECT set_config('enable_hashjoin', 'on', true),
                      set_config('enable_mergejoin', 'on', true),
                      set_config('gin_fuzzy_search_limit', '42', true),
                      set_config('statement_timeout', '800ms', true)
               """)

               page = DatabaseSearch.search(user, query, limit: 2)
               assert Enum.map(page, & &1.id) == Enum.map(baseline, & &1.id)

               assert %{rows: [["on", "on", "42", "800ms"]]} =
                        Repo.query!("""
                        SELECT current_setting('enable_hashjoin'), current_setting('enable_mergejoin'),
                               current_setting('gin_fuzzy_search_limit'), current_setting('statement_timeout')
                        """)

               {:ok, :checked}
             end)
  end
end

# end of indexed_content_search_test.exs
