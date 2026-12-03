# Project: Unfathomably follow-removal qualification
# File: qualification_unfollow_race_test.exs
# Purpose: Prove duplicate removal against a real transaction on another VM.
# Responsibilities: Observed SQL lock wait, no-op loser and remaining counters.
# Does not claim signed federation or browser workflow qualification.

defmodule Pleroma.QualificationUnfollowRaceTest do
  use ExUnit.Case, async: false

  alias Pleroma.FollowingRelationship
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationshipWriter, as: Writer
  alias Pleroma.Repo
  alias Pleroma.User

  @moduletag :ha_qualification

  test "a concurrent unfollow loses cleanly without altering another follow" do
    Cluster.with_cluster(fn cluster ->
      users = Cluster.users(cluster, [:follower, :followed, :other])

      Cluster.committed(fn ->
        assert {:ok, _, _} = FollowingRelationship.follow(users.follower, users.followed)
        assert {:ok, _, _} = FollowingRelationship.follow(users.follower, users.other)
      end)

      {:ok, writer} = Cluster.call(cluster, :b, Writer, :start, [users.follower, users.followed])
      backend = Cluster.call(cluster, :b, Writer, :await, [writer])

      task =
        Task.async(fn ->
          Cluster.call(cluster, :a, FollowingRelationship, :unfollow, [
            users.follower,
            users.followed
          ])
        end)

      try do
        assert waiting_for_writer?(backend)
        assert {:ok, {:ok, _, _}} = Cluster.call(cluster, :b, Writer, :release, [writer])
        assert Task.await(task, 8_000) == {:ok, nil}

        assert Cluster.call(cluster, :a, FollowingRelationship, :get, [
                 users.follower,
                 users.followed
               ]) == nil

        assert Cluster.call(cluster, :a, FollowingRelationship, :get, [
                 users.follower,
                 users.other
               ])

        assert Cluster.call(cluster, :a, User, :get_by_id, [users.follower.id]).following_count ==
                 1

        assert Cluster.call(cluster, :a, User, :get_by_id, [users.followed.id]).follower_count ==
                 0

        assert Cluster.call(cluster, :a, User, :get_by_id, [users.other.id]).follower_count == 1
      after
        Task.shutdown(task, :brutal_kill)
        Cluster.call(cluster, :b, GenServer, :stop, [writer])
      end
    end)
  end

  defp waiting_for_writer?(backend, retries \\ 100)
  defp waiting_for_writer?(_backend, 0), do: false

  defp waiting_for_writer?(backend, retries) do
    %{rows: [[waiting]]} =
      Repo.query!(
        "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE datname = current_database() " <>
          "AND wait_event_type = 'Lock' AND $1::int = ANY(pg_blocking_pids(pid)))",
        [backend]
      )

    if waiting do
      true
    else
      Process.sleep(10)
      waiting_for_writer?(backend, retries - 1)
    end
  end
end

# end of qualification_unfollow_race_test.exs
