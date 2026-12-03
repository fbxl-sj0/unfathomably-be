# Unfathomably durable fetch-plan tests
# File: remote_fetch_plan_worker_test.exs
# Purpose: Protect commit/rollback boundaries, handoff, retries and absolute time.
# Owns private queue fixtures; never executes remote fetch jobs or posts publicly.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteFetchPlanWorkerTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Mock

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.Workers.RemoteFetcherWorker
  alias Pleroma.Workers.RemoteFetchPlanWorker

  @target "https://remote.example/objects/durable-plan"

  defp committed_plan(options \\ []) do
    {:ok, {:ok, plan}} =
      Repo.transaction(fn ->
        RemoteFetcherWorker.enqueue("fetch_remote", %{id: @target}, options)
      end)

    Repo.get!(Job, plan.id)
  end

  test "an outer transaction stores an intention rather than locking fetch targets" do
    plan = committed_plan()
    assert plan.worker == inspect(RemoteFetchPlanWorker)
    assert [%{"args" => %{"op" => "fetch_remote", "id" => @target}}] = plan.args["jobs"]
    assert all_enqueued(worker: RemoteFetcherWorker) == []
  end

  test "parent rollback removes its fetch intention" do
    before = Repo.aggregate(Job, :count)

    assert {:error, :fixture_abort} =
             Repo.transaction(fn ->
               assert {:ok, %Job{}} = RemoteFetcherWorker.enqueue("fetch_remote", %{id: @target})
               Repo.rollback(:fixture_abort)
             end)

    assert Repo.aggregate(Job, :count) == before
  end

  test "separate calls in one outer transaction remain durable without target locks" do
    assert {:ok, [first, second]} =
             Repo.transaction(fn ->
               {:ok, first} = RemoteFetcherWorker.enqueue("fetch_remote", %{id: @target})

               {:ok, second} =
                 RemoteFetcherWorker.enqueue("fetch_remote", %{id: @target <> "-other"})

               [first, second]
             end)

    assert is_integer(first.id)
    assert is_integer(second.id)
    refute first.id == second.id
    assert all_enqueued(worker: RemoteFetcherWorker) == []
  end

  test "committed intentions hand off to stored fetch jobs" do
    plan = committed_plan()
    assert :ok = RemoteFetchPlanWorker.perform(plan)

    assert [%Job{args: %{"op" => "fetch_remote", "id" => @target}}] =
             all_enqueued(worker: RemoteFetcherWorker)
  end

  test "handoff retains absolute schedule and priority" do
    deadline = DateTime.add(DateTime.utc_now(), 90, :second)
    plan = committed_plan(scheduled_at: deadline, priority: 2)
    assert :ok = RemoteFetchPlanWorker.perform(plan)
    assert [fetch] = all_enqueued(worker: RemoteFetcherWorker)
    assert DateTime.compare(fetch.scheduled_at, deadline) == :eq
    assert fetch.priority == 2
  end

  test "duplicate intentions coalesce actual work after commit" do
    first = committed_plan()
    second = committed_plan()
    refute first.id == second.id
    assert :ok = RemoteFetchPlanWorker.perform(first)
    assert :ok = RemoteFetchPlanWorker.perform(second)
    assert length(all_enqueued(worker: RemoteFetcherWorker)) == 1
  end

  test "a transient handoff failure preserves the plan for retry" do
    plan = committed_plan()

    with_mock Oban, [:passthrough], insert: fn _changeset -> {:error, :fixture_db_failure} end do
      assert {:error, :fixture_db_failure} = RemoteFetchPlanWorker.perform(plan)
    end

    assert Repo.get!(Job, plan.id)
    assert all_enqueued(worker: RemoteFetcherWorker) == []
    assert :ok = RemoteFetchPlanWorker.perform(plan)
  end

  test "a plan cannot recursively execute inside another transaction" do
    plan = committed_plan()

    assert {:ok, {:error, :nested_fetch_plan_transaction}} =
             Repo.transaction(fn -> RemoteFetchPlanWorker.perform(plan) end)

    assert all_enqueued(worker: RemoteFetcherWorker) == []
  end

  test "malformed persisted plans cancel instead of retrying indefinitely" do
    assert {:cancel, :bad_fetch_plan} = RemoteFetchPlanWorker.perform(%Job{args: %{}})

    assert {:cancel, :bad_fetch_plan} =
             RemoteFetchPlanWorker.perform(%Job{args: %{"jobs" => [nil]}})
  end
end

# end of remote_fetch_plan_worker_test.exs
