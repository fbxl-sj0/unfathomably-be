# Unfathomably account search continuation tests
# File: account_search_pagination_test.exs
# Purpose: exercise real account pages, continuation links and invalid bounds.
# These tests use local fixtures, not external resolvers or production accounts.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.AccountSearchPaginationTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.User

  import Mock
  import Pleroma.Factory

  setup do
    oauth_access(["read:accounts"])
  end

  test "continuation visits every followed account without repeats", %{conn: conn, user: user} do
    accounts =
      for index <- 1..5 do
        account = insert(:user, nickname: "pagefixture#{index}", name: "Page Fixture")
        assert {:ok, _follower, _followed} = User.follow(user, account)
        account
      end

    first = get(conn, "/api/v1/accounts/search", %{q: "pagefixture", limit: 2, following: true})
    first_accounts = json_response_and_validate_schema(first, :ok)
    next = link(first, "next")
    next_query = next |> URI.parse() |> Map.fetch!(:query) |> Plug.Conn.Query.decode()
    assert next_query["q"] == "pagefixture"
    assert next_query["following"] == "true"
    assert next_query["limit"] == "2"
    assert next_query["offset"] == "2"

    second = get(conn, request_path(next))
    second_accounts = json_response_and_validate_schema(second, :ok)
    assert link(second, "prev") |> URI.parse() |> Map.fetch!(:query) =~ "offset=0"

    third = get(conn, request_path(link(second, "next")))
    third_accounts = json_response_and_validate_schema(third, :ok)
    assert link(third, "next") == nil
    assert link(third, "prev") != nil
    assert Enum.map([first_accounts, second_accounts, third_accounts], &length/1) == [2, 2, 1]

    ids = Enum.map(first_accounts ++ second_accounts ++ third_accounts, & &1["id"])
    assert length(Enum.uniq(ids)) == 5
    assert Enum.sort(ids) == Enum.sort(Enum.map(accounts, &to_string(&1.id)))
  end

  test "negative, malformed and out-of-range offsets are client errors", %{conn: conn} do
    for offset <- ["-1", "invalid", "9223372036854775808"] do
      conn
      |> get("/api/v1/accounts/search", %{q: "pagefixture", offset: offset})
      |> json_response_and_validate_schema(:bad_request)
    end

    for limit <- [0, -1] do
      conn
      |> get("/api/v1/accounts/search", %{q: "pagefixture", limit: limit})
      |> json_response_and_validate_schema(:bad_request)
    end
  end

  test "oversized positive limits remain compatible but are capped before searching", %{
    conn: conn
  } do
    with_mock User, [:passthrough],
      search: fn query, options ->
        assert query == "pagefixture"
        assert Keyword.fetch!(options, :limit) == 40
        []
      end do
      assert conn
             |> get("/api/v1/accounts/search", %{q: "pagefixture", limit: 1000})
             |> json_response_and_validate_schema(:ok) == []
    end
  end

  test "identical search ranks have a deterministic final account order" do
    accounts =
      for index <- 1..3 do
        insert(:user, nickname: "rankfixture#{index}", name: "Identical Rank Fixture")
      end

    ids =
      "Identical Rank Fixture"
      |> User.search(limit: 3)
      |> Enum.map(& &1.id)

    assert ids == Enum.sort(Enum.map(accounts, & &1.id), :desc)
  end

  defp link(conn, relation) do
    case get_resp_header(conn, "link") do
      [header] ->
        case Regex.run(~r/<([^>]+)>; rel="#{relation}"/, header) do
          [_, url] -> url
          nil -> nil
        end

      [] ->
        nil
    end
  end

  defp request_path(url) do
    uri = URI.parse(url)
    uri.path <> "?" <> uri.query
  end
end

# end of account_search_pagination_test.exs
