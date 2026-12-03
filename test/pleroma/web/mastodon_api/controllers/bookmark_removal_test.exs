# Project: Unfathomably bookmark workflow
# File: bookmark_removal_test.exs
# Purpose: Keep repeated unbookmark requests successful and owner-scoped.
# Responsibilities: Native API responses, relationship identity and visibility guards.
# Does not create production posts or qualify other relationship counters.

defmodule Pleroma.Web.MastodonAPI.BookmarkRemovalTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Bookmark
  alias Pleroma.Stats
  alias Pleroma.Web.CommonAPI

  setup do
    oauth_access(["write:bookmarks", "read:bookmarks"])
  end

  test "repeated unbookmark returns the visible status without changing counters", %{
    conn: conn,
    user: user
  } do
    {:ok, activity} = CommonAPI.post(user, %{status: "Private bookmark API fixture"})
    {:ok, _} = Bookmark.create(user.id, activity.id)
    counters = Stats.get_status_visibility_count()

    Enum.each(1..3, fn _ ->
      response = conn |> post("/api/v1/statuses/#{activity.id}/unbookmark") |> json_response(200)
      assert response["bookmarked"] == false
      assert response["id"] == to_string(activity.id)
    end)

    assert Bookmark.get(user.id, activity.id) == nil
    assert Activity.get_by_id(activity.id)
    assert Stats.get_status_visibility_count() == counters
  end

  test "a missing bookmark does not remove another user's bookmark", %{conn: conn, user: user} do
    other = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Shared visible fixture"})
    {:ok, bookmark} = Bookmark.create(other.id, activity.id)

    response = conn |> post("/api/v1/statuses/#{activity.id}/unbookmark") |> json_response(200)
    assert response["bookmarked"] == false
    assert Bookmark.get(other.id, activity.id).id == bookmark.id
  end

  test "an invisible status is still refused before a bookmark can be removed", %{
    conn: conn,
    user: user
  } do
    author = insert(:user)

    {:ok, activity} =
      CommonAPI.post(author, %{status: "Private author fixture", visibility: "private"})

    {:ok, bookmark} = Bookmark.create(user.id, activity.id)

    assert conn |> post("/api/v1/statuses/#{activity.id}/unbookmark") |> json_response(404)
    assert Bookmark.get(user.id, activity.id).id == bookmark.id
  end
end

# end of bookmark_removal_test.exs
