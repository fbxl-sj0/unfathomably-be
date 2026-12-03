# Unfathomably BE: account_cursor_termination_test.exs
# Purpose: Verify native staff-list exhaustion before client schema filtering.
# Responsibilities: Short/full/empty pages, cursor traversal and filter retention.
# Does not change staff permissions or add total-count/lookahead database work.

defmodule Pleroma.Web.MastodonAPI.Admin.AccountCursorTerminationTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  setup do
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)

    conn =
      build_conn()
      |> assign(:user, admin)
      |> assign(:token, token)

    %{conn: conn}
  end

  test "short admin pages omit next while preserving previous filters", %{conn: conn} do
    prefix = "native174_admin_short"
    users = fixture_users(prefix, 2)
    response = request_page(conn, prefix, 3)

    assert page_ids(response) == sorted_ids(users)
    refute pagination_link(response, "next")
    assert_filter_context(pagination_link(response, "prev"), prefix, 3)
  end

  test "full admin pages continue to their final short page exactly once", %{conn: conn} do
    prefix = "native174_admin_partial"
    users = fixture_users(prefix, 3)
    first = request_page(conn, prefix, 2)
    first_ids = page_ids(first)
    next = pagination_link(first, "next")

    assert first_ids == Enum.take(sorted_ids(users), 2)
    assert_filter_context(next, prefix, 2)

    last = get(conn, request_path(next))
    last_ids = page_ids(last)

    assert first_ids ++ last_ids == sorted_ids(users)
    assert length(Enum.uniq(first_ids ++ last_ids)) == 3
    refute pagination_link(last, "next")
    assert_filter_context(pagination_link(last, "prev"), prefix, 2)
  end

  test "empty filtered admin pages expose no pagination cursors", %{conn: conn} do
    response = request_page(conn, "native174_admin_empty", 2)

    assert page_ids(response) == []
    assert get_resp_header(response, "link") == []
  end

  test "exactly full terminal pages retain the legitimate empty-page probe", %{conn: conn} do
    prefix = "native174_admin_full"
    users = fixture_users(prefix, 2)
    first = request_page(conn, prefix, 2)
    next = pagination_link(first, "next")

    assert page_ids(first) == sorted_ids(users)
    assert_filter_context(next, prefix, 2)

    # Without another query or a total, an exactly full page cannot prove
    # exhaustion. Its one follow-up probe must be empty and have no cursors.
    terminal = get(conn, request_path(next))
    assert page_ids(terminal) == []
    assert get_resp_header(terminal, "link") == []
  end

  defp fixture_users(prefix, count) do
    for number <- 1..count, do: insert(:user, nickname: "#{prefix}_#{number}")
  end

  defp sorted_ids(users), do: users |> Enum.map(& &1.id) |> Enum.sort(:desc)

  defp request_page(conn, prefix, limit) do
    get(conn, "/api/v1/admin/accounts", %{
      "username" => prefix,
      "limit" => Integer.to_string(limit),
      "local" => "true",
      "active" => "true"
    })
  end

  defp page_ids(response) do
    response
    |> json_response_and_validate_schema(200)
    |> Enum.map(& &1["id"])
  end

  defp pagination_link(response, relation) do
    links = response |> get_resp_header("link") |> Enum.join(", ")

    case Regex.run(~r/<([^>]+)>;\s*rel="#{relation}"/, links) do
      [_, url] -> url
      _ -> nil
    end
  end

  defp assert_filter_context(url, prefix, limit) do
    assert is_binary(url)
    query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

    assert query["username"] == prefix
    assert query["limit"] == Integer.to_string(limit)
    assert query["local"] == "true"
    assert query["active"] == "true"
  end

  defp request_path(url) do
    uri = URI.parse(url)
    assert uri.path == "/api/v1/admin/accounts"
    assert is_binary(uri.query)
    uri.path <> "?" <> uri.query
  end
end

# end of account_cursor_termination_test.exs
