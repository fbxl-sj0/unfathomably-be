# Project: Unfathomably BE
# File: followed_hashtag_deduplication_test.exs
# Purpose: Protect home timeline paging from duplicate followed-tag matches.
# Responsibilities: Cover a public post matching more than one followed tag.
# Does not test hashtag discovery, remote delivery or websocket fanout.

defmodule Pleroma.Web.ActivityPub.FollowedHashtagDeduplicationTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.CommonAPI

  test "a post matching multiple followed hashtags is returned once" do
    reader = insert(:user)
    author = insert(:user)

    hashtags = [
      insert(:hashtag, name: "followeddedupalpha"),
      insert(:hashtag, name: "followeddedupbeta")
    ]

    for hashtag <- hashtags do
      assert {:ok, _user} = User.follow_hashtag(reader, hashtag)
    end

    {:ok, status} =
      CommonAPI.post(author, %{status: "One post #followeddedupalpha #followeddedupbeta"})

    followed_hashtags =
      reader
      |> User.followed_hashtags()
      |> Enum.map(& &1.id)

    activities =
      ActivityPub.fetch_activities([], %{
        type: "Create",
        user: reader,
        followed_hashtags: followed_hashtags,
        limit: 20
      })

    assert Enum.map(activities, & &1.id) == [status.id]
  end

  test "applies home timeline cursors to followed hashtag candidates" do
    reader = insert(:user)
    author = insert(:user)
    hashtag = insert(:hashtag, name: "followedcursor")

    assert {:ok, _user} = User.follow_hashtag(reader, hashtag)
    {:ok, earlier} = CommonAPI.post(author, %{status: "Earlier #followedcursor"})
    {:ok, cursor} = CommonAPI.post(author, %{status: "Cursor"})
    {:ok, later} = CommonAPI.post(author, %{status: "Later #followedcursor"})

    followed_hashtags =
      reader
      |> User.followed_hashtags()
      |> Enum.map(& &1.id)

    base_opts = %{
      type: "Create",
      user: reader,
      followed_hashtags: followed_hashtags,
      limit: 20
    }

    newer_activities =
      ActivityPub.fetch_activities([], Map.put(base_opts, :min_id, cursor.id))

    older_activities =
      ActivityPub.fetch_activities([], Map.put(base_opts, :max_id, cursor.id))

    assert Enum.map(newer_activities, & &1.id) == [later.id]
    assert Enum.map(older_activities, & &1.id) == [earlier.id]
  end
end

# end of followed_hashtag_deduplication_test.exs
