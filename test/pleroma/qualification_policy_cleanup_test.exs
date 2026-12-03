# Project: Unfathomably native policy-cache HA qualification
# File: qualification_policy_cleanup_test.exs
# Purpose: Verify physical target cleanup against warm and in-flight policy caches.
# Responsibilities: Local/remote sources, FK cascades, peer eviction and soft deletion.
# Does not publish protocol activities or operate on production accounts.

defmodule Pleroma.QualificationPolicyCleanupTest do
  use ExUnit.Case, async: false

  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationships, as: Workflow
  alias Pleroma.User
  alias Pleroma.UserRelationship

  @moduletag :ha_qualification

  for source_local <- [true, false], target_local <- [true, false] do
    test "physical cleanup retires peer policies for source local=#{source_local}, target local=#{target_local}" do
      Cluster.with_cluster(fn cluster ->
        users = Cluster.users(cluster, [:source, :target, :other, :unrelated])
        source = locality(cluster, users.source, unquote(source_local))
        target = locality(cluster, users.target, unquote(target_local))
        policy(cluster, source, target)
        policy(cluster, source, users.other)
        policy(cluster, users.unrelated, users.other)

        for side <- [:a, :b] do
          assert Enum.sort(blocked(cluster, side, source)) ==
                   Enum.sort([target.ap_id, users.other.ap_id])

          assert Enum.sort(muted(cluster, side, source)) ==
                   Enum.sort([target.ap_id, users.other.ap_id])

          assert blocked(cluster, side, users.unrelated) == [users.other.ap_id]
          assert muted(cluster, side, users.unrelated) == [users.other.ap_id]
        end

        assert :ok == Cluster.call(cluster, :a, Workflow, :physical_delete, [target])

        assert [[0]] ==
                 Cluster.query(cluster, :b, "SELECT count(*) FROM users WHERE ap_id=$1", [
                   target.ap_id
                 ])

        for side <- [:a, :b] do
          assert blocked(cluster, side, source) == [users.other.ap_id]
          assert muted(cluster, side, source) == [users.other.ap_id]
          # Read Cachex directly: recomputing a lost projection would hide an
          # overbroad eviction of a completely unrelated account's policy.
          assert {:ok, [users.other.ap_id]} ==
                   policy_entry(cluster, side, users.unrelated, "blocked")

          assert {:ok, [users.other.ap_id]} ==
                   policy_entry(cluster, side, users.unrelated, "muted")
        end
      end)
    end
  end

  for source_local <- [true, false] do
    test "soft remote deactivation preserves peer policies for source local=#{source_local}" do
      Cluster.with_cluster(fn cluster ->
        users = Cluster.users(cluster, [:source, :target])
        source = locality(cluster, users.source, unquote(source_local))
        target = locality(cluster, users.target, false)
        policy(cluster, source, target)

        for side <- [:a, :b] do
          assert blocked(cluster, side, source) == [target.ap_id]
          assert muted(cluster, side, source) == [target.ap_id]
        end

        assert {:ok, _} =
                 Cluster.call(cluster, :a, User, :update_and_set_cache, [
                   Ecto.Changeset.change(target, is_active: false)
                 ])

        for side <- [:a, :b] do
          assert blocked(cluster, side, source) == [target.ap_id]
          assert muted(cluster, side, source) == [target.ap_id]
        end
      end)
    end

    test "physical cleanup excludes an in-flight peer refill for source local=#{source_local}" do
      Cluster.with_cluster(fn cluster ->
        users = Cluster.users(cluster, [:source, :target])
        source = locality(cluster, users.source, unquote(source_local))
        target = locality(cluster, users.target, false)
        policy(cluster, source, target)
        assert muted(cluster, :b, source) == [target.ap_id]

        Cluster.call(cluster, :b, Cachex, :del, [
          :user_cache,
          "blocked_users_ap_ids:" <> source.ap_id
        ])

        {:ok, reader} =
          Cluster.call(cluster, :b, Gate, :start, [
            {User, :cached_blocked_users_ap_ids, [source]},
            [transaction: false, lock: {:relationship_target_cache, :membership}]
          ])

        assert :parked == Cluster.call(cluster, :b, Gate, :await, [reader, :parked])

        deletion =
          Task.async(fn -> Cluster.call(cluster, :a, Workflow, :physical_delete, [target]) end)

        try do
          assert wait_until(fn ->
                   Cluster.query(cluster, :b, "SELECT count(*) FROM users WHERE ap_id=$1", [
                     target.ap_id
                   ]) == [[0]]
                 end)

          assert Task.yield(deletion, 0) == nil
          assert :ok == Cluster.call(cluster, :b, Gate, :release, [reader, :commit])

          assert {:ok, [_old_target]} =
                   Cluster.call(cluster, :b, Gate, :await, [reader, :finished])

          assert Task.await(deletion) == :ok
          assert blocked(cluster, :b, source) == []
          assert muted(cluster, :b, source) == []
        after
          Task.shutdown(deletion, :brutal_kill)
        end
      end)
    end
  end

  defp locality(cluster, user, local) do
    {:ok, current} =
      Cluster.call(cluster, :a, User, :update_and_set_cache, [
        Ecto.Changeset.change(user, local: local)
      ])

    current
  end

  defp policy(cluster, source, target) do
    assert {:ok, _} = Cluster.call(cluster, :a, UserRelationship, :create_block, [source, target])
    assert {:ok, _} = Cluster.call(cluster, :a, UserRelationship, :create_mute, [source, target])
  end

  defp blocked(cluster, side, source),
    do: Cluster.call(cluster, side, User, :cached_blocked_users_ap_ids, [source])

  defp muted(cluster, side, source),
    do: Cluster.call(cluster, side, User, :cached_muted_users_ap_ids, [source])

  defp policy_entry(cluster, side, source, kind),
    do:
      Cluster.call(cluster, side, Cachex, :get, [
        :user_cache,
        kind <> "_users_ap_ids:" <> source.ap_id
      ])

  defp wait_until(callback, remaining \\ 100)
  defp wait_until(_callback, 0), do: false

  defp wait_until(callback, remaining) do
    if callback.() do
      true
    else
      Process.sleep(5)
      wait_until(callback, remaining - 1)
    end
  end
end

# end of qualification_policy_cleanup_test.exs
