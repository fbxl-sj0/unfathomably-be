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
end

# end of reading_discovery_test.exs
