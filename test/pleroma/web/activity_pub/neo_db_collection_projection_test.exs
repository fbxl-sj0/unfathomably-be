# Project: Unfathomably tests
# File: neo_db_collection_projection_test.exs
# Purpose: Qualify bounded cultural collection views against the actual cache.
# Responsibilities: Order, typed aliases, public visibility and no-write guarantees.
# This file does not impersonate stock NeoDB or contact public peers.

defmodule Pleroma.Web.ActivityPub.NeoDBCollectionProjectionTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NeoDBCollectionProjection, as: Projection

  @public "https://www.w3.org/ns/activitystreams#Public"
  @owner "https://culture.example/users/reader"
  @collection "https://culture.example/collections/fixture"

  test "mixed catalogue types and unknown references retain member order" do
    book = catalog("book/one", "Edition", "A book")
    film = catalog("movie/two", "Movie", "A film")
    missing = "https://culture.example/game/missing"
    result = view(%{"orderedItems" => members([film.data["id"], missing, book.data["id"]])})

    assert Enum.map(result["collection_items"], & &1["url"]) == [
             film.data["id"],
             missing,
             book.data["id"]
           ]

    assert Enum.map(result["collection_items"], & &1["catalog_type"]) == ["Movie", nil, "Edition"]
    assert result["collection_items_complete"]
    assert result["collection_pending_items"] == 1
  end

  test "leading NeoDB aliases resolve a cached typed catalogue item" do
    item = catalog("movie/one", "Movie", "Arrival")
    alias_url = String.replace(item.data["id"], "/movie/", "/~neodb~/movie/")
    result = view(%{"items" => members([alias_url])})

    assert [%{"url" => ^alias_url, "catalog_url" => canonical, "title" => "Arrival"}] =
             result["collection_items"]

    assert canonical == item.data["id"]
  end

  test "canonical catalogue references can resolve an ActivityPub alias in the cache" do
    catalog("~neodb~/movie/reverse", "Movie", "Reverse alias")
    result = view(%{"items" => members(["https://culture.example/movie/reverse"])})
    assert [%{"title" => "Reverse alias", "catalog_type" => "Movie"}] = result["collection_items"]
  end

  test "catalogue normalization does not rewrite another origin or a later path segment" do
    assert Projection.canonical_catalog_url("https://other.example/~neodb~/movie/one?q=1#part") ==
             "https://other.example/movie/one?q=1#part"

    assert Projection.canonical_catalog_url("https://culture.example/users/~neodb~/movie") ==
             "https://culture.example/users/~neodb~/movie"
  end

  test "private cached metadata is indistinguishable from missing metadata" do
    hidden = catalog("movie/private", "Movie", "Private title", %{"to" => [@owner], "cc" => []})
    result = view(%{"items" => members([hidden.data["id"]])})

    assert [%{"title" => nil, "catalog_type" => nil, "cover_url" => nil, "resolved" => false}] =
             result["collection_items"]

    assert result["collection_pending_items"] == 1
  end

  test "conflicting typed aliases stay unresolved" do
    canonical = catalog("movie/conflict", "Movie", "Film")
    alias_url = "https://culture.example/~neodb~/movie/conflict"
    catalog("~neodb~/movie/conflict", "Edition", "Not a film")
    result = view(%{"items" => members([alias_url])})
    assert [%{"resolved" => false, "catalog_url" => url}] = result["collection_items"]
    assert url == canonical.data["id"]
  end

  test "an explicitly empty collection is different from an unfetched collection" do
    assert view(%{"items" => [], "totalItems" => 0})["collection_items_complete"]
    refute view(%{"totalItems" => 0})["collection_items_complete"]
  end

  test "public owned cached collection roots supply received members" do
    item = catalog("game/one", "Game", "A game")
    store(collection(%{"items" => members([item.data["id"]]), "to" => [@public]}))
    assert [%{"title" => "A game"}] = view(%{})["collection_items"]
  end

  test "a cached root with a different owner cannot supply collection members" do
    store(
      collection(%{
        "items" => members(["https://culture.example/movie/hidden"]),
        "to" => [@public],
        "attributedTo" => "https://culture.example/users/other"
      })
    )

    result = view(%{})
    assert result["collection_items"] == []
    refute result["collection_items_complete"]
  end

  test "a cached public first page must belong to the same collection" do
    item = catalog("movie/page", "Movie", "Page item")

    page = %{
      "id" => @collection <> "/page/1",
      "type" => "OrderedCollectionPage",
      "partOf" => @collection,
      "attributedTo" => @owner,
      "to" => [@public],
      "orderedItems" => members([item.data["id"]])
    }

    store(page)
    result = view(%{"first" => page["id"], "totalItems" => 1})
    assert [%{"title" => "Page item"}] = result["collection_items"]
    assert result["collection_items_complete"]
  end

  test "cached public first pages can omit an owner when partOf matches" do
    item = catalog("movie/ownerless", "Movie", "Ownerless page item")

    page = %{
      "id" => @collection <> "/page/ownerless",
      "type" => "OrderedCollectionPage",
      "partOf" => @collection,
      "to" => [@public],
      "orderedItems" => members([item.data["id"]])
    }

    store(page)
    result = view(%{"first" => page["id"], "totalItems" => 1})
    assert [%{"title" => "Ownerless page item"}] = result["collection_items"]
    assert result["collection_items_complete"]
  end

  test "cached public first pages reject another owner" do
    item = catalog("movie/other-owner", "Movie", "Other owner's item")

    page = %{
      "id" => @collection <> "/page/other-owner",
      "type" => "OrderedCollectionPage",
      "partOf" => @collection,
      "attributedTo" => "https://culture.example/users/other",
      "to" => [@public],
      "orderedItems" => members([item.data["id"]])
    }

    store(page)
    result = view(%{"first" => page["id"], "totalItems" => 1})
    assert result["collection_items"] == []
    refute result["collection_items_complete"]
  end

  test "cached public first pages reject another origin" do
    item = catalog("movie/other-origin", "Movie", "Other origin's item")

    page = %{
      "id" => "https://other-culture.example/collections/page/1",
      "type" => "OrderedCollectionPage",
      "partOf" => @collection,
      "attributedTo" => @owner,
      "to" => [@public],
      "orderedItems" => members([item.data["id"]])
    }

    store(page)
    result = view(%{"first" => page["id"], "totalItems" => 1})
    assert result["collection_items"] == []
    refute result["collection_items_complete"]
  end

  test "private or unrelated cached first pages cannot leak members" do
    page = %{
      "id" => @collection <> "/page/private",
      "type" => "OrderedCollectionPage",
      "partOf" => @collection,
      "to" => [@owner],
      "cc" => [],
      "items" => members(["https://culture.example/movie/secret"])
    }

    store(page)
    assert view(%{"first" => page["id"]})["collection_items"] == []

    store(
      Map.merge(page, %{
        "id" => @collection <> "/page/wrong",
        "partOf" => "https://culture.example/collections/other",
        "to" => [@public]
      })
    )

    assert view(%{"first" => @collection <> "/page/wrong"})["collection_items"] == []
  end

  test "an embedded page with a next link remains a partial snapshot" do
    page = %{
      "type" => "OrderedCollectionPage",
      "items" => members(["https://culture.example/movie/one"]),
      "next" => @collection <> "/page/2"
    }

    result = view(%{"first" => page})
    assert length(result["collection_items"]) == 1
    refute result["collection_items_complete"]
  end

  test "malformed withRegardTo values do not acquire fabricated identities" do
    result =
      view(%{
        "items" => [
          %{"withRegardTo" => %{"id" => "https://culture.example/movie/one"}},
          %{"withRegardTo" => "javascript:alert(1)"}
        ]
      })

    assert result["collection_items"] == []
    refute result["collection_items_complete"]
  end

  test "snapshot bounds retain the first forty references without claiming completeness" do
    urls = Enum.map(1..41, &"https://culture.example/movie/#{&1}")
    result = view(%{"orderedItems" => members(urls), "totalItems" => 41})
    assert Enum.map(result["collection_items"], & &1["url"]) == Enum.take(urls, 40)
    assert result["collection_items_truncated"]
    refute result["collection_items_complete"]
  end

  test "metadata repair and collection browsing leave objects activities and jobs unchanged" do
    item = catalog("movie/legacy", "Movie", %{"text" => %{"plainText" => "Repaired title"}})
    counts = counts()
    result = view(%{"items" => members([item.data["id"]])})
    assert [%{"title" => "Repaired title"}] = result["collection_items"]
    assert counts() == counts
    assert Repo.get!(Object, item.id).data == item.data
  end

  test "one discovery page resolves many inline collections in one catalogue query" do
    item = catalog("movie/shared", "Movie", "Shared item")
    parent = self()
    handler = "collection-projection-" <> Ecto.UUID.generate()
    event = Keyword.get(Repo.config(), :telemetry_prefix, [:pleroma, :repo]) ++ [:query]

    :telemetry.attach(
      handler,
      event,
      fn _event, _measurements, metadata, owner ->
        if metadata.query =~ "objects", do: send(owner, {:projection_query, metadata.query})
      end,
      parent
    )

    try do
      rows = Enum.map(1..20, &row(%{"items" => members([item.data["id"]])}, "post/#{&1}"))
      assert map_size(Projection.load(rows)) == 20
      assert_received {:projection_query, _query}
      refute_received {:projection_query, _query}
    after
      :telemetry.detach(handler)
    end
  end

  defp counts do
    Enum.map([Object, Activity, Oban.Job], &Repo.aggregate(&1, :count, :id))
  end

  defp catalog(path, type, name, extra \\ %{}) do
    store(
      Map.merge(
        %{
          "id" => "https://culture.example/" <> path,
          "type" => type,
          "name" => name,
          "to" => [@public],
          "cc" => []
        },
        extra
      )
    )
  end

  # Note factories add an unrelated author and audience. Keep these cached wire
  # fixtures exact so visibility tests exercise the intended rejection reason.
  defp store(data), do: Repo.insert!(%Object{data: data})
  defp members(urls), do: Enum.map(urls, &%{"type" => "CollectionItem", "withRegardTo" => &1})

  defp collection(extra),
    do: Map.merge(%{"id" => @collection, "type" => "Collection", "attributedTo" => @owner}, extra)

  defp row(extra, suffix \\ "post/fixture") do
    {nil,
     %{
       data: %{
         "id" => "https://culture.example/" <> suffix,
         "to" => [@public],
         "relatedWith" => [collection(extra)]
       }
     }}
  end

  defp view(extra) do
    result = Projection.load([row(extra)])
    Map.fetch!(result, "https://culture.example/post/fixture")
  end
end

# end of neo_db_collection_projection_test.exs
