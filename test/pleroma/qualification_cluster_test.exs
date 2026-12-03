# Project: Unfathomably qualification tests
# File: qualification_cluster_test.exs
# Purpose: Prove real two-node fixture behavior and expose its durability boundary.
# Responsibilities: Independent SQL, commit visibility, delivery and restart tests.
# Does not claim that best-effort callbacks are a durable application outbox.

defmodule Pleroma.QualificationClusterTest do
  use ExUnit.Case, async: false

  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationCluster.Gate
  alias Pleroma.QualificationCluster.Probe

  @moduletag :ha_qualification

  test "peers share the database but not connections or caches" do
    Cluster.with_cluster(fn cluster ->
      [[database_a, pid_a]] =
        Cluster.query(cluster, :a, "SELECT current_database(), pg_backend_pid()")

      [[database_b, pid_b]] =
        Cluster.query(cluster, :b, "SELECT current_database(), pg_backend_pid()")

      assert database_a == database_b
      refute pid_a == pid_b
      refute Cluster.peer(cluster, :a).node == Cluster.peer(cluster, :b).node

      assert {:ok, true} =
               Cluster.call(cluster, :a, Cachex, :put, [:user_cache, :fixture_key, :from_a])

      assert {:ok, nil} = Cluster.call(cluster, :b, Cachex, :get, [:user_cache, :fixture_key])
    end)
  end

  test "another connection cannot see a parked uncommitted write" do
    Cluster.with_cluster(fn cluster ->
      gate = start_gate(cluster, :before_commit)
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])

      assert [] ==
               Cluster.query(
                 cluster,
                 :b,
                 "SELECT value FROM #{Cluster.state_sql(cluster)} WHERE key = $1",
                 ["case"]
               )

      assert :ok == Cluster.call(cluster, :a, Gate, :release, [gate, :commit])
      assert {:ok, :committed} == Cluster.call(cluster, :a, Gate, :await, [gate, :finished])

      assert [["new"]] ==
               Cluster.query(
                 cluster,
                 :b,
                 "SELECT value FROM #{Cluster.state_sql(cluster)} WHERE key = $1",
                 ["case"]
               )
    end)
  end

  test "a controlled rollback leaves no committed row or cache effect" do
    Cluster.with_cluster(fn cluster ->
      gate = start_gate(cluster, :before_commit)
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
      assert :ok == Cluster.call(cluster, :a, Gate, :release, [gate, :rollback])

      assert {:error, :controlled_rollback} ==
               Cluster.call(cluster, :a, Gate, :await, [gate, :finished])

      assert [] == Cluster.query(cluster, :b, "SELECT value FROM #{Cluster.state_sql(cluster)}")

      assert {:ok, nil} ==
               Cluster.call(cluster, :a, Cachex, :get, [
                 :following_cache,
                 {Cluster.state_sql(cluster), "case"}
               ])
    end)
  end

  test "SQL is committed before the post-commit callback is released" do
    Cluster.with_cluster(fn cluster ->
      gate = start_gate(cluster, :after_commit)
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])

      assert [["new"]] ==
               Cluster.query(cluster, :b, "SELECT value FROM #{Cluster.state_sql(cluster)}")

      assert {:ok, nil} ==
               Cluster.call(cluster, :a, Cachex, :get, [
                 :following_cache,
                 {Cluster.state_sql(cluster), "case"}
               ])

      assert :ok == Cluster.call(cluster, :a, Gate, :release, [gate, :commit])
      assert {:ok, :committed} == Cluster.call(cluster, :a, Gate, :await, [gate, :finished])

      assert {:ok, "new"} ==
               Cluster.call(cluster, :a, Cachex, :get, [
                 :following_cache,
                 {Cluster.state_sql(cluster), "case"}
               ])
    end)
  end

  test "node loss preserves SQL but cannot make a transient callback durable" do
    Cluster.with_cluster(fn cluster ->
      gate = start_gate(cluster, :after_commit)
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
      assert :ok == Cluster.crash(cluster, :a)

      assert [["new"]] ==
               Cluster.query(cluster, :b, "SELECT value FROM #{Cluster.state_sql(cluster)}")

      Cluster.restart(cluster, :a)

      assert {:ok, nil} ==
               Cluster.call(cluster, :a, Cachex, :get, [
                 :following_cache,
                 {Cluster.state_sql(cluster), "case"}
               ])

      assert [["new"]] ==
               Cluster.query(cluster, :a, "SELECT value FROM #{Cluster.state_sql(cluster)}")
    end)
  end

  test "Phoenix PubSub delivers across the real distribution connection" do
    Cluster.with_cluster(fn cluster ->
      assert_wire_delivery(cluster, "first")
    end)
  end

  test "a restarted peer reconnects and resumes cross-node delivery" do
    Cluster.with_cluster(fn cluster ->
      old = Cluster.peer(cluster, :a)
      assert :ok == Cluster.crash(cluster, :a)
      current = Cluster.restart(cluster, :a)
      assert current.node == old.node
      refute current.controller == old.controller
      assert_wire_delivery(cluster, "restarted")
    end)
  end

  test "callback failure still stops both peer controllers and removes the owned schema" do
    capture = self()

    assert_raise RuntimeError, "controlled fixture failure", fn ->
      Cluster.with_cluster(fn cluster ->
        send(
          capture,
          {:owned, cluster.schema, Cluster.peer(cluster, :a), Cluster.peer(cluster, :b)}
        )

        raise "controlled fixture failure"
      end)
    end

    assert_receive {:owned, schema, a, b}, 1000
    refute Process.alive?(a.controller)
    refute Process.alive?(b.controller)

    Cluster.committed(fn ->
      assert [] ==
               Cluster.query_rows("SELECT nspname FROM pg_namespace WHERE nspname = $1", [schema])
    end)
  end

  defp start_gate(cluster, phase) do
    {:ok, gate} =
      Cluster.call(cluster, :a, Gate, :start, [Cluster.state_sql(cluster), "case", "new", phase])

    gate
  end

  defp assert_wire_delivery(cluster, token) do
    topic = "qualification:" <> cluster.schema
    {:ok, probe} = Cluster.call(cluster, :b, Probe, :start, [topic])
    message = {:qualification, token, %{source: Cluster.peer(cluster, :a).node}}

    assert :ok ==
             Cluster.call(cluster, :a, Phoenix.PubSub, :broadcast, [
               Pleroma.PubSub,
               topic,
               message
             ])

    assert ^message = Cluster.call(cluster, :b, Probe, :await, [probe, token])
  end
end

# end of qualification_cluster_test.exs
