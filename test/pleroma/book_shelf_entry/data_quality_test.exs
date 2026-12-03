# Unfathomably book library maintenance tests
# File: data_quality_test.exs
# Exercise bad metadata, duplicate identity boundaries and resumable read-only scans.
# Owns isolated fixtures, not production libraries or remote catalogue hydration.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.BookShelfEntry.DataQualityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.BookShelfEntry.DataQuality
  alias Pleroma.Notification
  alias Pleroma.Repo

  defp entry(id, isbn, user_id \\ "reader") do
    %BookShelfEntry{
      id: id,
      user_id: user_id,
      book_uri: "https://books.example/book/#{id}",
      presentation: %{"title" => "Private book title", "isbn" => isbn}
    }
  end

  test "empty libraries produce an empty actionable report" do
    assert DataQuality.inspect_entries([]) == %{
             entries_checked: 0,
             issues: [],
             duplicate_candidates: []
           }

    assert {:ok, %{entries_checked: 0, has_more: false, next_cursor: 0}} = DataQuality.audit()
  end

  test "invalid ISBNs are reported while absent metadata is not a defect" do
    report = DataQuality.inspect_entries([entry(1, "123"), entry(2, nil), entry(3, "")])
    assert report.issues == [%{entry_id: 1, fields: ["presentation.isbn"]}]
    assert report.duplicate_candidates == []
  end

  test "all stored book ISBN aliases are inspected without treating unrelated notes as books" do
    rows = [entry(1, nil), entry(2, nil)]

    objects = %{
      (rows |> hd() |> Map.fetch!(:book_uri)) => %{
        "type" => ["Object", "Edition"],
        "isbn10" => "123",
        "isbn13" => "9780306406158",
        "isbn_10" => false,
        "isbn_13" => "978-0-306-40615-7"
      },
      "https://books.example/book/2" => %{"type" => "Note", "isbn" => "invalid"}
    }

    assert DataQuality.inspect_entries(rows, objects).issues == [
             %{entry_id: 1, fields: ["object.isbn10", "object.isbn13", "object.isbn_10"]}
           ]
  end

  for {label, value} <- [
        {"bad UTF8", <<255>>},
        {"oversized", String.duplicate("9", 2_049)},
        {"number", 9_780_306_406_157},
        {"list", ["9780306406157"]},
        {"map", %{"value" => "9780306406157"}}
      ] do
    test "rejects #{label} metadata without raising or disclosing it" do
      report = DataQuality.inspect_entries([entry(1, unquote(Macro.escape(value)))])
      assert report.issues == [%{entry_id: 1, fields: ["presentation.isbn"]}]
      refute Jason.encode!(report) =~ "Private book title"
    end
  end

  test "valid ISBN10 and ISBN13 identify same-reader candidates without merging editions" do
    rows = [entry(1, "0-306-40615-2"), entry(2, "978-0-306-40615-7")]
    assert DataQuality.inspect_entries(rows).duplicate_candidates == [%{entry_ids: [1, 2]}]

    assert Enum.map(rows, & &1.book_uri) == [
             "https://books.example/book/1",
             "https://books.example/book/2"
           ]
  end

  test "duplicate checks do not combine different readers or duplicate fields on one entry" do
    rows = [entry(1, "0306406152", "one"), entry(2, "9780306406157", "two")]
    object = %{"type" => "Edition", "isbn10" => "0306406152", "isbn13" => "9780306406157"}

    assert DataQuality.inspect_entries(rows, %{hd(rows).book_uri => object}).duplicate_candidates ==
             []
  end

  test "invalid checksums never become duplicate candidates" do
    assert DataQuality.inspect_entries([entry(1, "9780306406158"), entry(2, "9780306406158")]).duplicate_candidates ==
             []
  end

  test "legacy malformed presentation is reported without dropping the library entry" do
    row = %{entry(1, nil) | presentation: ["malformed"]}
    assert DataQuality.inspect_entries([row]).issues == [%{entry_id: 1, fields: ["presentation"]}]
  end

  test "valid row limits and maximum bigint cursors are accepted" do
    assert {:ok, [limit: 100, after_id: 0]} = DataQuality.validate_options([])

    assert {:ok, [limit: 500, after_id: 9_223_372_036_854_775_807]} =
             DataQuality.validate_options(limit: 500, after_id: 9_223_372_036_854_775_807)
  end

  for options <- [
        [limit: 0],
        [limit: 501],
        [limit: 1.5],
        [limit: "100"],
        [after_id: -1],
        [after_id: 9_223_372_036_854_775_808],
        [limit: 1, limit: 2],
        [unknown: 1],
        %{},
        nil
      ] do
    test "rejects invalid scan options #{inspect(options)} before a database query" do
      assert {:error, :invalid_options} = DataQuality.audit(unquote(Macro.escape(options)))
    end
  end

  test "bounded pages inspect cached ISBNs without hydrating or modifying libraries" do
    user = insert(:user)

    rows =
      for number <- 1..3 do
        assert {:ok, row} =
                 BookShelfEntry.put(user, %{
                   "book_uri" => "https://books.example/book/page-#{number}",
                   "shelf" => "reading",
                   "progress" => number,
                   "progress_mode" => "page"
                 })

        row
      end

    insert(:note, data: %{"id" => hd(rows).book_uri, "type" => "Edition", "isbn13" => "broken"})
    before_rows = Repo.all(BookShelfEntry)
    before_activities = Repo.aggregate(Activity, :count, :id)
    before_notifications = Repo.aggregate(Notification, :count, :id)

    assert {:ok, first} = DataQuality.audit(limit: 2)
    assert first.entries_checked == 2
    assert first.has_more
    assert first.next_cursor == Enum.at(rows, 1).id
    assert first.issues == [%{entry_id: hd(rows).id, fields: ["object.isbn13"]}]
    assert first.duplicate_scope == "same_reader_current_page"

    assert {:ok, second} = DataQuality.audit(limit: 2, after_id: first.next_cursor)
    assert second.entries_checked == 1
    refute second.has_more
    assert second.next_cursor == List.last(rows).id
    assert Repo.all(BookShelfEntry) == before_rows
    assert Repo.aggregate(Activity, :count, :id) == before_activities
    assert Repo.aggregate(Notification, :count, :id) == before_notifications
    refute Jason.encode!(first) =~ user.nickname
    refute Jason.encode!(first) =~ "https://books.example"
  end
end

# end of data_quality_test.exs
