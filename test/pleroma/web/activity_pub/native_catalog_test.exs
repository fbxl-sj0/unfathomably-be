# Unfathomably BE Test Suite
# --------------------------
#
# File: native_catalog_test.exs
#
# Purpose:
#   Verify bounded metadata catalog normalization for Worlds authoring.
#
# Responsibilities:
#   - prove music and cultural results become editable drafts
#   - retain actual book work/edition types through the batch lookup
#   - retain provider provenance without downloading remote media
#
# This file intentionally does not contact live metadata providers.

defmodule Pleroma.Web.ActivityPub.NativeCatalogTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Tesla.Mock

  alias Pleroma.Web.ActivityPub.NativeCatalog

  test "maps MusicBrainz recordings into bounded audio draft candidates" do
    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://musicbrainz.org/ws/2/recording?")

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "recordings" => [
              %{
                "artist-credit" => [%{"name" => "Alice Example"}],
                "first-release-date" => "2026-07-21",
                "genres" => [%{"name" => "ambient"}],
                "id" => "11111111-2222-4333-8444-555555555555",
                "releases" => [%{"title" => "Signals"}],
                "title" => "Antenna Song"
              }
            ]
          })
      }
    end)

    assert {:ok, [candidate]} = NativeCatalog.search("audio", "antenna unique 20260721")
    assert candidate.provider == "musicbrainz"
    assert candidate.title == "Antenna Song"

    assert candidate.source_url ==
             "https://musicbrainz.org/recording/11111111-2222-4333-8444-555555555555"

    assert candidate.fields["artist"] == "Alice Example"
    assert candidate.fields["album"] == "Signals"
    assert candidate.fields["release_date"] == "2026-07-21"
    assert candidate.fields["genres"] == "ambient"
  end

  test "drops provider text containing NUL before returning candidates" do
    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://musicbrainz.org/ws/2/recording?")

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "recordings" => [
              %{
                "id" => "11111111-2222-4333-8444-555555555555",
                "title" => "Unsafe" <> <<0>> <> " title"
              },
              %{
                "artist-credit" => [%{"name" => "Unsafe" <> <<0>> <> " artist"}],
                "first-release-date" => "2026-07-21",
                "genres" => [%{"name" => "Ambient" <> <<0>> <> " noise"}],
                "id" => "22222222-3333-4444-8555-666666666666",
                "releases" => [%{"title" => "Unsafe" <> <<0>> <> " album"}],
                "title" => "Safe Recording"
              }
            ]
          })
      }
    end)

    assert {:ok, [candidate]} =
             NativeCatalog.search("audio", "nul provider text unique 20261023")

    assert candidate.title == "Safe Recording"
    assert candidate.subtitle == "2026-07-21"
    assert candidate.fields == %{"release_date" => "2026-07-21"}
  end

  test "maps configured NeoDB results into federatable culture draft candidates" do
    clear_config([:native_discovery, :neodb_indexes], ["https://culture.example"])

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://culture.example/api/catalog/search?")

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "count" => 1,
            "data" => [
              %{
                "brief" => "A film from the configured cultural catalog.",
                "category" => "movie",
                "credits" => [%{"name" => "Alice Director"}],
                "display_title" => "Signal Fire",
                "url" => "/movie/signal-fire",
                "uuid" => "11111111-2222-4333-8444-555555555555"
              }
            ]
          })
      }
    end)

    assert {:ok, [candidate]} =
             NativeCatalog.search("culture", "signal fire unique 20260803", "film")

    assert candidate.provider == "neodb"
    assert candidate.title == "Signal Fire"
    assert candidate.reference_url == "https://culture.example/movie/signal-fire"
    assert candidate.fields == %{"category" => "film"}
  end

  test "keeps only checksum-valid ISBN values from Open Library" do
    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://openlibrary.org/search.json?")

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "docs" => [
              %{
                "isbn" => ["0-306-40615-3", "0-306-40615-2"],
                "key" => "/works/OL1000001W",
                "title" => "Checksum Fallback"
              },
              %{
                "isbn" => ["979-10-90636-07-1"],
                "key" => "/works/OL1000002W",
                "title" => "Assigned 979 Range"
              }
            ]
          })
      }
    end)

    assert {:ok, [fallback, assigned_979]} =
             NativeCatalog.search("books", "isbn checksum unique 20260808")

    assert fallback.fields["isbn"] == "0306406152"
    assert assigned_979.fields["isbn"] == "9791090636071"
  end

  test "an ISBN lookup links to its matching edition or the work, not another edition" do
    mock(fn %{method: :get, url: url} ->
      assert URI.decode_query(URI.parse(url).query)["q"] == "9780306406157"

      %Tesla.Env{
        status: 200,
        body:
          Jason.encode!(%{
            "docs" => [
              %{
                "editions" => %{
                  "docs" => [
                    %{"isbn" => ["9791090636071"], "key" => "/books/OL1000001M"},
                    %{"isbn" => ["9780306406157"], "key" => "/books/OL1000002M"}
                  ]
                },
                "isbn" => ["9780306406157"],
                "key" => "/works/OL1000001W",
                "title" => "Matching Edition"
              },
              %{
                "editions" => %{
                  "docs" => [%{"isbn" => ["9791090636071"], "key" => "/books/OL1000003M"}]
                },
                "isbn" => ["9780306406157"],
                "key" => "/works/OL1000002W",
                "title" => "Work Only"
              },
              %{
                "isbn" => ["9791090636071"],
                "key" => "/works/OL1000003W",
                "title" => "Unrelated Work"
              }
            ]
          })
      }
    end)

    assert {:ok, [matching, work_only]} = NativeCatalog.search("books", "978-0-306-40615-7")
    assert matching.source_url == "https://openlibrary.org/books/OL1000002M"
    assert matching.book_kind == "edition"
    assert matching.fields["isbn"] == "9780306406157"
    assert work_only.source_url == "https://openlibrary.org/works/OL1000002W"
    assert work_only.book_kind == "work"
    assert work_only.fields["isbn"] == "9780306406157"
  end

  test "rejects invalid UTF-8 before trimming a catalog query" do
    assert {:error, :invalid_query} = NativeCatalog.search("books", <<255>>)
  end

  test "connected culture discovery failures are not reported as an empty catalog" do
    with_mock Pleroma.Web.ActivityPub.NativeDiscovery,
      search: fn _params -> raise RuntimeError, "catalog unavailable" end do
      assert {:error, :provider_unavailable} =
               NativeCatalog.search("culture", "failed culture lookup", "film")
    end
  end

  test "connected culture discovery exits are not reported as an empty catalog" do
    with_mock Pleroma.Web.ActivityPub.NativeDiscovery,
      search: fn _params -> exit(:catalog_unavailable) end do
      assert {:error, :provider_unavailable} =
               NativeCatalog.search("culture", "exited culture lookup", "film")
    end
  end

  test "a NeoDB HTTP outage is not reported as an empty catalog" do
    clear_config([:native_discovery, :neodb_indexes], ["https://unavailable-culture.example"])

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://unavailable-culture.example/api/catalog/search?")
      %Tesla.Env{status: 503, body: "Temporary outage"}
    end)

    assert {:error, :provider_unavailable} =
             NativeCatalog.search("culture", "unavailable culture unique native768", "film")
  end

  test "usable culture candidates survive another NeoDB provider's outage" do
    clear_config([:native_discovery, :neodb_indexes], [
      "https://partial-culture.example",
      "https://working-culture.example"
    ])

    mock(fn %{method: :get, url: url} ->
      case URI.parse(url).host do
        "partial-culture.example" ->
          %Tesla.Env{status: 503, body: "Temporary outage"}

        "working-culture.example" ->
          %Tesla.Env{
            status: 200,
            body:
              Jason.encode!(%{
                "count" => 1,
                "data" => [
                  %{
                    "category" => "movie",
                    "display_title" => "Available Film",
                    "url" => "/movie/available-film",
                    "uuid" => "22222222-3333-4444-8555-666666666666"
                  }
                ]
              })
          }
      end
    end)

    assert {:ok, [candidate]} =
             NativeCatalog.search("culture", "partial culture unique native768", "film")

    assert candidate.title == "Available Film"
    assert candidate.reference_url == "https://working-culture.example/movie/available-film"
  end

  test "a successful empty culture catalog remains a normal result" do
    with_mock Pleroma.Web.ActivityPub.NativeDiscovery, search: fn _params -> %{items: []} end do
      assert {:ok, []} = NativeCatalog.search("culture", "empty culture lookup", "film")
    end
  end

  test "rejects unknown NeoDB catalog categories" do
    assert {:error, :invalid_category} =
             NativeCatalog.search("culture", "signal fire", "unknown")
  end

  test "rejects unsupported catalog workflows without making a request" do
    assert {:error, :unsupported_template} = NativeCatalog.search("markets", "radio")
  end

  test "connected book drafts retain actual work and edition types after one batch lookup" do
    clear_config([:native_discovery, :bookwyrm_indexes], [])
    work_uri = "https://library.example/book/catalog-work"
    edition_uri = "https://library.example/book/catalog-edition"
    unrelated_uri = "https://library.example/book/catalog-note"

    for {uri, type} <- [{work_uri, "Work"}, {edition_uri, "Edition"}, {unrelated_uri, "Note"}] do
      Pleroma.Factory.insert(:note, data: %{"id" => uri, "type" => type})
    end

    items =
      for {uri, title} <- [
            {work_uri, "The Work"},
            {edition_uri, "The Edition"},
            {unrelated_uri, "Not a Book"}
          ] do
        %{
          id: "bookwyrm:" <> uri,
          url: uri,
          title: title,
          kind: "Book",
          source_host: "library.example"
        }
      end

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://openlibrary.org/search.json?")
      %Tesla.Env{status: 200, body: Jason.encode!(%{"docs" => []})}
    end)

    Mock.with_mock Pleroma.Web.ActivityPub.NativeDiscovery,
      search: fn %{"family" => "catalog", "category" => "book", "limit" => "8"} ->
        %{items: items}
      end do
      assert {:ok, candidates} =
               NativeCatalog.search("books", "batch actual types unique native171")

      assert Map.new(candidates, &{&1.reference_url, &1.book_kind}) ==
               %{work_uri => "work", edition_uri => "edition"}
    end
  end

  test "connected book drafts do not revive configured-host tombstones" do
    clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])
    uri = "https://books.example/book/catalog-deleted"
    Pleroma.Factory.insert(:note, data: %{"id" => uri, "type" => "Tombstone"})

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://openlibrary.org/search.json?")
      %Tesla.Env{status: 200, body: Jason.encode!(%{"docs" => []})}
    end)

    Mock.with_mock Pleroma.Web.ActivityPub.NativeDiscovery,
      search: fn _params ->
        %{items: [%{id: "bookwyrm:deleted", url: uri, title: "Deleted", kind: "Book"}]}
      end do
      assert {:ok, []} = NativeCatalog.search("books", "batch tombstone unique native171")
    end
  end
end

# end of native_catalog_test.exs
