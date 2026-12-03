# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.GroupMembershipTest do
  use Pleroma.DataCase, async: true

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Repo

  test "owner membership upserts remain idempotent" do
    group = insert(:user, actor_type: "Group", local: true)
    account = insert(:user)

    assert {:ok, first_membership} = GroupMembership.ensure_owner(group, account)
    assert {:ok, second_membership} = GroupMembership.ensure_owner(group, account)

    assert first_membership.id == second_membership.id

    assert 1 =
             Repo.aggregate(
               from(m in GroupMembership,
                 where: m.group_id == ^group.id and m.account_id == ^account.id
               ),
               :count,
               :id
             )

    assert %GroupMembership{role: "owner", state: "active"} =
             GroupMembership.get(group, account)
  end

  test "federated Follow synchronization preserves managers and bans" do
    group = insert(:user, actor_type: "Group", local: true)
    owner = insert(:user)
    moderator = insert(:user)
    banned_account = insert(:user)

    assert {:ok, _membership} = GroupMembership.ensure_owner(group, owner)

    assert {:ok, _membership} =
             GroupMembership.sync_federated_follow(group, moderator, "active")

    assert {:ok, [_membership]} =
             GroupMembership.promote(owner, group, [moderator], "moderator")

    assert {:ok, %GroupMembership{role: "moderator", state: "active"}} =
             GroupMembership.sync_federated_follow(group, moderator, "pending")

    assert {:ok, %GroupMembership{role: "moderator", state: "active"}} =
             GroupMembership.sync_federated_unfollow(group, moderator)

    assert {:ok, [%GroupMembership{state: "banned"}]} =
             GroupMembership.ban(owner, group, [banned_account])

    assert {:error, :banned} =
             GroupMembership.validate_federated_follow(group, banned_account)

    assert {:error, :banned} =
             GroupMembership.sync_federated_follow(group, banned_account, "active")

    assert {:ok, %GroupMembership{state: "banned"}} =
             GroupMembership.sync_federated_unfollow(group, banned_account)
  end

  test "a delayed pending follow cannot demote accepted membership" do
    group = insert(:user, actor_type: "Group")
    account = insert(:user)
    assert {:ok, _} = GroupMembership.sync_federated_follow(group, account, "active")

    assert {:ok, %GroupMembership{state: "active"}} =
             GroupMembership.sync_federated_follow(group, account, "pending")
  end

  test "a ban wins over a stale accepted follow in relationship rendering" do
    group = insert(:user, actor_type: "Group")
    account = insert(:user)

    Repo.insert!(%GroupMembership{group_id: group.id, account_id: account.id, state: "banned"})

    Repo.insert!(%FollowingRelationship{
      follower_id: account.id,
      following_id: group.id,
      state: :follow_accept
    })

    assert %{blocked_by: true, member: false, requested: false} =
             GroupMembership.relationship(account, group)
  end

  test "an account without membership receives a boolean blocked state" do
    group = insert(:user, actor_type: "Group")
    assert %{blocked_by: false} = GroupMembership.relationship(insert(:user), group)
  end

  test "unfollow returns the removed ordinary membership without creating a replacement" do
    group = insert(:user, actor_type: "Group")
    account = insert(:user)
    assert {:ok, membership} = GroupMembership.sync_federated_follow(group, account, "pending")
    assert {:ok, removed} = GroupMembership.sync_federated_unfollow(group, account)
    assert removed.id == membership.id
    assert GroupMembership.get(group, account) == nil
    assert {:ok, nil} = GroupMembership.sync_federated_unfollow(group, account)
  end

  test "self-leave cannot erase a ban or allow a later join" do
    group = insert(:user, actor_type: "Group")
    account = insert(:user)

    membership =
      Repo.insert!(%GroupMembership{
        group_id: group.id,
        account_id: account.id,
        state: "banned"
      })

    assert {:ok, _} = GroupMembership.leave(account, group)
    assert %GroupMembership{id: id, state: "banned"} = GroupMembership.get(group, account)
    assert id == membership.id
    assert {:error, :banned} = GroupMembership.join(account, group)
    assert %{blocked_by: true, member: false} = GroupMembership.relationship(account, group)
  end

  test "self-leave cannot remove ownership" do
    group = insert(:user, actor_type: "Group")
    account = insert(:user)
    assert {:ok, membership} = GroupMembership.ensure_owner(group, account)
    assert {:error, :owner} = GroupMembership.leave(account, group)
    assert GroupMembership.get(group, account).id == membership.id
  end

  for role <- ["user", "moderator"] do
    test "#{role} can relinquish ordinary active membership" do
      group = insert(:user, actor_type: "Group")
      account = insert(:user)

      Repo.insert!(%GroupMembership{
        group_id: group.id,
        account_id: account.id,
        role: unquote(role),
        state: "active"
      })

      assert {:ok, _} = GroupMembership.leave(account, group)
      assert GroupMembership.get(group, account) == nil
    end
  end
end

# end of group_membership_test.exs
