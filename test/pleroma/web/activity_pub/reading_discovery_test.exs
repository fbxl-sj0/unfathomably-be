# Project: Unfathomably
# File: reading_discovery_test.exs
# Purpose: Keep received reading activity public, distinct and fully pageable.
# Responsibilities: Exercise BookWyrm compatibility shapes and current audiences.
# This file does not fetch remote books, publish activity or change live shelves.

defmodule Pleroma.Web.ActivityPub.ReadingDiscoveryTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ReadingDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"
  @book "https://books.example/book/1"

  defp reading(user, data) do
    object =
      insert(:note,
        user: user,
        data: Map.merge(%{"type" => "Article", "name" => nil, "inReplyToBook" => @book}, data)
      )

    activity = insert(:note_activity, user: user, note: object, local: user.local)
    {activity, object}
  end

  test "untitled compatibility objects retain their semantic reading kind" do
    user = insert(:user, local: false)

    expected =
      for {data, kind, title} <- [
            {%{"type" => "Article"}, "review", "Book review"},
            {%{"type" => "Note"}, "comment", "Book comment"},
            {%{"type" => "Note", "quote" => "A passage"}, "quotation", "Book quotation"},
            {%{"type" => "Note", "rating" => 0}, "rating", "Book rating"},
            {%{"type" => "Review"}, "review", "Book review"},
            {%{"type" => "Shelf"}, "shelf", "Reading shelf"},
            {%{"type" => "BookList"}, "book_list", "Book list"}
          ] do
        {_activity, object} = reading(user, data)
        {object.data["id"], kind, title}
      end

    result = ReadingDiscovery.search(%{"limit" => 20})
    assert length(result.items) == length(expected)

    for {id, kind, title} <- expected do
      item = Enum.find(result.items, &(&1.id == id))
      assert item.kind == kind
      assert item.title == title
    end
  end

  test "small pages do not lose unnamed reviews after pagination" do
    user = insert(:user)
    objects = for _ <- 1..3, do: reading(user, %{}) |> elem(1)
    first = ReadingDiscovery.search(%{"limit" => 2})
    assert length(first.items) == 2
    assert first.has_more
    assert first.next_offset == 2
    second = ReadingDiscovery.search(%{"limit" => 2, "offset" => first.next_offset})
    assert length(second.items) == 1
    refute second.has_more

    assert Enum.sort(Enum.map(first.items ++ second.items, & &1.id)) ==
             Enum.sort(Enum.map(objects, & &1.data["id"]))
  end

  test "rating and review filters are applied before pagination" do
    user = insert(:user)
    {_activity, review} = reading(user, %{"type" => "Article", "name" => "Written review"})

    {_activity, rating} =
      reading(user, %{"type" => "Rating", "name" => "Star rating", "rating" => 4})

    {_activity, note_rating} =
      reading(user, %{"type" => "Note", "name" => "Rated note", "rating" => 3})

    reading(user, %{"type" => "Note", "name" => "Book comment"})

    assert [review_item] = ReadingDiscovery.search(%{"kind" => "review", "limit" => 1}).items
    assert review_item.id == review.data["id"]
    assert review_item.kind == "review"

    assert [rating_item] = ReadingDiscovery.search(%{"kind" => "rating", "limit" => 1}).items
    assert rating_item.id == note_rating.data["id"]
    assert rating_item.kind == "rating"

    assert length(ReadingDiscovery.search(%{"kind" => "rating"}).items) == 2
    assert length(ReadingDiscovery.search(%{"kind" => "unknown"}).items) == 4

    assert rating.data["id"] in Enum.map(
             ReadingDiscovery.search(%{"kind" => "rating"}).items,
             & &1.id
           )

    assert ReadingDiscovery.search(%{}).capabilities.reading_filters == ["review", "rating"]
  end

  test "duplicate Create envelopes do not consume distinct reading slots" do
    user = insert(:user)
    {_activity, first} = reading(user, %{"name" => "First"})
    {_activity, second} = reading(user, %{"name" => "Second"})
    for _ <- 1..4, do: insert(:note_activity, user: user, note: second)
    result = ReadingDiscovery.search(%{"limit" => 2})

    assert Enum.sort(Enum.map(result.items, & &1.id)) ==
             Enum.sort([first.data["id"], second.data["id"]])

    refute result.has_more
  end

  test "old public Creates cannot expose reading objects made private" do
    user = insert(:user)

    for type <- ["Article", "Shelf"] do
      {_activity, object} = reading(user, %{"type" => type, "name" => "Private reading"})

      object
      |> Ecto.Changeset.change(data: Map.merge(object.data, %{"to" => [user.ap_id], "cc" => []}))
      |> Repo.update!()
    end

    assert ReadingDiscovery.search(%{}).items == []
  end

  test "a non-public envelope is not made discoverable by a public object" do
    user = insert(:user)
    {activity, _object} = reading(user, %{"name" => "Non-public delivery"})

    activity
    |> Ecto.Changeset.change(
      recipients: [user.ap_id],
      data: Map.merge(activity.data, %{"to" => [user.ap_id], "cc" => []})
    )
    |> Repo.update!()

    assert ReadingDiscovery.search(%{}).items == []
  end

  test "current public audiences accept both arrays and scalar recipient forms" do
    user = insert(:user)

    expected =
      for audience <- [
            %{"to" => [@public], "cc" => []},
            %{"to" => [], "cc" => [@public]},
            %{"to" => @public, "cc" => []},
            %{"to" => [], "cc" => @public}
          ] do
        {_activity, object} = reading(user, %{"name" => "Public reading"})

        object
        |> Ecto.Changeset.change(data: Map.merge(object.data, audience))
        |> Repo.update!()

        object.data["id"]
      end

    assert Enum.sort(Enum.map(ReadingDiscovery.search(%{}).items, & &1.id)) ==
             Enum.sort(expected)
  end

  test "retains spoiler warnings and does not invent an uncached book title" do
    user = insert(:user)

    reading(user, %{
      "name" => "An opinion, not the book title",
      "summary" => "Ending spoilers",
      "content" => "<p>The ending.</p>",
      "sensitive" => true,
      "rating" => 3
    })

    assert [item] = ReadingDiscovery.search(%{}).items
    assert item.sensitive
    assert item.content_warning == "Ending spoilers"
    assert item.summary == "The ending."
    assert item.book_url == @book
    assert item.book == nil
    assert item.rating == 3.0
  end

  test "exposes valid remote ISBNs but not malformed edition identifiers" do
    user = insert(:user, local: false)
    book = insert(:note, user: user)

    book =
      book
      |> Ecto.Changeset.change(
        data:
          Map.merge(book.data, %{
            "type" => "Edition",
            "title" => "A catalogue edition",
            "isbn10" => "0-306-40615-2",
            "isbn13" => "9780306406157"
          })
      )
      |> Repo.update!()

    reading(user, %{"inReplyToBook" => book.data["id"]})

    assert [item] = ReadingDiscovery.search(%{}).items
    assert item.book.isbn_10 == "0-306-40615-2"
    assert item.book.isbn_13 == "9780306406157"

    book
    |> Ecto.Changeset.change(
      data:
        Map.merge(book.data, %{
          "isbn10" => "0-306-40615-3",
          "isbn13" => "9780306406158",
          "oclcNumber" => "123456789",
          "asin" => "B00A1B2C3D",
          "aasin" => "B00Z9Y8X7W",
          "isfdb" => "54321"
        })
    )
    |> Repo.update!()

    assert [item] = ReadingDiscovery.search(%{}).items
    assert item.book.isbn_10 == nil
    assert item.book.isbn_13 == nil
    assert item.book.oclc_number == "123456789"
    assert item.book.asin == "B00A1B2C3D"
    assert item.book.aasin == "B00Z9Y8X7W"
    assert item.book.isfdb == "54321"
  end

  test "empty collection snapshots do not hide later membership changes" do
    user = insert(:user)

    {_activity, object} =
      reading(user, %{
        "type" => "Shelf",
        "orderedItems" => [],
        "items" => [],
        "_unfathomably_reading_members" => [
          %{
            "id" => "https://books.example/shelf/items/2",
            "book" => "https://books.example/book/2"
          },
          %{"id" => "https://books.example/shelf/items/1", "book" => @book}
        ]
      })

    assert [shelf] = ReadingDiscovery.search(%{}).items
    assert shelf.id == object.data["id"]
    assert shelf.known_item_count == 2
    assert shelf.book_urls == ["https://books.example/book/2", @book]
  end

  test "projects cached BookWyrm SeriesBook records onto a referenced Work" do
    user = insert(:user, local: false)
    work_url = "https://books.example/work/series-work"
    series_url = "https://books.example/series/example-series"
    entry_url = "https://books.example/seriesbook/example-entry"

    insert(:note,
      user: user,
      data: %{
        "id" => work_url,
        "type" => "Work",
        "title" => "A Work in a Series",
        "seriesBooks" => [entry_url]
      }
    )

    insert(:note,
      user: user,
      data: %{"id" => series_url, "type" => "Series", "name" => "The Example Series"}
    )

    insert(:note,
      user: user,
      data: %{
        "id" => entry_url,
        "type" => "SeriesBook",
        "book" => work_url,
        "series" => series_url,
        "seriesNumber" => "1"
      }
    )

    reading(user, %{"inReplyToBook" => work_url})

    assert [item] = ReadingDiscovery.search(%{}).items

    assert [%{url: ^series_url, title: "The Example Series", position: "1"}] =
             item.book.series_entries
  end
end

# end of reading_discovery_test.exs
