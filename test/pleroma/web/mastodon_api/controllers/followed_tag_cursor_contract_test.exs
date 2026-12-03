# Project: Unfathomably BE
# File: followed_tag_cursor_contract_test.exs
# Purpose: Exercise the actual followed-tag keyset and navigation links.
# Responsibilities: Adjacent newer windows, older windows and stable tag identity.
# Does not publish posts, follow remote actors or change production accounts.

defmodule Pleroma.Web.MastodonAPI.FollowedTagCursorContractTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.User

  setup do
    %{user: user, conn: conn} = oauth_access(["read:follows"])
    tags = Enum.map(1..6, &insert(:hashtag, name: "followcursor#{&1}"))

    # Follow-row IDs intentionally oppose the hashtag IDs used by API cursors.
    for tag <- Enum.reverse(tags), do: assert({:ok, _} = User.follow_hashtag(user, tag))
    %{conn: conn, tags: tags}
  end

  test "default order uses hashtag identity rather than follow-row insertion", c do
    assert page(c.conn, %{"limit" => 2}) == names(c, [5, 4])
  end

  test "min_id selects the adjacent newer page rather than the latest page", c do
    assert page(c.conn, %{"limit" => 2, "min_id" => id(c, 0)}) == names(c, [2, 1])
  end

  test "repeated min_id advances without skipping the middle tags", c do
    first = page(c.conn, %{"limit" => 2, "min_id" => id(c, 0)})
    second = page(c.conn, %{"limit" => 2, "min_id" => id(c, 2)})
    assert first == names(c, [2, 1])
    assert second == names(c, [4, 3])
  end

  test "max_id returns the adjacent older page", c do
    assert page(c.conn, %{"limit" => 2, "max_id" => id(c, 4)}) == names(c, [3, 2])
  end

  test "since_id keeps its distinct latest-window semantics", c do
    assert page(c.conn, %{"limit" => 2, "since_id" => id(c, 1)}) == names(c, [5, 4])
  end

  test "combined min_id and max_id preserve the adjacent bounded window", c do
    assert page(c.conn, %{"limit" => 2, "min_id" => id(c, 1), "max_id" => id(c, 5)}) ==
             names(c, [3, 2])
  end

  test "the real previous Link header advances to the next newer window", c do
    response = get(c.conn, "/api/v1/followed_tags", %{"limit" => 2, "min_id" => id(c, 0)})
    json_response_and_validate_schema(response, 200)
    [header] = get_resp_header(response, "link")
    [_, href] = Regex.run(~r/<([^>]+)>;\s*rel="prev"/, header)
    uri = URI.parse(href)
    path = uri.path <> if(uri.query, do: "?" <> uri.query, else: "")
    assert response_names(get(c.conn, path)) == names(c, [4, 3])
  end

  test "empty cursor extremes remain valid empty pages", c do
    assert page(c.conn, %{"min_id" => id(c, 5)}) == []
    assert page(c.conn, %{"max_id" => id(c, 0)}) == []
  end

  defp id(c, index), do: c.tags |> Enum.at(index) |> Map.fetch!(:id) |> to_string()
  defp names(c, indexes), do: Enum.map(indexes, &Enum.at(c.tags, &1).name)
  defp page(conn, params), do: conn |> get("/api/v1/followed_tags", params) |> response_names()

  defp response_names(conn) do
    conn |> json_response_and_validate_schema(200) |> Enum.map(& &1["name"])
  end
end

# end of followed_tag_cursor_contract_test.exs
