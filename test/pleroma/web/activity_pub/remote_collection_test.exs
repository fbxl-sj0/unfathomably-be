# Project: Unfathomably ActivityPub Test Suite
# --------------------------------------------
#
# File: remote_collection_test.exs
#
# Purpose:
#
#     Prove remote collection traversal stays bounded, cycle-safe, and
#     tolerant of mixed collection member representations.
#
# Responsibilities:
#
#     * cover mixed inline and URL entries
#     * cover same-origin pagination and cycles
#     * cover exact and bounded fallback counts
#
# This file intentionally does NOT contain:
#
#     * live network requests
#     * object ingestion assertions
#     * actor authorization tests

defmodule Pleroma.Web.ActivityPub.RemoteCollectionTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.RemoteCollection

  @root "https://forum.example/groups/books/moderators"
  @page "https://forum.example/groups/books/moderators?page=1"
  @first "https://forum.example/users/alice"
  @second "https://remote.example/users/bob"
  @third "https://forum.example/users/carol"

  test "collects mixed entries across same-origin pages without nulls or cycles" do
    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn
        @root ->
          {:ok,
           %{
             "id" => @root,
             "type" => "OrderedCollection",
             "orderedItems" => [@first, @second, nil, false],
             "first" => @page
           }}

        @page ->
          {:ok,
           %{
             "id" => @page,
             "type" => "OrderedCollectionPage",
             "items" => [@first, @third],
             "next" => @root
           }}
      end do
      assert {:ok, [@first, @second, @third]} =
               RemoteCollection.fetch(@root, max_items: 10, max_pages: 4)

      assert {:ok, 3} = RemoteCollection.count(@root, max_items: 10, max_pages: 4)
    end
  end

  test "refetches a cross-origin embedded member before trusting its fields" do
    embedded = %{"id" => @second, "preferredUsername" => "forged"}
    canonical = %{"id" => @second, "preferredUsername" => "bob"}

    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn @root ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => [embedded]}}
      end,
      fetch_and_contain_remote_object_from_id: fn @second -> {:ok, canonical} end do
      assert {:ok, [^canonical]} = RemoteCollection.fetch(@root)
    end
  end

  test "uses an exact advertised count without traversing a cross-origin page" do
    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn
        @root ->
          {:ok,
           %{
             "id" => @root,
             "type" => "OrderedCollection",
             "totalItems" => "27",
             "first" => "https://attacker.example/collection"
           }}
      end do
      assert {:ok, 27} = RemoteCollection.count(@root)
    end
  end

  test "does not report a page-limited traversal as an exact count" do
    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn
        @root ->
          {:ok,
           %{
             "id" => @root,
             "type" => "OrderedCollection",
             "first" => @page
           }}
      end do
      assert {:error, :collection_too_large} =
               RemoteCollection.count(@root, max_items: 10, max_pages: 1)
    end
  end

  test "complete-snapshot callers reject item truncation without changing preview behavior" do
    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn @root ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => [@first, @second]}}
      end do
      assert {:ok, [@first]} = RemoteCollection.fetch(@root, max_items: 1)

      assert {:error, :collection_too_large} =
               RemoteCollection.fetch(@root, max_items: 1, require_complete: true)
    end
  end

  test "complete-snapshot callers reject page truncation but accept authoritative empty roots" do
    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn @root ->
        {:ok, %{"type" => "OrderedCollection", "first" => @page}}
      end do
      assert {:error, :collection_too_large} =
               RemoteCollection.fetch(@root, max_pages: 1, require_complete: true)
    end

    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn @root ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => []}}
      end do
      assert {:ok, []} = RemoteCollection.fetch(@root, require_complete: true)
    end
  end

  test "embedded snapshots follow inline pages without fetching transport links" do
    root = %{
      "type" => "OrderedCollection",
      "first" => %{"type" => "OrderedCollectionPage", "id" => @page, "items" => [@first]}
    }

    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn _ -> flunk("Unexpected embedded fetch") end do
      assert {:ok, [@first]} = RemoteCollection.from_embedded(root, @root, require_complete: true)

      assert {:error, :collection_incomplete} =
               RemoteCollection.from_embedded(Map.put(root, "next", @page <> "&page=2"), @root,
                 require_complete: true
               )
    end
  end

  test "embedded snapshots reduce cross-origin members to references without fetching" do
    root = %{
      "type" => "OrderedCollection",
      "orderedItems" => [%{"id" => @second, "preferredUsername" => "forged"}]
    }

    with_mock Fetcher,
      fetch_and_contain_remote_collection_from_id: fn _ ->
        flunk("Unexpected collection fetch")
      end,
      fetch_and_contain_remote_object_from_id: fn _ -> flunk("Unexpected member fetch") end do
      assert {:ok, [@second]} = RemoteCollection.from_embedded(root, @root)
    end
  end

  test "malformed membership cannot certify a complete empty snapshot" do
    for items <- [nil, "invalid", [nil], [%{}]] do
      assert {:error, :collection_incomplete} =
               RemoteCollection.from_embedded(
                 %{"type" => "OrderedCollection", "orderedItems" => items},
                 @root,
                 require_complete: true
               )
    end

    assert {:error, :collection_incomplete} =
             RemoteCollection.from_embedded(
               %{"type" => "OrderedCollection", "totalItems" => 1},
               @root,
               require_complete: true
             )
  end
end

# end of remote_collection_test.exs
