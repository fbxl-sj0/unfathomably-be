# Unfathomably CommonAPI: activity_draft_parent_test.exs
# Check authoritative reply identity, visibility and group policy for adapters.
# Uses isolated local fixtures; does not contact peers or publish live traffic.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.CommonAPI.ActivityDraftParentTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.ActivityDraft

  setup do
    %{author: insert(:user), reader: insert(:user)}
  end

  test "a persisted public parent accepts both a status ID and a struct", context do
    {:ok, parent} = CommonAPI.post(context.author, %{status: "public parent"})

    for target <- [parent.id, parent] do
      assert {:ok, draft} = draft(context.reader, target)
      assert draft.in_reply_to.id == parent.id
      assert draft.object["inReplyTo"] == Object.normalize(parent).data["id"]
    end
  end

  test "an outsider cannot reply to a private parent through either representation", context do
    {:ok, parent} =
      CommonAPI.post(context.author, %{status: "private parent", visibility: "private"})

    for target <- [parent.id, parent] do
      assert {:error, "Record not found"} = draft(context.reader, target)
    end
  end

  test "changing cached parent fields cannot substitute a different public object", context do
    {:ok, parent} =
      CommonAPI.post(context.author, %{status: "private parent", visibility: "private"})

    {:ok, other} = CommonAPI.post(context.author, %{status: "unrelated public parent"})

    supplied = %{other | id: parent.id}
    assert {:error, "Record not found"} = draft(context.reader, supplied)
  end

  test "changing the cached type cannot turn a stored Like into a reply target", context do
    {:ok, parent} = CommonAPI.post(context.author, %{status: "parent"})

    assert {:ok, stored} =
             parent
             |> Ecto.Changeset.change(data: Map.put(parent.data, "type", "Like"))
             |> Repo.update()

    supplied = %{stored | data: Map.put(stored.data, "type", "Create")}
    assert {:error, error} = draft(context.reader, supplied)
    assert error =~ "Can only reply to posts"
  end

  test "a missing stored parent fails instead of trusting supplied data", context do
    {:ok, parent} = CommonAPI.post(context.author, %{status: "parent"})
    supplied = %{parent | id: FlakeId.get()}

    assert {:error, "The post being replied to was deleted"} = draft(context.reader, supplied)
  end

  test "a parent struct without an identity is rejected", context do
    assert {:error, "The post being replied to was deleted"} = draft(context.reader, %Activity{})
  end

  test "a supplied alternate group cannot bypass the real parent group ban", context do
    {group, other_group, parent, other} = group_parents(context)
    membership(group, context.reader, "banned")
    supplied = %{other | id: parent.id}

    assert {:error, "You cannot post to this group"} =
             draft(context.reader, supplied, %{group_id: other_group.id})
  end

  test "a supplied alternate group cannot bypass locked parent membership", context do
    {group, other_group, parent, other} = group_parents(context, true)
    assert GroupMembership.get(group, context.reader) == nil
    supplied = %{other | id: parent.id}

    assert {:error, "You cannot post to this group"} =
             draft(context.reader, supplied, %{group_id: other_group.id})
  end

  test "an allowed reply retains every addressed group", context do
    {group, other_group, parent, _other} = group_parents(context)

    assert {:ok, reply} = draft(context.reader, parent, %{group_id: other_group.id})
    assert Enum.sort(reply.addressed_groups) == Enum.sort([group.ap_id, other_group.ap_id])
    assert reply.object["inReplyTo"] == Object.normalize(parent).data["id"]
  end

  test "private direct replies do not address the parent group", context do
    {group, _other_group, parent, _other} = group_parents(context)
    membership(group, context.reader, "banned")

    assert {:ok, reply} = draft(context.reader, parent, %{visibility: "direct"})
    assert reply.addressed_groups == []
    assert reply.object["inReplyTo"] == Object.normalize(parent).data["id"]
  end

  test "posting with a forged public parent cannot persist a reply to a private object",
       context do
    {:ok, private} = CommonAPI.post(context.author, %{status: "private", visibility: "private"})
    {:ok, public} = CommonAPI.post(context.author, %{status: "public"})
    before_count = Repo.aggregate(Activity, :count)

    assert {:error, "Record not found"} =
             CommonAPI.post(context.reader, %{
               status: "must not persist",
               in_reply_to_status_id: %{public | id: private.id}
             })

    assert Repo.aggregate(Activity, :count) == before_count
  end

  test "posting cannot substitute another group for the stored banned parent", context do
    {group, other_group, parent, other} = group_parents(context)
    membership(group, context.reader, "banned")
    before_count = Repo.aggregate(Activity, :count)

    assert {:error, "You cannot post to this group"} =
             CommonAPI.post(context.reader, %{
               status: "must not persist",
               in_reply_to_status_id: %{other | id: parent.id},
               group_id: other_group.id
             })

    assert Repo.aggregate(Activity, :count) == before_count
  end

  test "a posted reply preserves the stored parent and every authorized group", context do
    {group, other_group, parent, _other} = group_parents(context)

    assert {:ok, reply} =
             CommonAPI.post(context.reader, %{
               status: "allowed reply",
               in_reply_to_status_id: parent,
               group_id: other_group.id
             })

    object = Object.normalize(reply)
    assert object.data["inReplyTo"] == Object.normalize(parent).data["id"]

    assert Enum.sort(Addressing.addressed_group_ap_ids(object.data)) ==
             Enum.sort([group.ap_id, other_group.ap_id])
  end

  defp draft(user, parent, options \\ %{}) do
    ActivityDraft.create(
      user,
      Map.merge(%{status: "reply", in_reply_to_status_id: parent}, options)
    )
  end

  defp group_parents(context, locked \\ false) do
    group = insert(:user, actor_type: "Group", is_locked: locked)
    other_group = insert(:user, actor_type: "Group")
    assert {:ok, _membership} = GroupMembership.ensure_owner(group, context.author)
    assert {:ok, _membership} = GroupMembership.ensure_owner(other_group, context.reader)

    {:ok, parent} =
      CommonAPI.post(context.author, %{status: "real group parent", group_id: group.id})

    {:ok, other} =
      CommonAPI.post(context.reader, %{status: "alternate group parent", group_id: other_group.id})

    {group, other_group, parent, other}
  end

  defp membership(group, reader, state) do
    %GroupMembership{}
    |> GroupMembership.changeset(%{
      group_id: group.id,
      account_id: reader.id,
      role: "user",
      state: state
    })
    |> Repo.insert!()
  end
end

# end of activity_draft_parent_test.exs
