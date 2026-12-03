# Unfathomably library administration tests
# File: book_library_quality_controller_test.exs
# Exercise routed authorization, bounded scans, wire IDs and quiet diagnostics.
# Does not contact peers, modify real libraries or create production traffic.

defmodule Pleroma.Web.AdminAPI.BookLibraryQualityControllerTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Web.MastodonAPI.InstanceView

  import Pleroma.Factory

  @path "/api/v1/pleroma/admin/book_library/quality"

  setup do
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_token, user: admin, scopes: ["admin:read"])
    assert token.scopes == ["admin:read"]
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    {:ok, admin: admin, conn: conn}
  end

  test "empty libraries have a valid, uncached empty response", %{conn: conn} do
    response = get(conn, @path)
    body = json_response_and_validate_schema(response, 200)
    assert body["entries_checked"] == 0
    assert body["next_cursor"] == "0"
    assert body["issues"] == []
    assert body["duplicate_candidates"] == []
    refute body["has_more"]
    assert get_resp_header(response, "cache-control") == ["private, no-store"]
  end

  test "the feature is explicitly advertised" do
    assert "book_library_quality" in InstanceView.features()
  end

  test "anonymous clients are refused" do
    response = get(build_conn(), @path)
    assert response.status in [401, 403]
  end

  for {name, attrs} <- [{"ordinary user", []}, {"moderator", [is_moderator: true]}] do
    @attrs attrs
    test "an #{name} with an admin scope cannot inspect libraries" do
      user = insert(:user, @attrs)
      token = insert(:oauth_token, user: user, scopes: ["admin:read"])
      conn = build_conn() |> assign(:user, user) |> assign(:token, token)
      assert json_response(get(conn, @path), 403)
    end
  end

  test "an administrator also needs the read scope", %{admin: admin} do
    token = insert(:oauth_token, user: admin, scopes: ["read"])
    assert token.scopes == ["read"]
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    assert json_response(get(conn, @path), 403)
  end

  for {name, params} <- [
        {"zero limit", %{"limit" => "0"}},
        {"oversize limit", %{"limit" => "501"}},
        {"noninteger limit", %{"limit" => "1.5"}},
        {"negative cursor", %{"after_id" => "-1"}},
        {"cursor suffix", %{"after_id" => "1x"}},
        {"newline cursor", %{"after_id" => "1\n"}},
        {"overflow cursor", %{"after_id" => "9223372036854775808"}}
      ] do
    @params params
    test "rejects #{name} without a server error", %{conn: conn} do
      assert json_response(get(conn, @path, @params), 400)
    end
  end

  test "bigint cursors remain exact decimal text", %{conn: conn} do
    cursor = "9223372036854775807"
    body = json_response_and_validate_schema(get(conn, @path, %{"after_id" => cursor}), 200)
    assert body["next_cursor"] == cursor
    refute body["has_more"]
  end

  test "pages resume explicitly and do not reveal titles or book URIs", %{
    conn: conn,
    admin: admin
  } do
    first = entry(admin, "1", %{"isbn" => "bad", "title" => "PRIVATE BOOK TITLE"})
    second = entry(admin, "2", %{})
    before_entries = Repo.all(BookShelfEntry)
    before_counts = {Repo.aggregate(Activity, :count), Repo.aggregate(Notification, :count)}

    response = get(conn, @path, %{"limit" => "1"})
    body = json_response_and_validate_schema(response, 200)

    assert body["issues"] == [
             %{"entry_id" => to_string(first.id), "fields" => ["presentation.isbn"]}
           ]

    assert body["next_cursor"] == to_string(first.id)
    assert body["has_more"]
    refute response.resp_body =~ "PRIVATE BOOK TITLE"
    refute response.resp_body =~ first.book_uri

    next =
      json_response_and_validate_schema(
        get(conn, @path, %{"limit" => "1", "after_id" => body["next_cursor"]}),
        200
      )

    assert next["next_cursor"] == to_string(second.id)
    assert next["issues"] == []
    refute next["has_more"]
    assert Repo.all(BookShelfEntry) == before_entries

    assert {Repo.aggregate(Activity, :count), Repo.aggregate(Notification, :count)} ==
             before_counts
  end

  test "same-reader duplicates are review candidates, not automatic merges", %{
    conn: conn,
    admin: admin
  } do
    first = entry(admin, "first", %{"isbn" => "9780306406157"})
    second = entry(admin, "second", %{"isbn" => "0-306-40615-2"})
    _other_reader = entry(insert(:user), "other", %{"isbn" => "9780306406157"})
    body = json_response_and_validate_schema(get(conn, @path), 200)

    assert body["duplicate_candidates"] == [
             %{"entry_ids" => Enum.map([first.id, second.id], &to_string/1)}
           ]

    assert body["duplicate_scope"] == "same_reader_current_page"
    assert Repo.aggregate(BookShelfEntry, :count) == 3
  end

  defp entry(user, name, presentation) do
    Repo.insert!(%BookShelfEntry{
      user_id: user.id,
      book_uri: "https://books.invalid/#{name}",
      shelf: "read",
      presentation: presentation
    })
  end
end

# end of book_library_quality_controller_test.exs
