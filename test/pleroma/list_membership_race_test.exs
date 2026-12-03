# Project: Unfathomably list membership serialization
# File: list_membership_race_test.exs
# Purpose: Prove waiting edits preserve changes committed on another connection.
# Excludes: Production data, timing-based write ordering and federation traffic.
defmodule Pleroma.ListMembershipRaceTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.List, as: UserList
  alias Pleroma.Repo

  for operation <- [:add, :remove] do
    @operation operation
    test "a waiting #{@operation} preserves the lock holder's addition" do
      parent = self()

      {owner, first, second, list} =
        Sandbox.unboxed_run(Repo, fn ->
          owner = insert(:user)
          first = insert(:user)
          second = insert(:user)
          {:ok, list} = UserList.create("Concurrent membership", owner)

          if @operation == :remove do
            {:ok, _} = UserList.follow(list, second)
          end

          {owner, first, second, list}
        end)

      holder =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Repo.transaction(fn ->
              current =
                Repo.one!(from(l in UserList, where: l.id == ^list.id, lock: "FOR UPDATE"))

              send(parent, :list_locked)

              receive do
                :commit_addition ->
                  UserList.update_follows(current, %{
                    following: [first.follower_address | current.following]
                  })
              after
                5_000 -> raise "list lock synchronization timed out"
              end
            end)
          end)
        end)

      try do
        assert_receive :list_locked, 5_000

        waiter =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              send(parent, :membership_started)

              case @operation do
                :add -> UserList.follow_many(list, [second])
                :remove -> UserList.unfollow_many(list, [second])
              end
            end)
          end)

        try do
          assert_receive :membership_started, 5_000
          # This deadline observes lock contention; the explicit message above
          # and commit message below, not a sleep, control transaction ordering.
          assert Task.yield(waiter, 100) == nil
          send(holder.pid, :commit_addition)
          assert {:ok, {:ok, _}} = Task.await(holder, 5_000)
          assert {:ok, updated} = Task.await(waiter, 5_000)
          assert first.follower_address in updated.following
          assert second.follower_address in updated.following == (@operation == :add)
        after
          Task.shutdown(waiter, :brutal_kill)
        end
      after
        Task.shutdown(holder, :brutal_kill)

        Sandbox.unboxed_run(Repo, fn ->
          Repo.delete_all(from(l in UserList, where: l.id == ^list.id))
          Enum.each([owner, first, second], &Repo.delete!/1)
        end)
      end
    end
  end
end

# end of list_membership_race_test.exs
