# Pleroma: A lightweight social networking server
# File: test/mix/tasks/pleroma/search/meilisearch_test.exs
# Purpose: Cover Meilisearch rebuild task receipts without starting a server.
# This file intentionally does not exercise network indexing or task completion.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Mix.Tasks.Pleroma.Search.MeilisearchTest do
  use ExUnit.Case, async: true

  alias Mix.Tasks.Pleroma.Search.Meilisearch

  test "accepts current enqueued task receipts" do
    assert :ok =
             Meilisearch.ensure_index_batch_queued!({
               :ok,
               %{"status" => "enqueued", "taskUid" => 0}
             })
  end

  test "accepts legacy enqueued task receipts" do
    assert :ok =
             Meilisearch.ensure_index_batch_queued!({
               :ok,
               %{"status" => "enqueued", "uid" => 17}
             })

    assert :ok = Meilisearch.ensure_index_batch_queued!({:ok, %{"uid" => 17}})
  end

  test "rejects failed, malformed, and transport-error receipts" do
    for result <- [
          {:ok, %{"status" => "failed", "taskUid" => 1}},
          {:ok, %{"status" => "failed", "uid" => 1}},
          {:ok, %{"status" => "enqueued"}},
          {:ok, %{"status" => "enqueued", "taskUid" => "1"}},
          {:error, :timeout}
        ] do
      assert_raise RuntimeError, ~r/Meilisearch did not enqueue an index batch/, fn ->
        Meilisearch.ensure_index_batch_queued!(result)
      end
    end
  end
end

# end of test/mix/tasks/pleroma/search/meilisearch_test.exs
