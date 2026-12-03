# Unfathomably atomic remote-fetch scheduling tests
# File: remote_fetch_batch_test.exs
# Purpose: Protect batch order, validation, durability and all-or-nothing writes.
# Owns isolated SQL fixtures; does not contact peers or execute queue workers.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteFetchBatchTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.Workers.RemoteFetcherWorker

  @first "https://remote.example/objects/batch-a"
  @second "https://remote.example/objects/batch-b"

  defp request(id), do: {"fetch_remote", %{"id" => id}}

  test "an empty batch succeeds without inserting jobs" do
    before = Repo.aggregate(Job, :count)
    assert {:ok, []} = RemoteFetcherWorker.enqueue_many([])
    assert Repo.aggregate(Job, :count) == before
  end

  test "returns jobs in input order independent of lock order" do
    assert {:ok, jobs} = RemoteFetcherWorker.enqueue_many([request(@second), request(@first)])
    assert Enum.map(jobs, & &1.args["id"]) == [@second, @first]
  end

  test "duplicate targets return the same stored job" do
    assert {:ok, [first, duplicate]} =
             RemoteFetcherWorker.enqueue_many([request(@first), request(@first)])

    assert is_integer(first.id)
    assert duplicate.id == first.id
    refute first.conflict?
    assert duplicate.conflict?
  end

  test "mode identity retains quote, ordinary and thread separation" do
    assert {:ok, [quote, ordinary, false_flag, null_flag, thread]} =
             RemoteFetcherWorker.enqueue_many([
               {"fetch_quote", %{"id" => @first}},
               request(@first),
               {"fetch_remote", %{id: @first, thread: false}},
               {"fetch_remote", %{id: @first, thread: nil}},
               {"fetch_remote", %{id: @first, thread: true}}
             ])

    assert ordinary.id == false_flag.id
    assert ordinary.id == null_flag.id
    assert length(Enum.uniq([quote.id, ordinary.id, thread.id])) == 3
  end

  test "preserves delay, priority and configured retry precedence" do
    clear_config([:workers, :retries, :remote_fetcher], 5)

    assert {:ok, [first, second]} =
             RemoteFetcherWorker.enqueue_many([
               {"fetch_remote", %{id: @first}, schedule_in: 40, priority: 2, max_attempts: 7},
               request(@second)
             ])

    assert DateTime.diff(first.scheduled_at, DateTime.utc_now(), :second) >= 39
    assert first.priority == 2
    # WorkerHelper appends operator retry settings after caller options; Oban
    # keeps that existing precedence when both specify max_attempts.
    assert first.max_attempts == 5
    assert second.max_attempts == 5
  end

  for {label, invalid} <- [
        {"invalid tuple", :invalid},
        {"unknown operation", {"other", %{"id" => @second}}},
        {"missing target", {"fetch_remote", %{}}},
        {"ambiguous aliases", {"fetch_remote", %{"id" => @second, id: @first}}},
        {"invalid options", {"fetch_remote", %{"id" => @second}, [1]}},
        {"invalid changeset", {"fetch_remote", %{"id" => @second}, max_attempts: 0}}
      ] do
    test "validates the entire batch before inserting: #{label}" do
      before = Repo.aggregate(Job, :count)

      assert {:error, _reason} =
               RemoteFetcherWorker.enqueue_many([request(@first), unquote(Macro.escape(invalid))])

      assert Repo.aggregate(Job, :count) == before
    end
  end

  test "rejects non-list batches" do
    assert {:error, :invalid_fetch_request} = RemoteFetcherWorker.enqueue_many(%{})
  end

  test "a later insert failure rolls back earlier jobs" do
    before = Repo.aggregate(Job, :count)

    with_mock Oban, [:passthrough],
      insert: fn changeset ->
        if Ecto.Changeset.get_field(changeset, :args)["id"] == @second,
          do: {:error, :fixture_insert_failed},
          else: :meck.passthrough([changeset])
      end do
      assert {:error, :fixture_insert_failed} =
               RemoteFetcherWorker.enqueue_many([request(@first), request(@second)])
    end

    assert Repo.aggregate(Job, :count) == before
  end

  test "an unsaved engine conflict is retryable, not durable success" do
    before = Repo.aggregate(Job, :count)

    with_mock Oban, [:passthrough],
      insert: fn changeset ->
        if Ecto.Changeset.get_field(changeset, :args)["id"] == @second,
          do: {:ok, %Job{conflict?: true}},
          else: :meck.passthrough([changeset])
      end do
      assert {:error, :enqueue_busy} =
               RemoteFetcherWorker.enqueue_many([request(@first), request(@second)])
    end

    assert Repo.aggregate(Job, :count) == before
  end
end

# end of remote_fetch_batch_test.exs
