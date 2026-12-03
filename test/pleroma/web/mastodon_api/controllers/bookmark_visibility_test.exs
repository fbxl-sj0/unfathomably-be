# Unfathomably bookmark authorization regressions
# File: bookmark_visibility_test.exs.
# Purpose: Recheck current access without making bookmarks permission grants.
# Responsibilities: Follows, object audiences, legitimate access and pagination.
# Does not change production relationships or contact remote accounts.

defmodule Pleroma.Web.MastodonAPI.BookmarkVisibilityTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Bookmark
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup do: oauth_access(["read:bookmarks"])

  defp restrict_object(activity, author) do
    object = Object.normalize(activity, fetch: false)
    data = object.data |> Map.put("to", [author.follower_address]) |> Map.put("cc", [])

    assert {:ok, _object} =
             object |> Object.change(%{data: data}) |> Object.update_and_set_cache()
  end

  test "a bookmarked private post stops being visible after unfollowing", %{
    conn: conn,
    user: user
  } do
    author = insert(:user)
    assert {:ok, user, _author} = User.follow(user, author)

    assert {:ok, activity} =
             CommonAPI.post(author, %{status: "Private post", visibility: "private"})

    assert Visibility.visible_for_user?(activity, user)
    assert {:ok, _bookmark} = Bookmark.create(user.id, activity.id)

    response = conn |> get("/api/v1/bookmarks") |> json_response_and_validate_schema(200)
    assert Enum.map(response, & &1["id"]) == [activity.id]

    assert {:ok, _user, _follow} = User.unfollow(user, author)
    response = conn |> get("/api/v1/bookmarks") |> json_response_and_validate_schema(200)
    assert response == []
  end

  test "a public Create cannot expose its now-restricted bookmarked object", %{
    conn: conn,
    user: user
  } do
    author = insert(:user)
    assert {:ok, activity} = CommonAPI.post(author, %{status: "Originally public"})
    assert {:ok, _bookmark} = Bookmark.create(user.id, activity.id)
    restrict_object(activity, author)

    response = conn |> get("/api/v1/bookmarks") |> json_response_and_validate_schema(200)
    assert response == []
  end

  test "public and owned private bookmarks remain visible and viewer-specific", %{
    conn: conn,
    user: user
  } do
    author = insert(:user)
    other = insert(:user)
    assert {:ok, public} = CommonAPI.post(author, %{status: "Public post"})

    assert {:ok, private} =
             CommonAPI.post(user, %{status: "My private post", visibility: "private"})

    assert {:ok, _bookmark} = Bookmark.create(user.id, public.id)
    assert {:ok, _bookmark} = Bookmark.create(user.id, private.id)
    assert {:ok, other_post} = CommonAPI.post(other, %{status: "Someone else's bookmark"})
    assert {:ok, _bookmark} = Bookmark.create(other.id, other_post.id)

    response = conn |> get("/api/v1/bookmarks") |> json_response_and_validate_schema(200)
    assert MapSet.new(Enum.map(response, & &1["id"])) == MapSet.new([public.id, private.id])
    assert Enum.all?(response, & &1["bookmarked"])
  end

  test "a hidden page keeps a cursor to subsequent accessible bookmarks", %{
    conn: conn,
    user: user
  } do
    author = insert(:user)
    assert {:ok, visible} = CommonAPI.post(author, %{status: "Accessible post"})
    assert {:ok, _bookmark} = Bookmark.create(user.id, visible.id)
    assert {:ok, hidden} = CommonAPI.post(author, %{status: "Restricted later"})
    assert {:ok, hidden_bookmark} = Bookmark.create(user.id, hidden.id)
    restrict_object(hidden, author)

    page = get(conn, "/api/v1/bookmarks", %{"limit" => "1"})
    assert json_response_and_validate_schema(page, 200) == []

    assert Enum.any?(
             get_resp_header(page, "link"),
             &String.contains?(&1, "max_id=#{hidden_bookmark.id}")
           )

    next =
      get(conn, "/api/v1/bookmarks", %{"limit" => "1", "max_id" => to_string(hidden_bookmark.id)})

    assert Enum.map(json_response_and_validate_schema(next, 200), & &1["id"]) == [visible.id]
  end
end

# end of bookmark_visibility_test.exs
