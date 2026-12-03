# Project: Unfathomably committed privacy repair
# File: qualification_cache_privacy_repair_test.exs
# Purpose: Exercise durable cache repair on independent private application VMs.
# Responsibilities: Real Oban execution, partitions, restart and in-flight work.
# Does not modify production nodes, cookies, accounts or protocol deliveries.

defmodule Pleroma.QualificationCachePrivacyRepairTest do
  use ExUnit.Case, async: false

  alias Pleroma.CacheRecovery
  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster

  @moduletag :ha_qualification
  @worker "Pleroma.Workers.CachePrivacyRepairWorker"

  defp with_cluster(operation) do
    Cluster.with_cluster(
      fn cluster ->
        Agent.update(cluster.owner, &Map.put(&1, :privacy_repair_jobs, []))

        for side <- [:a, :b] do
          assert :ok =
                   Cluster.call(cluster, side, Application, :put_env, [
                     :pleroma,
                     Pleroma.HighAvailability,
                     [enabled: true, expected_nodes: 2]
                   ])
        end

        assert [[0]] =
                 Cluster.query(cluster, :a, "SELECT count(*) FROM oban_jobs WHERE queue = $1", [
                   "cache_repair"
                 ])

        try do
          operation.(cluster)
        after
          ids = Agent.get(cluster.owner, & &1.privacy_repair_jobs)

          if ids != [] do
            Cluster.query(
              cluster,
              :a,
              "DELETE FROM oban_jobs WHERE id = ANY($1::bigint[]) AND worker = $2",
              [ids, @worker]
            )
          end
        end
      end,
      jobs: true
    )
  end

  defp enqueue(cluster, side) do
    expression =
      "Pleroma.Repo.transaction(fn -> " <>
        "{:ok, job} = Pleroma.CachePrivacyRepair.enqueue(); job.id end)"

    assert {{:ok, id}, []} = Cluster.call(cluster, side, Code, :eval_string, [expression])

    Agent.update(cluster.owner, fn state ->
      Map.update!(state, :privacy_repair_jobs, &Enum.uniq([id | &1]))
    end)

    id
  end

  defp state(cluster, id) do
    [[state]] = Cluster.query(cluster, :a, "SELECT state FROM oban_jobs WHERE id = $1", [id])
    state
  end

  defp drain(cluster, side) do
    result =
      Cluster.call(cluster, side, Oban, :drain_queue, [
        [queue: :cache_repair, with_limit: 1, with_recursion: false, with_safety: false]
      ])

    assert Enum.all?([:failure, :discard, :cancelled], &(Map.get(result, &1, 0) == 0))
    result
  end

  defp warm(cluster, side, key) do
    assert {:ok, true} = Cluster.call(cluster, side, Cachex, :put, [:object_cache, key, :stale])
    assert {:ok, true} = Cluster.call(cluster, side, Cachex, :put, [:web_resp_cache, key, :stale])
  end

  defp assert_cleared(cluster, side, key) do
    assert {:ok, nil} = Cluster.call(cluster, side, Cachex, :get, [:object_cache, key])
    assert {:ok, nil} = Cluster.call(cluster, side, Cachex, :get, [:web_resp_cache, key])
  end

  defp await(predicate, deadline \\ nil) do
    deadline = deadline || System.monotonic_time(:millisecond) + 5_000

    cond do
      predicate.() ->
        true

      System.monotonic_time(:millisecond) >= deadline ->
        false

      true ->
        Process.sleep(10)
        await(predicate, deadline)
    end
  end

  test "a real repair job clears both connected nodes and completes" do
    with_cluster(fn cluster ->
      key = "privacy-connected:" <> Ecto.UUID.generate()
      warm(cluster, :a, key)
      warm(cluster, :b, key)
      id = enqueue(cluster, :a)

      assert %{success: 1, snoozed: 0} = drain(cluster, :a)
      assert state(cluster, id) == "completed"
      assert_cleared(cluster, :a, key)
      assert_cleared(cluster, :b, key)
    end)
  end

  test "a physical partition retains the job until it can repair the rejoined peer" do
    with_cluster(fn cluster ->
      key = "privacy-partition:" <> Ecto.UUID.generate()
      warm(cluster, :a, key)
      warm(cluster, :b, key)
      id = enqueue(cluster, :a)

      Cluster.with_partition(cluster, fn ->
        assert %{success: 0, snoozed: 1} = drain(cluster, :a)
        assert state(cluster, id) == "scheduled"
        assert_cleared(cluster, :a, key)
        assert {:ok, :stale} = Cluster.call(cluster, :b, Cachex, :get, [:object_cache, key])
      end)

      # No connector owns this fixture: the retained job must repair the peer.
      assert Cluster.call(cluster, :b, Process, :whereis, [Pleroma.ClusterConnector]) == nil
      assert :ok = Cluster.call(cluster, :a, Oban, :retry_job, [id])
      assert %{success: 1, snoozed: 0} = drain(cluster, :a)
      assert state(cluster, id) == "completed"
      assert_cleared(cluster, :b, key)
    end)
  end

  test "peer death leaves repair queued and a restarted peer is recovered" do
    with_cluster(fn cluster ->
      id = enqueue(cluster, :a)
      Cluster.crash(cluster, :b)

      assert %{success: 0, snoozed: 1} = drain(cluster, :a)
      assert state(cluster, id) == "scheduled"
      Cluster.restart(cluster, :b)

      assert :ok =
               Cluster.call(cluster, :b, Application, :put_env, [
                 :pleroma,
                 Pleroma.HighAvailability,
                 [enabled: true, expected_nodes: 2]
               ])

      key = "privacy-restart:" <> Ecto.UUID.generate()
      warm(cluster, :b, key)
      assert :ok = Cluster.call(cluster, :a, Oban, :retry_job, [id])
      assert %{success: 1, snoozed: 0} = drain(cluster, :a)
      assert state(cluster, id) == "completed"
      assert_cleared(cluster, :b, key)
    end)
  end

  test "a real cache-process outage snoozes rather than losing repair" do
    with_cluster(fn cluster ->
      key = "privacy-cache-process:" <> Ecto.UUID.generate()
      warm(cluster, :b, key)
      id = enqueue(cluster, :a)

      supervisor =
        Cluster.call(cluster, :b, :ets, :info, [:pleroma_cache_recovery_leases, :owner])

      assert :ok =
               Cluster.call(cluster, :b, Supervisor, :terminate_child, [supervisor, :user_cache])

      assert %{success: 0, snoozed: 1} = drain(cluster, :a)
      assert state(cluster, id) == "scheduled"

      assert {:ok, _cache} =
               Cluster.call(cluster, :b, Supervisor, :restart_child, [supervisor, :user_cache])

      assert await(fn -> Cluster.call(cluster, :b, CacheRecovery, :ready?, []) end)
      assert :ok = Cluster.call(cluster, :a, Oban, :retry_job, [id])
      assert %{success: 1, snoozed: 0} = drain(cluster, :a)
      assert state(cluster, id) == "completed"
      assert_cleared(cluster, :b, key)
    end)
  end

  test "a mutation during actual execution retains a second committed job" do
    with_cluster(fn cluster ->
      key = "privacy-executing:" <> Ecto.UUID.generate()
      first = enqueue(cluster, :a)

      assert {:ok, gate} =
               Cluster.call(cluster, :b, Gate, :start, [
                 {Cachex, :put, [:object_cache, key, :stale]},
                 [transaction: false, lock: {:object_cache, key}]
               ])

      assert :parked = Cluster.call(cluster, :b, Gate, :await, [gate, :parked])
      task = Task.async(fn -> drain(cluster, :a) end)

      try do
        assert await(fn -> state(cluster, first) == "executing" end)
        assert await(fn -> not Cluster.call(cluster, :b, CacheRecovery, :ready?, []) end)
        second = enqueue(cluster, :b)
        refute second == first
        assert state(cluster, second) == "available"
        assert :ok = Cluster.call(cluster, :b, Gate, :release, [gate, :commit])
        assert %{success: 1, snoozed: 0} = Task.await(task, 10_000)
        assert state(cluster, first) == "completed"
        assert %{success: 1, snoozed: 0} = drain(cluster, :b)
        assert state(cluster, second) == "completed"
        assert_cleared(cluster, :b, key)
      after
        Task.shutdown(task, :brutal_kill)
      end
    end)
  end
end

# end of qualification_cache_privacy_repair_test.exs
