# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: test/pleroma/group_membership_lifecycle_integrity_test.exs
# Covers local membership policy transitions, not remote signatures or HA races.

defmodule Pleroma.GroupMembershipLifecycleIntegrityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Repo

  setup do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group", local: true, is_locked: true)
    member = insert(:user)
    {:ok, _membership} = GroupMembership.ensure_owner(group, owner)

    %{owner: owner, group: group, member: member}
  end

  test "joining preserves an existing owner", %{owner: owner, group: group} do
    assert {:ok, _, _, _} = GroupMembership.join(owner, group)
    assert GroupMembership.role(group, owner) == "owner"
    assert GroupMembership.relationship(owner, group).member
  end

  test "joining preserves an existing moderator", %{owner: owner, group: group, member: member} do
    assert {:ok, [_]} = GroupMembership.promote(owner, group, [member], "moderator")
    assert {:ok, _, _, _} = GroupMembership.join(member, group)
    assert GroupMembership.role(group, member) == "moderator"
  end

  test "approval preserves a moderator promoted while their follow was pending", %{
    owner: owner,
    group: group,
    member: member
  } do
    pending_join!(member, group)
    assert {:ok, [_]} = GroupMembership.promote(owner, group, [member], "moderator")
    assert {:ok, _, membership} = GroupMembership.approve(owner, group, member)
    assert membership.role == "moderator"
    assert GroupMembership.role(group, member) == "moderator"
  end

  test "cancelling a pending follow does not remove a promoted moderator", %{
    owner: owner,
    group: group,
    member: member
  } do
    pending_join!(member, group)
    assert {:ok, [_]} = GroupMembership.promote(owner, group, [member], "moderator")
    assert {:ok, _} = GroupMembership.reject(member, group, member)
    assert GroupMembership.role(group, member) == "moderator"
  end

  test "an accepted follow takes precedence over a stale pending membership", %{
    owner: owner,
    group: group,
    member: member
  } do
    pending_join!(member, group)
    assert {:ok, _, membership} = GroupMembership.approve(owner, group, member)

    # Older data can retain pending policy state after the Follow was accepted.
    assert {:ok, _} =
             membership |> GroupMembership.changeset(%{state: "pending"}) |> Repo.update()

    assert %{member: true, requested: false} = GroupMembership.relationship(member, group)
  end

  test "active policy membership takes precedence over a still pending follow", %{
    owner: owner,
    group: group,
    member: member
  } do
    pending_join!(member, group)
    assert {:ok, [_]} = GroupMembership.promote(owner, group, [member], "moderator")
    assert %{member: true, requested: false} = GroupMembership.relationship(member, group)
  end

  test "ordinary approval requests can be cancelled by their requester", %{
    group: group,
    member: member
  } do
    pending_join!(member, group)
    assert {:ok, _} = GroupMembership.reject(member, group, member)
    assert GroupMembership.get(group, member) == nil
    assert %{member: false, requested: false} = GroupMembership.relationship(member, group)
  end

  test "approval activates ordinary membership and clears the pending request", %{
    owner: owner,
    group: group,
    member: member
  } do
    pending_join!(member, group)
    assert GroupMembership.relationship(owner, group).pending_requests
    assert {:ok, _, membership} = GroupMembership.approve(owner, group, member)
    assert membership.role == "user"
    assert %{member: true, requested: false} = GroupMembership.relationship(member, group)
    refute GroupMembership.relationship(owner, group).pending_requests
  end

  test "non-managers cannot approve another account", %{group: group, member: member} do
    pending_join!(member, group)
    assert {:error, :forbidden} = GroupMembership.approve(member, group, member)
    assert %{member: false, requested: true} = GroupMembership.relationship(member, group)
  end

  test "banned accounts cannot overwrite their ban by joining", %{
    owner: owner,
    group: group,
    member: member
  } do
    assert {:ok, [_]} = GroupMembership.ban(owner, group, [member])
    assert {:error, :banned} = GroupMembership.join(member, group)
    assert %GroupMembership{state: "banned"} = GroupMembership.get(group, member)
    refute FollowingRelationship.following?(member, group)
  end

  test "cancelling an old pending follow cannot erase a ban", %{group: group, member: member} do
    pending_join!(member, group)
    membership = GroupMembership.get(group, member)

    # A partially completed historical ban may leave the Follow request behind.
    assert {:ok, _} = membership |> GroupMembership.changeset(%{state: "banned"}) |> Repo.update()
    assert {:ok, _} = GroupMembership.reject(member, group, member)
    assert %GroupMembership{state: "banned"} = GroupMembership.get(group, member)
  end

  test "owners cannot leave and orphan their group", %{owner: owner, group: group} do
    assert {:error, :owner} = GroupMembership.leave(owner, group)
    assert GroupMembership.role(group, owner) == "owner"
  end

  test "ordinary members can leave after approval", %{owner: owner, group: group, member: member} do
    pending_join!(member, group)
    assert {:ok, _, _} = GroupMembership.approve(owner, group, member)
    assert elem(GroupMembership.leave(member, group), 0) == :ok
    assert GroupMembership.get(group, member) == nil
    refute FollowingRelationship.following?(member, group)
  end

  defp pending_join!(member, group) do
    assert {:ok, _, _, _} = GroupMembership.join(member, group)
    assert %{member: false, requested: true} = GroupMembership.relationship(member, group)
  end
end

# end of group_membership_lifecycle_integrity_test.exs
