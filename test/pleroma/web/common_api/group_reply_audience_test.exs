# Project: Unfathomably group reply audiences
# File: group_reply_audience_test.exs
# Purpose: Prove persisted group replies do not widen protected parent delivery.
# Responsibilities: Recipient ceilings, visibility and unrelated group members.
# This file does not claim remote peer or browser qualification.
defmodule Pleroma.Web.CommonAPI.GroupReplyAudienceTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI

  for visibility <- ["private", "direct"] do
    test "persisted #{visibility} reply does not add a group outside its parent audience" do
      author = insert(:user)
      recipient = insert(:user)
      outsider = insert(:user)
      group = insert(:user, actor_type: "Group")
      assert {:ok, _} = GroupMembership.ensure_owner(group, author)
      assert {:ok, _} = GroupMembership.sync_directory_member(group, outsider, "user")

      assert {:ok, parent} =
               CommonAPI.post(author, %{
                 status: "Protected parent @#{recipient.nickname}",
                 visibility: unquote(visibility)
               })

      parent_object = Object.normalize(parent, fetch: false)

      assert {:ok, reply} =
               CommonAPI.post(author, %{
                 status: "Protected group reply",
                 in_reply_to_id: parent.id,
                 group_id: group.ap_id,
                 group_timeline_visible: true
               })

      object = Object.normalize(reply, fetch: false)

      allowed =
        MapSet.new(
          List.wrap(parent_object.data["to"]) ++
            List.wrap(parent_object.data["cc"]) ++ [author.ap_id]
        )

      actual = MapSet.new(List.wrap(object.data["to"]) ++ List.wrap(object.data["cc"]))

      assert MapSet.subset?(actual, allowed)
      refute MapSet.member?(actual, group.ap_id)
      refute MapSet.member?(actual, group.follower_address)
      assert Visibility.get_visibility(reply) == unquote(visibility)
      refute Visibility.visible_for_user?(reply, outsider)
    end
  end

  for visibility <- ["local", "unlisted"] do
    test "persisted #{visibility} parent is not promoted by group-feed opt-in" do
      author = insert(:user)
      group = insert(:user, actor_type: "Group")
      assert {:ok, _} = GroupMembership.ensure_owner(group, author)

      assert {:ok, parent} =
               CommonAPI.post(author, %{status: "Parent", visibility: unquote(visibility)})

      assert {:ok, reply} =
               CommonAPI.post(author, %{
                 status: "Group reply",
                 in_reply_to_id: parent.id,
                 group_id: group.ap_id,
                 group_timeline_visible: true
               })

      assert Visibility.get_visibility(reply) == unquote(visibility)
    end
  end

  test "an explicitly public direct-parent reply is still rejected" do
    author = insert(:user)
    recipient = insert(:user)
    group = insert(:user, actor_type: "Group")
    assert {:ok, _} = GroupMembership.ensure_owner(group, author)

    assert {:ok, parent} =
             CommonAPI.post(author, %{
               status: "Direct parent @#{recipient.nickname}",
               visibility: "direct"
             })

    assert {:error, "The message visibility must be direct"} =
             CommonAPI.post(author, %{
               status: "Widening request",
               in_reply_to_id: parent.id,
               visibility: "public",
               group_id: group.ap_id,
               group_timeline_visible: true
             })
  end
end

# end of group_reply_audience_test.exs
