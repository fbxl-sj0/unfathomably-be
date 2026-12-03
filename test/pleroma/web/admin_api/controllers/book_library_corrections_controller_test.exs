# Project: Unfathomably admin API
# File: book_library_corrections_controller_test.exs
# Purpose: Exercise real route, scope, JSON and private-cache contracts.
# Responsibilities: Read/write separation and honest error/status handling.
# Does not exercise production accounts or remote federation endpoints.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.AdminAPI.BookLibraryCorrectionsControllerTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.BookShelfEntry
  alias Pleroma.BookShelfEntry.Corrections
  alias Pleroma.Repo

  import Pleroma.Factory

  setup do
    admin = insert(:user, is_admin: true, is_active: true, is_approved: true, is_confirmed: true)
    reader = insert(:user)

    entry =
      Repo.insert!(%BookShelfEntry{
        user_id: reader.id,
        book_uri: "https://books.example/books/#{reader.id}",
        shelf: "reading",
        progress: 42,
        progress_mode: "page",
        presentation: %{"title" => "Original"}
      })

    %{
      admin: admin,
      reader: reader,
      entry: entry,
      path: "/api/v1/pleroma/admin/book_library/entries/#{entry.id}"
    }
  end

  test "read scope returns a schema-valid private detail response", ctx do
    %{conn: conn} = oauth_access(["admin:read"], user: ctx.admin)
    conn = get(conn, ctx.path)
    detail = json_response_and_validate_schema(conn, 200)
    assert detail["entry_id"] == Integer.to_string(ctx.entry.id)
    assert detail["reader"]["id"] == ctx.reader.id
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
  end

  test "write scope processes actual JSON without touching reading state", ctx do
    %{conn: conn} = oauth_access(["admin:write"], user: ctx.admin)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> patch(
        ctx.path,
        Jason.encode!(%{
          expected_revision: Corrections.revision(ctx.entry),
          fields: %{title: "Corrected"}
        })
      )

    detail = json_response_and_validate_schema(conn, 200)
    assert detail["presentation"]["title"] == "Corrected"
    assert detail["progress"] == 42
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
  end

  test "read-only OAuth cannot correct an entry", ctx do
    %{conn: conn} = oauth_access(["admin:read"], user: ctx.admin)
    conn = json_patch(conn, ctx.path, body(ctx.entry))
    assert json_response(conn, 403)["error"]
    assert Repo.get!(BookShelfEntry, ctx.entry.id).presentation["title"] == "Original"
  end

  test "write-only OAuth does not grant private diagnostic reads", ctx do
    %{conn: conn} = oauth_access(["admin:write"], user: ctx.admin)
    assert json_response(get(conn, ctx.path), 403)["error"]
  end

  test "ordinary users and moderators do not gain correction power through scopes", ctx do
    for actor <- [ctx.reader, insert(:user, is_moderator: true, is_admin: false)] do
      %{conn: conn} = oauth_access(["admin:read", "admin:write"], user: actor)
      assert json_response(get(conn, ctx.path), 403)["error"]
      %{conn: write_conn} = oauth_access(["admin:read", "admin:write"], user: actor)
      assert json_response(json_patch(write_conn, ctx.path, body(ctx.entry)), 403)["error"]
    end
  end

  test "missing entry returns not-found rather than a successful empty editor", ctx do
    %{conn: conn} = oauth_access(["admin:read"], user: ctx.admin)
    conn = get(conn, "/api/v1/pleroma/admin/book_library/entries/#{ctx.entry.id + 1}")
    assert json_response_and_validate_schema(conn, 404)["error"]
  end

  test "a stale save returns conflict and preserves the newer entry", ctx do
    %{conn: conn} = oauth_access(["admin:write"], user: ctx.admin)
    stale = body(ctx.entry)
    Repo.update!(Ecto.Changeset.change(ctx.entry, progress: 43))
    assert json_response_and_validate_schema(json_patch(conn, ctx.path, stale), 409)["error"]
    assert Repo.get!(BookShelfEntry, ctx.entry.id).progress == 43
  end

  test "unknown fields and malformed revisions are explicit client errors", ctx do
    for data <- [
          %{expected_revision: "bad", fields: %{title: "No"}},
          %{expected_revision: Corrections.revision(ctx.entry), fields: %{shelf: "read"}}
        ] do
      %{conn: conn} = oauth_access(["admin:write"], user: ctx.admin)
      assert json_response(json_patch(conn, ctx.path, data), 400)
    end
  end

  test "unsupported legacy metadata returns a schema-valid error", ctx do
    Repo.query!("UPDATE book_shelf_entries SET presentation = $1::text::jsonb WHERE id = $2", [
      Jason.encode!([]),
      ctx.entry.id
    ])

    %{conn: conn} = oauth_access(["admin:read"], user: ctx.admin)
    assert json_response_and_validate_schema(get(conn, ctx.path), 422)["error"]
  end

  defp body(entry) do
    %{expected_revision: Corrections.revision(entry), fields: %{title: "Corrected"}}
  end

  defp json_patch(conn, path, data) do
    conn
    |> put_req_header("content-type", "application/json")
    |> patch(path, Jason.encode!(data))
  end
end

# End of book_library_corrections_controller_test.exs.
