# Project: Unfathomably BE
# File: user_domain_alias_block_test.exs
# Purpose: Keep custom-handle domain blocks consistent across user surfaces.
# Responsibilities: Cover timelines, streams, notifications and account search.
# This file does not send remote activities or modify production accounts.

defmodule Pleroma.UserDomainAliasBlockTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.Streamer

  setup do
    clear_config([:instance, :limit_to_local_content], false)

    author =
      insert(:user,
        local: false,
        nickname: "aliasreader@handle.alias.example",
        name: "AliasMatrixReader",
        ap_id: "https://actor.alias.example/users/aliasreader"
      )

    viewer = insert(:user, domain_blocks: ["handle.alias.example"])
    activity = insert(:note_activity, user: author)
    %{author: author, viewer: viewer, activity: activity}
  end

  test "either the actor host or the stored handle host can be blocked", context do
    %{author: author, viewer: viewer} = context
    assert User.blocks_domain?(viewer, author)
    assert User.blocks_domain?(viewer, author.ap_id)
    assert User.blocks_domain?(%{viewer | domain_blocks: ["actor.alias.example"]}, author)
    refute User.blocks_domain?(%{viewer | domain_blocks: ["unrelated.alias.example"]}, author)
  end

  test "domain blocks match IDN handles across Unicode, punycode, and path suffixes", context do
    %{author: author, viewer: viewer} = context

    unicode_handle = %{author | nickname: "aliasreader@café.example/profile"}
    punycode_block = %{viewer | domain_blocks: ["xn--caf-dma.example"]}
    assert User.blocks_domain?(punycode_block, unicode_handle)

    punycode_handle = %{author | nickname: "aliasreader@xn--caf-dma.example/profile"}
    unicode_block = %{viewer | domain_blocks: ["café.example"]}
    assert User.blocks_domain?(unicode_block, punycode_handle)
  end

  test "timelines and streams both hide a blocked custom-handle author", context do
    %{activity: activity, viewer: viewer} = context
    unblocked = %{viewer | domain_blocks: []}

    assert activity.id in timeline_ids(unblocked)
    refute Streamer.filtered_by_user?(unblocked, activity)
    refute activity.id in timeline_ids(viewer)
    assert Streamer.filtered_by_user?(viewer, activity)
  end

  test "notification admission and existing notifications honor the handle domain", context do
    %{activity: activity, viewer: viewer} = context
    notification = insert(:notification, user: viewer, activity: activity, type: "mention")

    assert Notification.exclude_domain_blocker_ap_ids([viewer.ap_id], activity, [viewer]) == []
    assert Repo.all(Notification.for_user_query(viewer)) == []

    assert Enum.any?(
             Repo.all(Notification.for_user_query(%{viewer | domain_blocks: []})),
             fn item ->
               item.id == notification.id
             end
           )
  end

  test "account search does not expose blocked custom-handle accounts", context do
    %{author: author, viewer: viewer} = context

    unblocked =
      User.search("aliasreader", for_user: %{viewer | domain_blocks: []}, resolve: false)

    blocked = User.search("aliasreader", for_user: viewer, resolve: false)

    assert Enum.any?(unblocked, &(&1.id == author.id))
    refute Enum.any?(blocked, &(&1.id == author.id))
  end

  test "an explicitly followed author keeps the established domain-block exception", context do
    %{author: author, viewer: viewer, activity: activity} = context
    {:ok, viewer, _author} = User.follow(viewer, author)

    assert User.following?(viewer, author)
    assert activity.id in timeline_ids(viewer)
    refute Streamer.filtered_by_user?(viewer, activity)

    assert Notification.exclude_domain_blocker_ap_ids([viewer.ap_id], activity, [viewer]) ==
             [viewer.ap_id]
  end

  defp timeline_ids(viewer) do
    %{blocking_user: viewer, user: viewer, type: ["Create"]}
    |> ActivityPub.fetch_public_activities()
    |> Enum.map(& &1.id)
  end
end

# end of user_domain_alias_block_test.exs
