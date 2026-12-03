# Project: Unfathomably application-level HA qualification
# File: qualification_application_test.exs
# Purpose: Exercise real account/follow/cache/stream operations on two VMs.
# Responsibilities: Commit, rollback, contention, targeted eviction and cleanup.
# Does not equate connected-peer success with partition/outbox/release readiness.

defmodule Pleroma.QualificationApplicationTest do
  use ExUnit.Case, async: false

  alias Pleroma.CacheReplication
  alias Pleroma.FollowingRelationship, as: Following
  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationships, as: Workflow
  alias Pleroma.QualificationSocketProbe, as: Socket
  alias Pleroma.QualificationStreamObserver, as: Observer
  alias Pleroma.User

  @moduletag :ha_qualification

  test "account fixtures are committed for both pools and deleted by owned IDs" do
    capture = self()

    assert_raise RuntimeError, "owned fixture failure", fn ->
      Cluster.with_cluster(fn cluster ->
        %{source: source} = Cluster.users(cluster, [:source])
        send(capture, {:owned_user, source.id})
        assert user(cluster, :a, source).id == source.id
        assert user(cluster, :b, source).id == source.id
        raise "owned fixture failure"
      end)
    end

    assert_receive {:owned_user, id}

    Cluster.committed(fn ->
      assert User.get_by_id(id) == nil
    end)
  end

  test "pending acceptance updates both nodes' warmed counters and following addresses" do
    with_application(fn cluster, users ->
      {:ok, _, _} =
        Cluster.call(cluster, :a, Following, :follow, [
          users.source,
          users.target,
          :follow_pending
        ])

      assert user(cluster, :b, users.source).following_count == 0
      assert user(cluster, :b, users.target).follower_count == 0
      refute users.target.follower_address in addresses(cluster, :b, users.source)

      {:ok, _, _} =
        Cluster.call(cluster, :a, Following, :update, [users.source, users.target, :follow_accept])

      assert user(cluster, :b, users.source).following_count == 1
      assert user(cluster, :b, users.target).follower_count == 1
      assert users.target.follower_address in addresses(cluster, :b, users.source)
    end)
  end

  test "transaction-local following does not publish dirty state into either cache" do
    with_application(fn cluster, users ->
      before = addresses(cluster, :b, users.source)
      gate = gate(cluster, :a, {Workflow, :follow_and_read, [users.source, users.target]})
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
      assert addresses(cluster, :b, users.source) == before
      assert user(cluster, :b, users.source).following_count == 0
      assert Cluster.call(cluster, :b, Following, :get, [users.source, users.target]) == nil
      result = release(cluster, :a, gate, :commit)
      assert {:ok, %{result: {:ok, _, _}, addresses: inside}} = result
      assert users.target.follower_address in inside
      assert users.target.follower_address in addresses(cluster, :b, users.source)
    end)
  end

  test "rollback keeps warm remote caches and sockets unchanged" do
    with_application(fn cluster, users ->
      before = addresses(cluster, :b, users.source)
      {:ok, probe} = Cluster.call(cluster, :b, Socket, :start, ["user:" <> users.source.id])
      gate = gate(cluster, :a, {Workflow, :follow_and_read, [users.source, users.target]})
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
      assert {:error, :controlled_rollback} == release(cluster, :a, gate, :rollback)
      assert addresses(cluster, :b, users.source) == before
      assert user(cluster, :b, users.source).following_count == 0
      assert Cluster.call(cluster, :b, Socket, :pending, [probe]) == []
    end)
  end

  test "committed relationship JSON reaches the other node after its cache eviction" do
    with_application(fn cluster, users ->
      assert user(cluster, :b, users.source).following_count == 0
      assert user(cluster, :b, users.target).follower_count == 0
      {:ok, probe} = Cluster.call(cluster, :b, Socket, :start, ["user:" <> users.source.id])
      {:ok, _, _} = Cluster.call(cluster, :a, Following, :follow, [users.source, users.target])
      payload = payload(Cluster.call(cluster, :b, Socket, :await, [probe]))
      assert payload["state"] == "follow_accept"
      assert payload["follower"]["following_count"] == 1
      assert payload["following"]["follower_count"] == 1
      assert user(cluster, :b, users.source).following_count == 1
      assert user(cluster, :b, users.target).follower_count == 1
    end)
  end

  test "one outer transaction publishes only its final unfollow state across nodes" do
    with_application(fn cluster, users ->
      {:ok, probe} = Cluster.call(cluster, :b, Socket, :start, ["user:" <> users.source.id])
      gate = gate(cluster, :a, {Workflow, :follow_and_unfollow, [users.source, users.target]})
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
      assert Cluster.call(cluster, :b, Socket, :pending, [probe]) == []
      assert {:ok, {:ok, _, _}} = release(cluster, :a, gate, :commit)
      payload = payload(Cluster.call(cluster, :b, Socket, :await, [probe]))
      assert payload["state"] == "unfollow"
      assert payload["follower"]["following_count"] == 0
      assert payload["following"]["follower_count"] == 0
      assert :ok == Cluster.call(cluster, :b, Observer, :await, [])
      assert Cluster.call(cluster, :b, Socket, :pending, [probe]) == []
    end)
  end

  test "a committed address refresh retires the other node's actor dependencies" do
    with_application(fn cluster, users ->
      follow(cluster, users)
      assert users.target.follower_address in addresses(cluster, :b, users.source)
      new_address = users.target.follower_address <> "/current"

      {:ok, _} =
        Cluster.call(cluster, :a, Workflow, :refresh_address, [users.target, new_address])

      current = addresses(cluster, :b, users.source)
      assert new_address in current
      refute users.target.follower_address in current
    end)
  end

  test "rolling back an address change preserves the peer's committed projection" do
    with_application(fn cluster, users ->
      follow(cluster, users)
      before = addresses(cluster, :b, users.source)

      gate =
        gate(
          cluster,
          :a,
          {Workflow, :refresh_address,
           [users.target, users.target.follower_address <> "/rollback"]}
        )

      assert :parked == Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
      assert addresses(cluster, :b, users.source) == before
      assert {:error, :controlled_rollback} == release(cluster, :a, gate, :rollback)
      assert addresses(cluster, :b, users.source) == before
    end)
  end

  test "physical target cleanup retires affected peer entries but preserves unrelated profiles" do
    with_application(fn cluster, users ->
      follow(cluster, users)
      assert users.target.follower_address in addresses(cluster, :b, users.source)
      unrelated = user(cluster, :b, users.other)
      :ok = Cluster.call(cluster, :a, Workflow, :physical_delete, [users.target])
      refute users.target.follower_address in addresses(cluster, :b, users.source)
      assert user(cluster, :b, users.target) == nil
      assert user(cluster, :b, users.other) == unrelated
    end)
  end

  test "cache retirement cannot release the native membership exclusion" do
    with_application(fn cluster, users ->
      follow(cluster, users)
      addresses(cluster, :a, users.source)
      key = {:relationship_target_cache, :membership}

      cleanup =
        gate(cluster, :a, {User, :invalidate_relationship_target_cache, [users.target.ap_id]},
          transaction: false,
          lock: key
        )

      assert :parked == Cluster.call(cluster, :a, Gate, :await, [cleanup, :parked])

      reader =
        gate(cluster, :a, {User, :following, [users.source]}, transaction: false, lock: key)

      worker = Cluster.call(cluster, :a, Gate, :worker, [reader])
      assert wait_until(fn -> blocked_on_cache_lock?(cluster, :a, worker) end)
      assert {:ok, :ok} == release(cluster, :a, cleanup, :commit)
      assert :parked == Cluster.call(cluster, :a, Gate, :await, [reader, :parked])
      assert {:ok, values} = release(cluster, :a, reader, :commit)
      assert users.target.follower_address in values
    end)
  end

  test "a pending claimant blocked on SQL cannot reject the winning acceptance" do
    with_application(fn cluster, users ->
      {:ok, _, _} =
        Cluster.call(cluster, :a, Following, :follow, [
          users.source,
          users.target,
          :follow_pending
        ])

      winner =
        gate(
          cluster,
          :a,
          {Workflow, :decide_pending, [users.source, users.target, :follow_accept]}
        )

      assert :parked == Cluster.call(cluster, :a, Gate, :await, [winner, :parked])

      loser =
        gate(
          cluster,
          :b,
          {Workflow, :decide_pending, [users.source, users.target, :follow_reject]}
        )

      assert wait_until(fn ->
               Cluster.query(
                 cluster,
                 :a,
                 "SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock' AND query LIKE '%following_relationships%'"
               ) == [[1]]
             end)

      assert {:ok, {:ok, _, _}} = release(cluster, :a, winner, :commit)
      assert :parked == Cluster.call(cluster, :b, Gate, :await, [loser, :parked])
      assert {:ok, :absent} == release(cluster, :b, loser, :commit)

      assert Cluster.call(cluster, :b, Following, :get, [users.source, users.target]).state ==
               :follow_accept
    end)
  end

  test "peer restart resumes native relationship streaming without a shared SQL sandbox" do
    with_application(fn cluster, users ->
      Cluster.crash(cluster, :b)
      Cluster.restart(cluster, :b)
      {:ok, probe} = Cluster.call(cluster, :b, Socket, :start, ["user:" <> users.source.id])
      {:ok, _, _} = Cluster.call(cluster, :a, Following, :follow, [users.source, users.target])

      assert payload(Cluster.call(cluster, :b, Socket, :await, [probe]))["state"] ==
               "follow_accept"
    end)
  end

  test "malformed cache identities are rejected before any peer operation" do
    assert {:error, :invalid_cache_identity} == CacheReplication.evict_user(%{})

    assert {:error, :invalid_cache_identity} ==
             CacheReplication.evict_user(%{id: "id", ap_id: "", nickname: nil})

    assert {:error, :invalid_cache_actor_id} == CacheReplication.evict_relationship_target(nil)

    assert {:error, :invalid_cache_actor_id} ==
             CacheReplication.evict_relationship_target(String.duplicate("x", 2_049))
  end

  test "the strict stream observer retains a real worker failure" do
    Cluster.with_cluster(
      fn cluster ->
        worker = Cluster.call(cluster, :a, :erlang, :spawn, [:timer, :sleep, [60_000]])
        assert :ok == Cluster.call(cluster, :a, GenServer, :call, [Observer, {:track, worker}])
        true = Cluster.call(cluster, :a, Process, :exit, [worker, :kill])

        assert {:error, [{:worker_down, :killed}]} ==
                 Cluster.call(cluster, :a, Observer, :await, [])
      end,
      streamer: true
    )
  end

  defp with_application(callback) do
    Cluster.with_cluster(
      fn cluster ->
        users = Cluster.users(cluster, [:source, :target, :other])
        callback.(cluster, users)
        assert :ok == Cluster.call(cluster, :a, Observer, :await, [])
        assert :ok == Cluster.call(cluster, :b, Observer, :await, [])
      end,
      streamer: true
    )
  end

  defp user(cluster, side, user),
    do: Cluster.call(cluster, side, User, :get_cached_by_id, [user.id])

  defp addresses(cluster, side, user), do: Cluster.call(cluster, side, User, :following, [user])

  defp follow(cluster, users),
    do: Cluster.call(cluster, :a, Following, :follow, [users.source, users.target])

  defp gate(cluster, side, operation, options \\ []) do
    {:ok, gate} = Cluster.call(cluster, side, Gate, :start, [operation, options])
    gate
  end

  defp release(cluster, side, gate, decision) do
    :ok = Cluster.call(cluster, side, Gate, :release, [gate, decision])
    Cluster.call(cluster, side, Gate, :await, [gate, :finished])
  end

  defp payload(json), do: json |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()

  defp blocked_on_cache_lock?(cluster, side, worker) do
    case Cluster.call(cluster, side, Process, :info, [worker, :current_stacktrace]) do
      {:current_stacktrace, stack} ->
        Enum.any?(stack, fn {module, _, _, _} -> module in [Pleroma.CacheLock, :global] end)

      _ ->
        false
    end
  end

  defp wait_until(callback, remaining \\ 100)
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

# end of qualification_application_test.exs
