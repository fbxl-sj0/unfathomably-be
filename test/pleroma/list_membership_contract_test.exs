# Project: Unfathomably list membership contracts
# File: list_membership_contract_test.exs
# Purpose: Exercise atomic list batches, stale snapshots and ownership boundaries.
# Excludes: Production fixtures and federation publication.
defmodule Pleroma.ListMembershipContractTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.List, as: UserList
  alias Pleroma.Repo

  setup do
    owner = insert(:user)
    members = insert_list(3, :user)
    {:ok, list} = UserList.create("Membership contract", owner)
    %{owner: owner, members: members, list: list}
  end

  test "one batch adds distinct members in the established order", context do
    [first, second, third] = context.members

    assert {:ok, updated} = UserList.follow_many(context.list, [first, second, third, first])
    assert updated.following == Enum.map([first, third, second], & &1.follower_address)
    assert Repo.get!(UserList, context.list.id).following == updated.following
  end

  test "stale snapshots preserve unrelated additions", context do
    [first, second, third] = context.members
    assert {:ok, _} = UserList.follow(context.list, first)
    assert {:ok, _} = UserList.follow_many(context.list, [second, third])
    assert {:ok, updated} = UserList.unfollow_many(context.list, [second])
    assert updated.following == Enum.map([third, first], & &1.follower_address)
  end

  test "removal clears every occurrence without changing unrelated metadata", context do
    [first, second, _] = context.members

    assert {:ok, _} =
             UserList.update_follows(context.list, %{
               following: [
                 first.follower_address,
                 second.follower_address,
                 first.follower_address
               ]
             })

    assert {:ok, _} = UserList.update(context.list, %{title: "Renamed", exclusive: true})
    assert {:ok, updated} = UserList.unfollow_many(context.list, [first, first])
    assert updated.following == [second.follower_address]
    assert updated.title == "Renamed"
    assert updated.exclusive
  end

  test "empty batches preserve memberships", context do
    assert {:ok, current} = UserList.follow_many(context.list, context.members)
    assert {:ok, added} = UserList.follow_many(context.list, [])
    assert {:ok, removed} = UserList.unfollow_many(context.list, [])
    assert added.following == current.following
    assert removed.following == current.following
  end

  test "an invalid member rejects the whole batch", context do
    assert {:error, "Invalid list member"} =
             UserList.follow_many(context.list, context.members ++ [nil])

    assert Repo.get!(UserList, context.list.id).following == []
  end

  test "a deleted list returns a normal not-found result", context do
    assert {:ok, _} = UserList.delete(context.list)
    assert {:error, :not_found} = UserList.follow_many(context.list, context.members)
    assert {:error, :not_found} = UserList.unfollow_many(context.list, context.members)
  end

  test "a mismatched owner cannot mutate the selected row", context do
    other_owner = insert(:user)
    forged = %{context.list | user_id: other_owner.id}
    assert {:error, :not_found} = UserList.follow_many(forged, context.members)
    assert Repo.get!(UserList, context.list.id).following == []
  end
end

# end of list_membership_contract_test.exs
