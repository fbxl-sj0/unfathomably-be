# Unfathomably native book library tests
# --------------------------------------
#
# File: book_shelf_entry_test.exs
#
# Purpose:
#
#   Protect personal shelf metadata and reading lifecycle transitions.
#
# This file intentionally does NOT test HTTP rendering or remote delivery.

defmodule Pleroma.BookShelfEntryTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.BookShelfEntry
  alias Pleroma.Repo

  test "distinguishes cached works and editions without trusting an unrelated object" do
    work_uri = "https://books.example/book/cached-work"
    edition_uri = "https://books.example/book/cached-edition"
    unrelated_uri = "https://books.example/book/cached-note"

    insert(:note, data: %{"id" => work_uri, "type" => "Work"})
    insert(:note, data: %{"id" => edition_uri, "type" => ["Book", "Edition"]})
    insert(:note, data: %{"id" => unrelated_uri, "type" => "Note"})

    assert BookShelfEntry.federatable_book_kind(work_uri) == "work"
    assert BookShelfEntry.federatable_book_kind(edition_uri) == "edition"
    assert BookShelfEntry.federatable_book_kind(unrelated_uri) == nil
    assert BookShelfEntry.federatable_book_uri?(edition_uri)
    refute BookShelfEntry.federatable_book_uri?(unrelated_uri)
  end

  test "partial shelf moves preserve presentation and record reading dates" do
    user = insert(:user)
    book_uri = "https://books.example/editions/the-left-hand-of-darkness"

    assert {:ok, wanted} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "to-read",
               "presentation" => %{
                 "title" => "The Left Hand of Darkness",
                 "author" => "Ursula K. Le Guin"
               }
             })

    assert is_nil(wanted.started_at)
    assert is_nil(wanted.finished_at)

    assert {:ok, reading} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "reading",
               "progress" => 25,
               "progress_mode" => "percent"
             })

    assert reading.presentation == wanted.presentation
    assert %DateTime{} = reading.started_at
    assert is_nil(reading.finished_at)

    assert {:ok, finished} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "read"
             })

    assert finished.presentation == wanted.presentation
    assert finished.progress == 25
    assert finished.progress_mode == "percent"
    assert finished.started_at == reading.started_at
    assert %DateTime{} = finished.finished_at
    assert DateTime.compare(finished.finished_at, finished.started_at) in [:eq, :gt]
  end

  test "page progress is bounded before PostgreSQL integer encoding" do
    user = insert(:user)

    attrs = %{
      "book_uri" => "https://books.example/book/progress-boundary",
      "shelf" => "reading",
      "progress_mode" => "page",
      "progress" => 2_147_483_647
    }

    assert {:ok, entry} = BookShelfEntry.put(user, attrs)
    assert entry.progress == 2_147_483_647

    assert {:error, %Ecto.Changeset{} = changeset} =
             BookShelfEntry.put(user, Map.put(attrs, "progress", 2_147_483_648))

    assert Keyword.has_key?(changeset.errors, :progress)
    assert BookShelfEntry.get(user, attrs["book_uri"]).progress == entry.progress
  end

  test "book URIs stay within the existing btree index byte budget" do
    user = insert(:user)
    prefix = "https://books.example/"
    valid_uri = prefix <> String.duplicate("x", 2_048 - byte_size(prefix))
    overlong_uri = prefix <> String.duplicate("x", 2_049 - byte_size(prefix))

    assert {:ok, entry} =
             BookShelfEntry.put(user, %{
               "book_uri" => valid_uri,
               "shelf" => "reading"
             })

    assert entry.book_uri == valid_uri

    assert {:error, %Ecto.Changeset{} = changeset} =
             BookShelfEntry.put(user, %{
               "book_uri" => overlong_uri,
               "shelf" => "reading"
             })

    assert Keyword.has_key?(changeset.errors, :book_uri)
    assert is_nil(BookShelfEntry.get(user, overlong_uri))
    assert {:error, :invalid_book_uri} = BookShelfEntry.remove(user, overlong_uri)
  end

  test "unsafe shelf text is dropped and unsafe book URIs are rejected" do
    user = insert(:user)
    book_uri = "https://books.example/book/unsafe-shelf-text"

    assert {:ok, entry} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "reading",
               "presentation" => %{
                 "title" => "bad" <> <<0>>,
                 "author" => <<255>>,
                 "subtitle" => "Caf\u00e9"
               }
             })

    assert entry.presentation == %{"subtitle" => "Caf\u00e9"}

    for invalid_uri <- [book_uri <> <<0>>, book_uri <> <<255>>] do
      assert {:error, %Ecto.Changeset{} = changeset} =
               BookShelfEntry.put(user, %{
                 "book_uri" => invalid_uri,
                 "shelf" => "reading"
               })

      assert Keyword.has_key?(changeset.errors, :book_uri)
      assert is_nil(BookShelfEntry.get(user, invalid_uri))
      assert {:error, :invalid_book_uri} = BookShelfEntry.remove(user, invalid_uri)
    end

    assert Repo.query!("SELECT 1").rows == [[1]]
  end

  test "shelf metadata rejects bad ISBNs and cleans an older value on update" do
    user = insert(:user)
    book_uri = "https://books.example/editions/isbn-cleanup"

    assert {:ok, entry} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "to-read",
               "presentation" => %{"isbn" => "978-0-306-40615-7"}
             })

    assert entry.presentation["isbn"] == "978-0-306-40615-7"

    entry
    |> Ecto.Changeset.change(presentation: %{"isbn" => "12345", "title" => "A Book"})
    |> Repo.update!()

    assert {:ok, updated} =
             BookShelfEntry.put(user, %{"book_uri" => book_uri, "shelf" => "reading"})

    assert updated.presentation == %{"title" => "A Book"}

    assert {:ok, invalid} =
             BookShelfEntry.put(user, %{
               "book_uri" => "https://books.example/editions/bad-isbn",
               "shelf" => "to-read",
               "presentation" => %{"isbn" => "9780306406158", "title" => "Another Book"}
             })

    assert invalid.presentation == %{"title" => "Another Book"}
  end

  test "a stale shelf revision cannot overwrite newer reading progress" do
    user = insert(:user)
    book_uri = "https://books.example/editions/a-memory-called-empire"

    assert {:ok, entry} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "reading",
               "progress" => 20,
               "progress_mode" => "percent"
             })

    assert {:error, :stale_book_shelf} =
             BookShelfEntry.put(user, %{
               "book_uri" => book_uri,
               "shelf" => "reading",
               "progress" => 80,
               "progress_mode" => "percent",
               "expected_updated_at" => "2000-01-01T00:00:00"
             })

    assert %BookShelfEntry{progress: 20, updated_at: updated_at} =
             BookShelfEntry.get(user, book_uri)

    assert updated_at == entry.updated_at
  end

  test "batch kind lookup classifies books works and editions in one query" do
    uris = for index <- 1..8, do: "https://library.example/book/batch-#{index}"

    for {uri, type} <-
          Enum.zip(uris, [
            "Book",
            "Work",
            "Edition",
            ["Book", "Edition"],
            ["Book", "Work"],
            "Note",
            "Tombstone",
            nil
          ]) do
      insert(:note, data: %{"id" => uri, "type" => type})
    end

    {kinds, queries} = capture_kind_queries(fn -> BookShelfEntry.federatable_book_kinds(uris) end)
    assert queries == 1

    assert Enum.map(uris, &Map.fetch!(kinds, &1)) ==
             ["book", "work", "edition", "edition", "work", nil, nil, nil]
  end

  test "batch kind lookup deduplicates trimmed references without reordering callers" do
    uri = "https://library.example/book/deduplicated"
    insert(:note, data: %{"id" => uri, "type" => "Work"})

    {kinds, queries} =
      capture_kind_queries(fn ->
        BookShelfEntry.federatable_book_kinds([" " <> uri <> " ", uri, uri])
      end)

    assert kinds == %{uri => "work"}
    assert queries == 1
  end

  test "empty batch kind lookup does not access the database" do
    assert {%{}, 0} =
             capture_kind_queries(fn -> BookShelfEntry.federatable_book_kinds([]) end)
  end

  test "non-list batch kind lookup does not access the database" do
    assert {%{}, 0} =
             capture_kind_queries(fn -> BookShelfEntry.federatable_book_kinds(nil) end)
  end

  test "oversized batch kind lookup fails closed without querying" do
    uris = for index <- 1..101, do: "https://library.example/book/oversized-#{index}"

    assert {%{}, 0} =
             capture_kind_queries(fn -> BookShelfEntry.federatable_book_kinds(uris) end)
  end

  test "malformed batch kind references are rejected before lookup" do
    invalid = [nil, 4, "", "   ", <<255>>, String.duplicate("x", 2_049)]

    assert {%{}, 0} =
             capture_kind_queries(fn -> BookShelfEntry.federatable_book_kinds(invalid) end)
  end

  test "batch host fallback does not revive deleted or unrelated stored objects" do
    clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])
    deleted = "https://books.example/book/deleted"
    unrelated = "https://books.example/book/unrelated"
    explicit_nil = "https://books.example/book/explicit-nil"

    insert(:note, data: %{"id" => deleted, "type" => "Tombstone"})
    insert(:note, data: %{"id" => unrelated, "type" => "Note"})
    insert(:note, data: %{"id" => explicit_nil, "type" => nil})

    kinds = BookShelfEntry.federatable_book_kinds([deleted, unrelated, explicit_nil])
    assert kinds == %{deleted => nil, unrelated => nil, explicit_nil => nil}
  end

  test "batch host fallback remains limited to explicitly configured book routes" do
    clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])
    accepted = "https://books.example/book/uncached"
    unconfigured = "https://unconfigured.example/book/uncached"
    profile = "https://books.example/user/reader"

    assert BookShelfEntry.federatable_book_kinds([accepted, unconfigured, profile]) ==
             %{accepted => "book", unconfigured => nil, profile => nil}
  end

  test "batch lookup preserves fallback for stored objects with no type key" do
    clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])
    uri = "https://books.example/book/legacy-metadata"

    insert(:note, data: %{"id" => uri})
    |> Ecto.Changeset.change(data: %{"id" => uri})
    |> Repo.update!()

    assert BookShelfEntry.federatable_book_kinds([uri]) == %{uri => "book"}
  end

  defp capture_kind_queries(fun) do
    reference = make_ref()
    handler = {__MODULE__, reference}
    prefix = Repo.config()[:telemetry_prefix] || [:pleroma, :repo]

    :ok =
      :telemetry.attach(
        handler,
        prefix ++ [:query],
        &__MODULE__.record_kind_query/4,
        {self(), reference}
      )

    try do
      result = fun.()
      {result, count_kind_queries(reference, 0)}
    after
      :telemetry.detach(handler)
    end
  end

  # Ecto emits query telemetry in the calling process. Observe this test's
  # object reads only; concurrent workers must not inflate the query contract.
  def record_kind_query(_event, _measurements, %{query: query}, {owner, reference}) do
    if self() == owner and is_binary(query) and String.contains?(query, ~s|"objects"|) do
      send(owner, {:book_kind_query, reference})
    end
  end

  defp count_kind_queries(reference, count) do
    receive do
      {:book_kind_query, ^reference} -> count_kind_queries(reference, count + 1)
    after
      0 -> count
    end
  end
end

# end of book_shelf_entry_test.exs
