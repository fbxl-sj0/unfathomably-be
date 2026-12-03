# Project: Unfathomably BE
# File: query_active_relationships_test.exs
# Purpose: Verify active-account filtering in follower and following queries.
# Responsibilities: Keep inactive relationship endpoints out of user lists.
# This file intentionally does NOT test ActivityPub delivery or relationship writes.

defmodule Pleroma.User.QueryActiveRelationshipsTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User.Query

  test "followers query omits inactive accounts" do
    target = insert(:user, local: true)
    active_follower = insert(:user, local: true)
    inactive_follower = insert(:user, local: true, is_active: false)

    assert {:ok, _follower, _followee} = FollowingRelationship.follow(active_follower, target)
    assert {:ok, _follower, _followee} = FollowingRelationship.follow(inactive_follower, target)

    follower_ids =
      %{followers: target}
      |> Query.build()
      |> Repo.all()
      |> Enum.map(& &1.id)
      |> MapSet.new()

    assert follower_ids == MapSet.new([active_follower.id])
  end

  test "following query omits inactive accounts" do
    follower = insert(:user, local: true)
    active_followee = insert(:user, local: true)
    inactive_followee = insert(:user, local: true, is_active: false)

    assert {:ok, _follower, _followee} = FollowingRelationship.follow(follower, active_followee)
    assert {:ok, _follower, _followee} = FollowingRelationship.follow(follower, inactive_followee)

    following_ids =
      %{friends: follower}
      |> Query.build()
      |> Repo.all()
      |> Enum.map(& &1.id)
      |> MapSet.new()

    assert following_ids == MapSet.new([active_followee.id])
  end
end

# end of query_active_relationships_test.exs
