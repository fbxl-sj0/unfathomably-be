# Unfathomably shared-storage thread visibility tests
# File: stored_thread_visibility_test.exs
# Purpose: Protect thread access independent of an author's followed-feed cache.
# Owns isolated visibility fixtures; does not relax audiences or contact peers.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.StoredThreadVisibilityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.CommonAPI

  setup do
    author = insert(:user)
    viewer = insert(:user)
    {:ok, parent} = CommonAPI.post(author, %{status: "Public thread root"})

    {:ok, reply} =
      CommonAPI.post(author, %{
        status: "Stored public reply",
        in_reply_to_status_id: parent.id
      })

    %{
      author: author,
      viewer: viewer,
      parent: parent,
      reply: reply,
      context: Object.normalize(parent).data["context"]
    }
  end

  test "public replies do not require following the author", context do
    refute User.following?(context.viewer, context.author)

    activities =
      ActivityPub.fetch_activities_for_context(context.context, %{user: context.viewer})

    assert MapSet.new(Enum.map(activities, & &1.id)) ==
             MapSet.new([context.parent.id, context.reply.id])
  end

  test "a private reply is visible to its recipient, not an unrelated viewer", context do
    recipient = insert(:user)

    {:ok, private} =
      CommonAPI.post(context.author, %{
        status: "@#{recipient.nickname} Private thread reply",
        visibility: "direct",
        in_reply_to_status_id: context.parent.id
      })

    unrelated = ActivityPub.fetch_activities_for_context(context.context, %{user: context.viewer})
    addressed = ActivityPub.fetch_activities_for_context(context.context, %{user: recipient})
    refute private.id in Enum.map(unrelated, & &1.id)
    assert context.reply.id in Enum.map(unrelated, & &1.id)
    assert private.id in Enum.map(addressed, & &1.id)
  end

  test "stored replies from another context do not leak into the thread", context do
    {:ok, other} = CommonAPI.post(context.author, %{status: "Different conversation"})

    activities =
      ActivityPub.fetch_activities_for_context(context.context, %{user: context.viewer})

    refute other.id in Enum.map(activities, & &1.id)
    assert context.reply.id in Enum.map(activities, & &1.id)
  end

  test "the caller's block filter still applies to shared stored replies", context do
    {:ok, _} = User.block(context.viewer, context.author)

    assert ActivityPub.fetch_activities_for_context(context.context, %{
             user: context.viewer,
             blocking_user: context.viewer
           }) == []
  end
end

# end of stored_thread_visibility_test.exs
