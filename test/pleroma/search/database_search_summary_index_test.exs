# Project: Unfathomably backend search
# File: database_search_summary_index_test.exs
# Purpose: Protect summary-only status search and its supporting PostgreSQL index.
# Responsibilities:
#   - verify the partial summary GIN index is installed
#   - verify English database search still matches summary text
# This file intentionally does not contain:
#   - query planner benchmarks against production-sized data

defmodule Pleroma.Search.DatabaseSearchSummaryIndexTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Search.DatabaseSearch

  test "the summary GIN index is installed" do
    assert %{rows: [[index_definition]]} =
             Repo.query!("""
             SELECT indexdef
             FROM pg_indexes
             WHERE schemaname = current_schema()
               AND indexname = 'objects_summary_fts'
             """)

    assert index_definition =~ "USING gin"
    assert index_definition =~ "summary"
  end

  test "default-English database search finds summary-only terms" do
    Repo.query!("SET LOCAL default_text_search_config = 'english'")

    author = insert(:user)

    note =
      insert(:note,
        user: author,
        data: %{
          "content" => "body text without the lookup phrase",
          "summary" => "distinctive summary lookup token"
        }
      )

    activity = insert(:note_activity, user: author, note: note, local: true)

    results = DatabaseSearch.search(nil, "distinctive summary lookup token", limit: 40)

    assert Enum.any?(results, &(&1.id == activity.id))
  end
end

# end of database_search_summary_index_test.exs
