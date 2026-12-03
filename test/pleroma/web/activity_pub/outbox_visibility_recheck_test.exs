# Project: Unfathomably ActivityPub outbox visibility
# File: outbox_visibility_recheck_test.exs
# Purpose: Ensure stored follower-only activities use the reader's current relationship.
# Responsibilities: Verify outbox access is revoked after the reader unfollows.
# This file intentionally does not change federation state or production data.

defmodule Pleroma.Web.ActivityPub.OutboxVisibilityRecheckTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.User
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup do: clear_config([:instance, :federating], true)

  test "outbox page hides a follower-only post after the reader unfollows", %{conn: conn} do
    author = insert(:user)
    reader = insert(:user)

    assert {:ok, reader, _author} = User.follow(reader, author)

    assert {:ok, activity} =
             CommonAPI.post(author, %{status: "Followers-only outbox item", visibility: "private"})

    activity_id = activity.data["id"]

    visible_page =
      conn
      |> assign(:user, reader)
      |> put_req_header("accept", "application/activity+json")
      |> get("/users/#{author.nickname}/outbox?page=true")
      |> json_response(200)

    assert [%{"id" => ^activity_id}] = visible_page["orderedItems"]

    assert {:ok, reader, _unfollow_activity} = User.unfollow(reader, author)

    hidden_page =
      conn
      |> recycle()
      |> assign(:user, reader)
      |> put_req_header("accept", "application/activity+json")
      |> get("/users/#{author.nickname}/outbox?page=true")
      |> json_response(200)

    refute activity_id in Enum.map(hidden_page["orderedItems"], & &1["id"])
  end
end

# end of outbox_visibility_recheck_test.exs
