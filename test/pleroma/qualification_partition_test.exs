# Project: Unfathomably private HA qualification
# File: qualification_partition_test.exs
# Purpose: Prove reversible distribution isolation without killing either VM.
# Responsibilities: Private peer control, shared SQL and exception-safe rejoin.
# Does not mutate production cookies or claim cache coherence after a partition.

defmodule Pleroma.QualificationPartitionTest do
  use ExUnit.Case, async: false

  alias Pleroma.QualificationCluster, as: Cluster

  @moduletag :ha_qualification

  test "both VMs and SQL stay available while distribution cannot reconnect" do
    Cluster.with_cluster(fn cluster ->
      a = Cluster.peer(cluster, :a).node
      b = Cluster.peer(cluster, :b).node

      Cluster.with_partition(cluster, fn ->
        assert Cluster.call(cluster, :a, Node, :alive?, [])
        assert Cluster.call(cluster, :b, Node, :alive?, [])
        refute Cluster.call(cluster, :a, Node, :connect, [b]) == true
        refute Cluster.call(cluster, :b, Node, :connect, [a]) == true
        refute b in Cluster.call(cluster, :a, Node, :list, [])
        refute a in Cluster.call(cluster, :b, Node, :list, [])

        table = Cluster.state_sql(cluster)

        assert nil ==
                 Cluster.query(cluster, :a, "INSERT INTO #{table} VALUES ($1, $2)", [
                   "partition",
                   "committed"
                 ])

        assert [["committed"]] ==
                 Cluster.query(cluster, :b, "SELECT value FROM #{table} WHERE key=$1", [
                   "partition"
                 ])
      end)

      assert b in Cluster.call(cluster, :a, Node, :list, [])
      assert a in Cluster.call(cluster, :b, Node, :list, [])
    end)
  end

  test "a failed partition callback restores the original reciprocal link" do
    Cluster.with_cluster(fn cluster ->
      assert_raise RuntimeError, "owned partition failure", fn ->
        Cluster.with_partition(cluster, fn -> raise "owned partition failure" end)
      end

      assert Cluster.peer(cluster, :b).node in Cluster.call(cluster, :a, Node, :list, [])
      assert Cluster.peer(cluster, :a).node in Cluster.call(cluster, :b, Node, :list, [])
      assert [[1]] == Cluster.query(cluster, :a, "SELECT 1")
      assert [[1]] == Cluster.query(cluster, :b, "SELECT 1")
    end)
  end
end

# end of qualification_partition_test.exs
