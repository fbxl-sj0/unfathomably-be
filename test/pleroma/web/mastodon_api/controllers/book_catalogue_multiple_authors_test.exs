# Unfathomably catalogue author-list regression tests
# File: book_catalogue_multiple_authors_test.exs
# Purpose: Exercise bounded co-author lists through real catalogue routes.
# Responsibilities: Create/edit/clear, legacy input and reference rejection.
# This file does not contact peers or mutate production libraries.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.BookCatalogueMultipleAuthorsTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.BookCatalogue

  @path "/api/v1/discovery/native-objects"

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    context = oauth_access(["write:statuses"])

    authors =
      Enum.map(1..2, fn number ->
        insert(:note,
          data: %{
            "id" => "https://books.example/authors/#{number}",
            "type" => "Author",
            "name" => "Author #{number}",
            "to" => ["https://www.w3.org/ns/activitystreams#Public"],
            "cc" => []
          }
        )
      end)

    Map.put(context, :authors, Enum.map(authors, & &1.data["id"]))
  end

  defp params(fields),
    do: %{
      "template" => "book_work",
      "title" => "Shared work",
      "content" => "A bibliography record.",
      "visibility" => "public",
      "fields" => fields
    }

  defp authenticated(context),
    do: context.conn |> recycle() |> assign(:user, context.user) |> assign(:token, context.token)

  test "creation and metadata edits retain every selected author", context do
    created =
      post(context.conn, @path, params(%{"author_uris" => context.authors})) |> json_response(200)

    assert created["catalogue_record"]["object"]["authors"] == context.authors
    id = created["catalogue_record"]["activity_id"]
    body = params(%{"author_uris" => context.authors}) |> Map.put("title", "Edited title")
    updated = put(authenticated(context), @path <> "/" <> id, body) |> json_response(200)
    assert updated["catalogue_record"]["object"]["authors"] == context.authors

    cleared =
      put(authenticated(context), @path <> "/" <> id, params(%{"author_uris" => []}))
      |> json_response(200)

    assert cleared["catalogue_record"]["object"]["authors"] == []
  end

  test "legacy single-author input remains usable", context do
    first = hd(context.authors)
    created = post(context.conn, @path, params(%{"author_uri" => first})) |> json_response(200)
    assert created["catalogue_record"]["object"]["authors"] == [first]
  end

  test "a legacy client cannot collapse a previously multi-author work", context do
    created =
      post(context.conn, @path, params(%{"author_uris" => context.authors})) |> json_response(200)

    record = created["catalogue_record"]

    response =
      put(
        authenticated(context),
        @path <> "/" <> record["activity_id"],
        params(%{"author_uri" => hd(context.authors)})
      )

    assert response.status in [400, 422]
    assert Object.get_by_ap_id(record["id"]).data["authors"] == context.authors
  end

  test "the model boundary rejects null references independently of request casting" do
    assert {:error, _} =
             BookCatalogue.validate(
               "books",
               %{"book_action" => "work", "author_uris" => [nil]},
               nil,
               []
             )
  end

  test "ambiguous, repeated, malformed and excessive lists are refused", context do
    fields = [
      %{"author_uri" => hd(context.authors), "author_uris" => context.authors},
      %{"author_uris" => [hd(context.authors), hd(context.authors)]},
      %{"author_uris" => [nil]},
      %{"author_uris" => ["javascript:alert(1)"]},
      %{"author_uris" => List.duplicate(hd(context.authors), 9)},
      %{"author_uris" => ["https://books.example/unknown"]}
    ]

    for field <- fields do
      assert post(authenticated(context), @path, params(field)).status in [400, 422]
    end
  end

  test "a cached private author cannot be exposed by a public work", context do
    private = insert(:note, data: %{"type" => "Author", "to" => [context.user.ap_id], "cc" => []})

    assert post(context.conn, @path, params(%{"author_uris" => [private.data["id"]]})).status in [
             400,
             422
           ]
  end
end

# end of book_catalogue_multiple_authors_test.exs
