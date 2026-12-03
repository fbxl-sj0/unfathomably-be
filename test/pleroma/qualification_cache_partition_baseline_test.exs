# Project: Unfathomably cache-coherence investigation
# File: qualification_cache_partition_baseline_test.exs
# Purpose: Regress the previously reproduced missed-eviction defect on two private VMs.
# Responsibilities: Compare a warmed native profile with the committed SQL row.
# Covers rejoin and cache-process recovery, not a durable publication outbox.

defmodule Pleroma.QualificationCachePartitionBaselineTest do
  use ExUnit.Case, async: false

  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.User

  @moduletag :ha_qualification

  test "rejoin recovery retires a warmed profile after a missed commit" do
    Cluster.with_cluster(fn cluster ->
      %{source: user} = Cluster.users(cluster, [:source])
      assert :ok = Cluster.enable_cache_recovery(cluster)
      assert Cluster.call(cluster, :b, User, :get_cached_by_id, [user.id]).name == user.name
      current_name = user.name <> " current"

      Cluster.with_partition(cluster, fn ->
        assert {:ok, _} =
                 Cluster.call(cluster, :a, User, :update_and_set_cache, [
                   Ecto.Changeset.change(user, name: current_name)
                 ])

        assert [[^current_name]] =
                 Cluster.query(cluster, :b, "SELECT name FROM users WHERE ap_id=$1", [user.ap_id])
      end)

      assert Cluster.peer(cluster, :a).node in Cluster.call(cluster, :b, Node, :list, [])

      assert wait_until(fn ->
               Cluster.call(cluster, :b, User, :get_cached_by_id, [user.id]).name == current_name
             end)

      assert [[^current_name]] =
               Cluster.query(cluster, :b, "SELECT name FROM users WHERE ap_id=$1", [user.ap_id])
    end)
  end

  test "rejoin clear waits for a parked native cache reader before admitting fresh state" do
    Cluster.with_cluster(fn cluster ->
      %{source: user} = Cluster.users(cluster, [:source])
      assert :ok = Cluster.enable_cache_recovery(cluster)
      assert Cluster.call(cluster, :b, User, :get_cached_by_id, [user.id]).name == user.name

      {:ok, gate} =
        Cluster.call(cluster, :b, Gate, :start, [
          {User, :get_cached_by_id, [user.id]},
          [transaction: false, lock: {:user_cache, user.id}]
        ])

      assert :parked == Cluster.call(cluster, :b, Gate, :await, [gate, :parked])
      current_name = user.name <> " after parked reader"

      Cluster.with_partition(cluster, fn ->
        assert {:ok, _} =
                 Cluster.call(cluster, :a, User, :update_and_set_cache, [
                   Ecto.Changeset.change(user, name: current_name)
                 ])
      end)

      assert wait_until(fn ->
               not Cluster.call(cluster, :b, Pleroma.CacheRecovery, :ready?, [])
             end)

      assert :ok == Cluster.call(cluster, :b, Gate, :release, [gate, :commit])
      assert {:ok, %User{}} = Cluster.call(cluster, :b, Gate, :await, [gate, :finished])

      assert wait_until(fn ->
               Cluster.call(cluster, :b, Pleroma.CacheRecovery, :ready?, []) and
                 Cluster.call(cluster, :b, User, :get_cached_by_id, [user.id]).name ==
                   current_name
             end)
    end)
  end

  test "a connected VM without a cache supervisor has no old projections to evict" do
    Cluster.with_cluster(fn cluster ->
      peer = Cluster.peer(cluster, :b).node
      id = "https://cache-fixture.test/objects/restart"
      key = "object:" <> id
      recovery = Pleroma.CacheRecovery
      replication = Pleroma.CacheReplication

      supervisor =
        Cluster.call(cluster, :b, :ets, :info, [:pleroma_cache_recovery_leases, :owner])

      assert {:ok, true} = Cluster.call(cluster, :b, Cachex, :put, [:object_cache, key, :old])
      assert :ok = Cluster.call(cluster, :b, Supervisor, :terminate_child, [supervisor, recovery])

      assert {:error, :cache_peer_eviction_failed} =
               Cluster.call(cluster, :a, replication, :evict_object, [id])

      assert {:ok, :old} = Cluster.call(cluster, :b, Cachex, :get, [:object_cache, key])

      assert {:ok, _} =
               Cluster.call(cluster, :b, Supervisor, :restart_child, [supervisor, recovery])

      assert Cluster.call(cluster, :b, recovery, :ready?, [])
      assert {:ok, nil} = Cluster.call(cluster, :b, Cachex, :get, [:object_cache, key])

      assert :ok = Cluster.call(cluster, :b, Supervisor, :stop, [supervisor])
      assert peer in Cluster.call(cluster, :a, Node, :list, [])
      assert :ok = Cluster.call(cluster, :a, replication, :evict_object, [id])
    end)
  end

  test "a real cache-process outage retries while both private peers remain connected" do
    Cluster.with_cluster(fn cluster ->
      key = "cache-process-retry:" <> Ecto.UUID.generate()
      b = Cluster.peer(cluster, :b).node

      supervisor =
        Cluster.call(cluster, :b, :ets, :info, [:pleroma_cache_recovery_leases, :owner])

      assert Cluster.call(cluster, :b, Process, :whereis, [Pleroma.ClusterConnector]) == nil
      assert {:ok, true} = Cluster.call(cluster, :b, Cachex, :put, [:object_cache, key, :stale])

      assert :ok =
               Cluster.call(cluster, :b, Supervisor, :terminate_child, [supervisor, :user_cache])

      assert {:error, _reason} = Cluster.call(cluster, :b, Pleroma.CacheRecovery, :recover, [])
      refute Cluster.call(cluster, :b, Pleroma.CacheRecovery, :ready?, [])
      assert {:ok, :stale} = Cluster.call(cluster, :b, Cachex, :get, [:object_cache, key])

      assert {:ok, _cache} =
               Cluster.call(cluster, :b, Supervisor, :restart_child, [supervisor, :user_cache])

      # No connector, reconnect, or second explicit recovery call owns this retry.
      assert wait_until(fn ->
               Cluster.call(cluster, :b, Pleroma.CacheRecovery, :ready?, [])
             end)

      assert {:ok, nil} = Cluster.call(cluster, :b, Cachex, :get, [:object_cache, key])
      assert b in Cluster.call(cluster, :a, Node, :list, [])
    end)
  end

  defp wait_until(callback, remaining \\ 200)
  defp wait_until(_callback, 0), do: false

  defp wait_until(callback, remaining) do
    if callback.() do
      true
    else
      Process.sleep(10)
      wait_until(callback, remaining - 1)
    end
  end
end

# end of qualification_cache_partition_baseline_test.exs
