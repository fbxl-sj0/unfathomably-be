# Unfathomably remote-object scheduling tests
# File: remote_fetch_scheduler_test.exs
# Purpose: Protect recovery, pending-job reuse and fetch-mode identity boundaries.
# Owns private database fixtures, not peer requests or production mutations.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteFetchSchedulerTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.Workers.RemoteFetcherWorker
  alias Pleroma.Workers.RemoteFetchScheduler

  @target "https://remote.example/objects/scheduler-regression"

  setup do
    clear_config([RemoteFetchScheduler, :terminal_cooldown_seconds], 60)
    :ok
  end

  defp historical_job(state, age, extra \\ %{}, timestamp_age \\ nil) do
    inserted = DateTime.add(DateTime.utc_now(), -age, :second)
    finished = DateTime.add(DateTime.utc_now(), -(timestamp_age || age), :second)
    args = Map.merge(%{"op" => "fetch_remote", "id" => @target}, extra)

    timestamps = %{
      state: state,
      inserted_at: inserted,
      scheduled_at: inserted,
      attempted_at: inserted,
      completed_at: if(state == "completed", do: finished),
      cancelled_at: if(state == "cancelled", do: finished),
      discarded_at: if(state == "discarded", do: finished)
    }

    args
    |> RemoteFetcherWorker.new(unique: false)
    |> Ecto.Changeset.change(timestamps)
    |> Repo.insert!()
  end

  for state <- ~w[available scheduled executing retryable suspended] do
    test "reuses old #{state} work beyond the terminal cooldown" do
      original = historical_job(unquote(state), 600)
      assert {:ok, duplicate} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
      assert duplicate.id == original.id
      assert duplicate.conflict?
    end
  end

  for state <- ~w[completed cancelled discarded] do
    test "reuses recently #{state} work without a retry burst" do
      original = historical_job(unquote(state), 10)
      assert {:ok, duplicate} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
      assert duplicate.id == original.id
      assert duplicate.conflict?
    end

    test "permits recovery after an old #{state} job without deleting history" do
      original = historical_job(unquote(state), 600)
      assert {:ok, recovered} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
      refute recovered.id == original.id
      refute recovered.conflict?
      assert Repo.get!(Job, original.id).state == unquote(state)
    end

    test "uses the #{state} outcome time rather than an old insertion time" do
      original = historical_job(unquote(state), 600, %{}, 10)
      assert {:ok, duplicate} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
      assert duplicate.id == original.id
      assert duplicate.conflict?
    end
  end

  test "absent flags and explicit false or null mean the same ordinary fetch" do
    original = historical_job("available", 600)

    for thread <- [false, nil] do
      assert {:ok, duplicate} =
               RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target, "thread" => thread})

      assert duplicate.id == original.id
      assert duplicate.conflict?
    end
  end

  test "a legacy JSON string is not a boolean thread request" do
    ordinary = historical_job("available", 600, %{"thread" => "true"})

    assert {:ok, threaded} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target, "thread" => true})

    refute threaded.id == ordinary.id
  end

  test "quote, ordinary and thread modes have separate identities" do
    assert {:ok, ordinary} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
    assert {:ok, quote} = RemoteFetcherWorker.enqueue("fetch_quote", %{"id" => @target})

    assert {:ok, thread} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target, "thread" => true})

    assert [ordinary.id, quote.id, thread.id] |> Enum.uniq() |> length() == 3
  end

  test "discovery source and depth do not multiply pending requests" do
    assert {:ok, first} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{
               "id" => @target,
               "depth" => 1,
               "source" => "fedibuzz"
             })

    assert {:ok, second} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{
               "id" => @target,
               "depth" => 3,
               "source" => "follow_outbox"
             })

    assert second.id == first.id
  end

  test "preserves scheduling delay and retry configuration" do
    clear_config([:workers, :retries, :remote_fetcher], 5)

    assert {:ok, job} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target}, schedule_in: 120)

    assert job.max_attempts == 5
    assert DateTime.diff(job.scheduled_at, DateTime.utc_now(), :second) >= 119
  end

  test "supports the existing atom operation spelling" do
    assert {:ok, job} = RemoteFetcherWorker.enqueue(:fetch_remote, %{"id" => @target})
    assert job.args["op"] == "fetch_remote"
  end

  test "preserves existing atom-keyed caller arguments" do
    assert {:ok, job} =
             RemoteFetcherWorker.enqueue(:fetch_remote, %{
               id: @target,
               depth: 2,
               thread: true,
               source: "follow_outbox"
             })

    assert job.args == %{
             "op" => "fetch_remote",
             "id" => @target,
             "depth" => 2,
             "thread" => true,
             "source" => "follow_outbox"
           }
  end

  test "normalizes mixed nonconflicting argument keys" do
    assert {:ok, job} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target, depth: 2})

    assert job.args["id"] == @target
    assert job.args["depth"] == 2
  end

  for value <- [0, -1, nil, "60"] do
    test "invalid cooldown #{inspect(value)} falls back to the bounded default" do
      clear_config([RemoteFetchScheduler, :terminal_cooldown_seconds], unquote(value))
      original = historical_job("cancelled", 100)
      assert {:ok, duplicate} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
      assert duplicate.id == original.id
    end
  end

  test "caps an excessively large configured terminal cooldown" do
    clear_config([RemoteFetchScheduler, :terminal_cooldown_seconds], 864_000)
    original = historical_job("cancelled", 86_401)
    assert {:ok, recovered} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})
    refute recovered.id == original.id
  end

  test "different targets do not conflict" do
    assert {:ok, first} = RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target})

    assert {:ok, second} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target <> "-other"})

    refute first.id == second.id
  end

  for {label, operation, parameters, options} <- [
        {"missing id", "fetch_remote", %{}, []},
        {"empty id", "fetch_remote", %{"id" => ""}, []},
        {"numeric id", "fetch_remote", %{"id" => 1}, []},
        {"bad UTF8", "fetch_remote", %{"id" => <<255>>}, []},
        {"oversized id", "fetch_remote", %{"id" => String.duplicate("x", 16_385)}, []},
        {"unknown operation", "other", %{"id" => @target}, []},
        {"string thread", "fetch_remote", %{"id" => @target, "thread" => "true"}, []},
        {"conflicting argument aliases", "fetch_remote",
         %{"id" => @target, id: @target <> "-other"}, []},
        {"unsupported argument key", "fetch_remote", %{"id" => @target, 1 => "other"}, []},
        {"non-keyword options", "fetch_remote", %{"id" => @target}, [1]}
      ] do
    test "rejects #{label} before inserting work" do
      before = Repo.aggregate(Job, :count)

      assert {:error, :invalid_fetch_request} =
               RemoteFetcherWorker.enqueue(
                 unquote(operation),
                 unquote(Macro.escape(parameters)),
                 unquote(options)
               )

      assert Repo.aggregate(Job, :count) == before
    end
  end

  test "keeps incomplete uniqueness despite unsafe caller overrides" do
    assert {:ok, first} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target}, unique: false)

    assert {:ok, duplicate} =
             RemoteFetcherWorker.enqueue("fetch_remote", %{"id" => @target}, unique: false)

    assert duplicate.id == first.id
    assert duplicate.conflict?
    assert Repo.aggregate(from(job in Job, where: job.id == ^first.id), :count) == 1
  end
end

# end of remote_fetch_scheduler_test.exs
