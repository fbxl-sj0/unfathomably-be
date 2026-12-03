# Unfathomably BE: group_relationship_context_test.exs
# Verify batched rendering preserves membership policy without per-row queries.
# This file does not mutate production groups or test federation transport.

defmodule Pleroma.GroupRelationshipContextTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.Web.MastodonAPI.FederatedTargetView

  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  test "active pending banned and absent rows match individual relationship semantics" do
    user = insert(:user)

    groups =
      for state <- ["active", "pending", "banned", nil] do
        group = insert(:user, actor_type: "Group")
        if state, do: membership(group, user, "moderator", state)
        group
      end

    context = GroupMembership.relationship_context(user, groups)

    for group <- groups do
      snapshot = context.entries[group.id]
      assert snapshot.relationship == GroupMembership.relationship(user, group)
      assert snapshot.manager == GroupMembership.manager?(user, group)
    end
  end

  test "accepted and pending compatibility follows match individual semantics" do
    user = insert(:user)

    groups =
      for state <- [:follow_accept, :follow_pending, :follow_reject] do
        group = insert(:user, actor_type: "Group")
        assert {:ok, _, _} = FollowingRelationship.follow(user, group, state)
        group
      end

    context = GroupMembership.relationship_context(user, groups)

    for group <- groups,
        do:
          assert(
            context.entries[group.id].relationship == GroupMembership.relationship(user, group)
          )
  end

  test "pending request flags preserve requester visibility" do
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    membership(group, owner, "owner", "active")
    inactive = insert(:user, is_active: false)
    assert {:ok, _, _} = FollowingRelationship.follow(inactive, group, :follow_pending)

    context = GroupMembership.relationship_context(owner, [group])
    refute context.entries[group.id].relationship.pending_requests
    assert context.entries[group.id].relationship == GroupMembership.relationship(owner, group)

    membership(group, insert(:user), "user", "pending")

    assert GroupMembership.relationship_context(owner, [group]).entries[group.id].relationship.pending_requests
  end

  test "administrative capability remains available without a membership row" do
    admin = insert(:user, is_admin: true)
    group = insert(:user, actor_type: "Group", posting_restricted_to_mods: true)
    context = GroupMembership.relationship_context(admin, [group])
    assert context.entries[group.id].manager == GroupMembership.manager?(admin, group)
    assert context.entries[group.id].relationship.role == "user"
  end

  test "loaded absent memberships are reused without per-row fallback queries" do
    user = insert(:user)

    groups =
      Enum.map(1..40, fn _ ->
        insert(:user, actor_type: "Group", posting_restricted_to_mods: true)
      end)

    context = GroupMembership.relationship_context(user, groups)

    {rows, count} =
      count_membership_queries(fn ->
        FederatedTargetView.render("group_relationships.json", %{
          user: user,
          for: user,
          groups: groups,
          group_membership_context: context
        })
      end)

    assert count == 0
    assert length(rows) == 40
    assert Enum.all?(rows, &(&1.role == "user" and not &1.can_post))
  end

  test "membership query count stays constant as the rendered group list grows" do
    user = insert(:user)

    groups =
      Enum.map(1..40, fn _ ->
        insert(:user, actor_type: "Group", posting_restricted_to_mods: true)
      end)

    {_, small} = count_membership_queries(fn -> render_groups(user, Enum.take(groups, 2)) end)
    {_, large} = count_membership_queries(fn -> render_groups(user, groups) end)
    assert small == 1
    assert large == small
  end

  test "another viewer cannot reuse an owner's relationship context" do
    owner = insert(:user)
    other = insert(:user)
    group = insert(:user, actor_type: "Group", posting_restricted_to_mods: true)
    membership(group, owner, "owner", "active")
    context = GroupMembership.relationship_context(owner, [group])

    [row] =
      FederatedTargetView.render("group_relationships.json", %{
        user: other,
        for: other,
        groups: [group],
        group_membership_context: context
      })

    assert row.role == "user"
    refute row.can_post
  end

  defp membership(group, user, role, state) do
    Repo.insert!(%GroupMembership{
      group_id: group.id,
      account_id: user.id,
      role: role,
      state: state
    })
  end

  defp render_groups(user, groups) do
    FederatedTargetView.render("group_relationships.json", %{
      user: user,
      for: user,
      groups: groups
    })
  end

  defp count_membership_queries(fun) do
    ref = make_ref()
    prefix = Repo.config()[:telemetry_prefix] || [:pleroma, :repo]
    :ok = :telemetry.attach(ref, prefix ++ [:query], &__MODULE__.handle_query/4, {self(), ref})

    try do
      result = fun.()
      {result, drain_queries(ref, 0)}
    after
      :telemetry.detach(ref)
    end
  end

  def handle_query(_event, _measurements, metadata, {owner, ref}) do
    if self() == owner and String.contains?(metadata.query || "", "\"group_memberships\"") do
      send(owner, {:membership_query, ref})
    end
  end

  defp drain_queries(ref, count) do
    receive do
      {:membership_query, ^ref} -> drain_queries(ref, count + 1)
    after
      0 -> count
    end
  end
end

# end of group_relationship_context_test.exs
