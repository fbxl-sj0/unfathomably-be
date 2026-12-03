# Unfathomably hashtag-follow quota boundary
# File: hashtag_follow_boundary_test.exs
# Purpose: Prove Mastodon responses and idempotent recovery at the tag-follow cap.
# Responsibilities: Exercise the real routes and stored subscription counts.
# This suite does not simulate concurrent PostgreSQL connections.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.HashtagFollowBoundaryTest do
  use Pleroma.Web.ConnCase

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User.HashtagFollow

  setup do
    %{user: user, conn: conn} = oauth_access(["write:follows"])
    tags = seed_limit(user)
    extra = insert(:hashtag)
    %{user: user, conn: conn, tags: tags, extra: extra}
  end

  test "a new follow at capacity has a documented 422 response", context do
    response =
      context.conn
      |> post("/api/v1/tags/#{context.extra.name}/follow")
      |> json_response_and_validate_schema(422)

    assert response["error"] =~ "Cannot follow more than"
    assert follow_count(context.user) == HashtagFollow.max_follows()
  end

  test "following an existing tag at capacity remains idempotent", context do
    tag = hd(context.tags)

    response =
      context.conn
      |> post("/api/v1/tags/#{tag.name}/follow")
      |> json_response_and_validate_schema(200)

    assert response["following"]
    assert follow_count(context.user) == HashtagFollow.max_follows()
  end

  test "unfollowing at capacity frees a slot for another tag", context do
    tag = hd(context.tags)

    removed =
      context.conn
      |> post("/api/v1/tags/#{tag.name}/unfollow")
      |> json_response_and_validate_schema(200)

    refute removed["following"]
    assert follow_count(context.user) == HashtagFollow.max_follows() - 1

    added =
      context.conn
      |> post("/api/v1/tags/#{context.extra.name}/follow")
      |> json_response_and_validate_schema(200)

    assert added["following"]
    assert follow_count(context.user) == HashtagFollow.max_follows()
  end

  test "repeating an unfollow at capacity does not fail or remove another tag", context do
    tag = hd(context.tags)

    for _attempt <- 1..2 do
      response =
        context.conn
        |> post("/api/v1/tags/#{tag.name}/unfollow")
        |> json_response_and_validate_schema(200)

      refute response["following"]
    end

    assert follow_count(context.user) == HashtagFollow.max_follows() - 1
  end

  defp seed_limit(user) do
    tags = Enum.map(1..HashtagFollow.max_follows(), fn _index -> insert(:hashtag) end)
    follows = Enum.map(tags, &%{user_id: user.id, hashtag_id: &1.id})
    {count, nil} = Repo.insert_all(HashtagFollow, follows)
    assert count == HashtagFollow.max_follows()
    tags
  end

  defp follow_count(user) do
    HashtagFollow
    |> where([follow], follow.user_id == ^user.id)
    |> Repo.aggregate(:count, :id)
  end
end

# end of hashtag_follow_boundary_test.exs
