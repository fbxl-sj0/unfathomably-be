# Project: Unfathomably tests
# File: neo_db_collection_page_chain_test.exs
# Purpose: Exercise received cultural page chains against the real object cache.
# Responsibilities: Order, bounded batched reads, completeness and private data.
# This file does not contact peers, publish activity or claim stock wire coverage.

defmodule Pleroma.Web.ActivityPub.NeoDBCollectionPageChainTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NeoDBCollectionProjection, as: Projection

  @public "https://www.w3.org/ns/activitystreams#Public"
  @owner "https://culture.example/users/reader"
  @collection "https://culture.example/collections/page-chain"

  test "received pages preserve order and complete counts across pages" do
    first = page("one", ["movie/first"], %{"next" => page_id("two")})
    page("two", ["book/second"], %{})

    result = view(%{"first" => first["id"], "totalItems" => 2})

    assert urls(result) == [catalog_id("movie/first"), catalog_id("book/second")]
    assert result["collection_items_complete"]
    refute result["collection_items_truncated"]
  end

  test "an embedded first page can continue through a received page" do
    page("two", ["movie/second"], %{})

    first = %{
      "type" => "OrderedCollectionPage",
      "orderedItems" => members(["movie/first"]),
      "next" => %{"id" => page_id("two")}
    }

    result = view(%{"first" => first, "totalItems" => "2"})
    assert length(urls(result)) == 2
    assert result["collection_items_complete"]
  end

  test "an inline root can continue through a received next page" do
    page("two", ["movie/second"], %{})

    result =
      view(%{
        "orderedItems" => members(["movie/first"]),
        "next" => page_id("two"),
        "totalItems" => 2
      })

    assert urls(result) == [catalog_id("movie/first"), catalog_id("movie/second")]
    assert result["collection_items_complete"]
  end

  test "a missing next page preserves the received prefix without claiming completeness" do
    first = page("one", ["movie/first"], %{"next" => page_id("missing")})
    result = view(%{"first" => first["id"], "totalItems" => 2})
    assert urls(result) == [catalog_id("movie/first")]
    refute result["collection_items_complete"]
    refute result["collection_items_truncated"]
  end

  for {label, override} <- [
        {"private recipients", %{"to" => [@owner], "cc" => []}},
        {"another collection", %{"partOf" => @collection <> "/other"}},
        {"another owner", %{"attributedTo" => @owner <> "/other"}},
        {"missing partOf", %{"partOf" => nil}}
      ] do
    test "a cached next page rejects #{label}" do
      first = page("one", ["movie/first"], %{"next" => page_id("two")})
      page("two", ["movie/private"], unquote(Macro.escape(override)))
      result = view(%{"first" => first["id"]})
      assert urls(result) == [catalog_id("movie/first")]
      refute result["collection_items_complete"]
    end
  end

  test "a cross-origin next page cannot supply received members" do
    foreign = "https://other.example/collections/page/2"
    first = page("one", ["movie/first"], %{"next" => foreign})

    store(%{
      "id" => foreign,
      "type" => "OrderedCollectionPage",
      "partOf" => @collection,
      "attributedTo" => @owner,
      "to" => [@public],
      "orderedItems" => members(["movie/private"])
    })

    result = view(%{"first" => first["id"]})
    assert urls(result) == [catalog_id("movie/first")]
    refute result["collection_items_complete"]
  end

  test "an embedded page with an explicit private audience cannot inherit publicity" do
    result =
      view(%{
        "first" => %{
          "type" => "OrderedCollectionPage",
          "audience" => @owner,
          "items" => members(["movie/private"])
        }
      })

    assert urls(result) == []
    refute result["collection_items_complete"]
  end

  test "cyclic pages do not repeat members or claim completeness" do
    first = page("one", ["movie/first"], %{"next" => page_id("two")})
    page("two", ["movie/second"], %{"next" => first["id"]})
    result = view(%{"first" => first["id"]})
    assert urls(result) == [catalog_id("movie/first"), catalog_id("movie/second")]
    refute result["collection_items_complete"]
  end

  test "page depth remains bounded even when every page is empty" do
    Enum.each(1..5, fn number ->
      extra = if number < 5, do: %{"next" => page_id(Integer.to_string(number + 1))}, else: %{}
      page(Integer.to_string(number), [], extra)
    end)

    result = view(%{"first" => page_id("1"), "totalItems" => 0})
    assert urls(result) == []
    refute result["collection_items_complete"]
    assert result["collection_items_truncated"]
  end

  test "the member budget applies to the entire chain rather than each page" do
    first_members = Enum.map(1..25, &"movie/#{&1}")
    second_members = Enum.map(26..50, &"movie/#{&1}")
    first = page("one", first_members, %{"next" => page_id("two")})
    page("two", second_members, %{})
    result = view(%{"first" => first["id"], "totalItems" => 50})
    assert urls(result) == Enum.map(1..40, &catalog_id("movie/#{&1}"))
    assert result["collection_items_truncated"]
    refute result["collection_items_complete"]
  end

  test "an authoritative empty final page is complete only with a matching total" do
    first = page("empty", [], %{})
    assert view(%{"first" => first["id"], "totalItems" => 0})["collection_items_complete"]
    refute view(%{"first" => first["id"], "totalItems" => 1})["collection_items_complete"]
  end

  test "unknown members remain pending across otherwise complete received pages" do
    first = page("one", ["movie/unknown"], %{"next" => page_id("two")})
    page("two", ["game/unknown"], %{})
    result = view(%{"first" => first["id"], "totalItems" => 2})
    assert result["collection_items_complete"]
    assert result["collection_pending_items"] == 2
    assert Enum.all?(result["collection_items"], &(!&1["resolved"]))
  end

  test "typed stock catalogue metadata can omit delivery fields" do
    store(%{"id" => catalog_id("movie/stock"), "type" => "Movie", "name" => "Stock title"})
    result = view(%{"items" => members(["movie/stock"])})
    assert [%{"title" => "Stock title", "resolved" => true}] = result["collection_items"]
  end

  for field <- ~w[to cc bto bcc audience] do
    test "an explicit private #{field} prevents catalogue metadata disclosure" do
      store(%{
        "id" => catalog_id("movie/private"),
        "type" => "Movie",
        "name" => "Private title",
        unquote(field) => [@owner]
      })

      result = view(%{"items" => members(["movie/private"])})

      assert [%{"title" => nil, "cover_url" => nil, "resolved" => false}] =
               result["collection_items"]
    end
  end

  test "empty metadata delivery fields are accepted only for catalogue types" do
    Enum.each([{"movie/metadata", "Movie"}, {"movie/post", "Note"}], fn {path, type} ->
      store(%{
        "id" => catalog_id(path),
        "type" => type,
        "name" => "A title",
        "to" => [],
        "cc" => [],
        "audience" => []
      })
    end)

    result = view(%{"items" => members(["movie/metadata", "movie/post"])})
    assert Enum.map(result["collection_items"], & &1["resolved"]) == [true, false]
  end

  test "multiple collection views share page batches and never publish or write" do
    first = page("one", ["movie/first"], %{"next" => page_id("two")})
    page("two", ["movie/second"], %{})
    store(%{"id" => catalog_id("movie/first"), "type" => "Movie", "name" => "First"})
    before_counts = Enum.map([Object, Activity, Oban.Job], &Repo.aggregate(&1, :count, :id))
    handler = "collection-page-batches-" <> Ecto.UUID.generate()
    event = Keyword.get(Repo.config(), :telemetry_prefix, [:pleroma, :repo]) ++ [:query]

    :telemetry.attach(
      handler,
      event,
      fn _event, _measurements, metadata, owner ->
        if metadata.query =~ "objects", do: send(owner, {:collection_page_query, metadata.query})
      end,
      self()
    )

    try do
      rows = Enum.map(1..20, &row(%{"first" => first["id"], "totalItems" => 2}, "post/#{&1}"))
      result = Projection.load(rows)
      assert map_size(result) == 20
      assert Enum.all?(Map.values(result), & &1["collection_items_complete"])

      # One root query, two shared page queries and one metadata query.
      assert_received {:collection_page_query, _query}
      assert_received {:collection_page_query, _query}
      assert_received {:collection_page_query, _query}
      assert_received {:collection_page_query, _query}
      refute_received {:collection_page_query, _query}
    after
      :telemetry.detach(handler)
    end

    assert Enum.map([Object, Activity, Oban.Job], &Repo.aggregate(&1, :count, :id)) ==
             before_counts
  end

  defp store(data), do: Repo.insert!(%Object{data: data})
  defp page_id(suffix), do: @collection <> "/page/" <> suffix
  defp catalog_id(path), do: "https://culture.example/" <> path
  defp members(paths), do: Enum.map(paths, &%{"withRegardTo" => catalog_id(&1)})

  defp page(suffix, paths, extra) do
    data =
      Map.merge(
        %{
          "id" => page_id(suffix),
          "type" => "OrderedCollectionPage",
          "partOf" => @collection,
          "attributedTo" => @owner,
          "to" => [@public],
          "orderedItems" => members(paths)
        },
        extra
      )

    store(data)
    data
  end

  defp row(extra, suffix) do
    {nil,
     %{
       data: %{
         "id" => "https://culture.example/" <> suffix,
         "to" => [@public],
         "relatedWith" => [
           Map.merge(
             %{"id" => @collection, "type" => "Collection", "attributedTo" => @owner},
             extra
           )
         ]
       }
     }}
  end

  defp view(extra),
    do:
      Map.fetch!(
        Projection.load([row(extra, "post/fixture")]),
        "https://culture.example/post/fixture"
      )

  defp urls(result), do: Enum.map(result["collection_items"], & &1["url"])
end

# end of neo_db_collection_page_chain_test.exs
