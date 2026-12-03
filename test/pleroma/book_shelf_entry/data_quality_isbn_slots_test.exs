# Unfathomably book library maintenance
# File: data_quality_isbn_slots_test.exs
# Check imported ISBN slot contracts and identity-only duplicate diagnostics.
# Owns pure regression fixtures, not database writes, catalogue merges or HTTP.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.BookShelfEntry.DataQualityISBNSlotsTest do
  use ExUnit.Case, async: true

  alias Pleroma.BookShelfEntry
  alias Pleroma.BookShelfEntry.DataQuality

  @isbn10 "0306406152"
  @isbn13 "9780306406157"
  @fields ["isbn", "isbn10", "isbn13", "isbn_10", "isbn_13"]

  @tag :typed_slot_baseline
  test "a checksummed ISBN-13 in an ISBN-10 field is not a duplicate identity" do
    entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
    objects = %{uri(1) => book(%{"isbn10" => @isbn13})}

    report = DataQuality.inspect_entries(entries, objects)

    assert report.issues == [%{entry_id: 1, fields: ["object.isbn10"]}]
    assert report.duplicate_candidates == []
  end

  for {field, misplaced} <- [
        {"isbn10", "9780306406157"},
        {"isbn_10", "9780306406157"},
        {"isbn13", "0306406152"},
        {"isbn_13", "0306406152"}
      ] do
    test "reports misplaced #{field} and excludes it from duplicate candidates" do
      field = unquote(field)
      misplaced = unquote(misplaced)
      entries = [entry(1), entry(2, %{"isbn" => misplaced})]
      objects = %{uri(1) => book(%{field => misplaced})}

      report = DataQuality.inspect_entries(entries, objects)

      assert report.issues == [%{entry_id: 1, fields: ["object." <> field]}]
      assert report.duplicate_candidates == []
    end
  end

  for {field, valid} <- [
        {"isbn10", "0-306-40615-2"},
        {"isbn_10", " 0306406152 "},
        {"isbn13", "978-0-306-40615-7"},
        {"isbn_13", " 9780306406157 "}
      ] do
    test "accepts normalized #{field} and matches the equivalent generic ISBN" do
      entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
      objects = %{uri(1) => book(%{unquote(field) => unquote(valid)})}

      report = DataQuality.inspect_entries(entries, objects)

      assert report.issues == []
      assert report.duplicate_candidates == [%{entry_ids: [1, 2]}]
    end
  end

  for isbn <- ["0306406152", "9780306406157"] do
    test "generic remote and local ISBN fields accept #{isbn}" do
      entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
      objects = %{uri(1) => book(%{"isbn" => unquote(isbn)})}

      report = DataQuality.inspect_entries(entries, objects)

      assert report.issues == []
      assert report.duplicate_candidates == [%{entry_ids: [1, 2]}]
    end
  end

  for field <- ["isbn10", "isbn_10", "isbn13", "isbn_13"] do
    test "missing or empty #{field} is not an error or a duplicate key" do
      for value <- [nil, ""] do
        entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
        objects = %{uri(1) => book(%{unquote(field) => value})}

        report = DataQuality.inspect_entries(entries, objects)

        assert report.issues == []
        assert report.duplicate_candidates == []
      end
    end
  end

  for {label, invalid} <- [
        {"bad checksum", "9780306406158"},
        {"number", 9_780_306_406_157},
        {"map", %{"value" => "9780306406157"}},
        {"list", ["9780306406157"]},
        {"invalid UTF-8", <<255>>},
        {"NUL", <<0>>},
        {"oversized text", String.duplicate(" ", 2_049) <> "9780306406157"}
      ] do
    test "rejects #{label} in every ISBN slot without throwing or matching" do
      invalid = unquote(Macro.escape(invalid))
      entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
      objects = %{uri(1) => book(Map.new(@fields, &{&1, invalid}))}

      report = DataQuality.inspect_entries(entries, objects)

      assert report.issues == [%{entry_id: 1, fields: Enum.map(@fields, &("object." <> &1))}]
      assert report.duplicate_candidates == []
    end
  end

  test "ISBN-10 X check digits remain valid after normalization" do
    entries = [entry(1), entry(2, %{"isbn" => "9780804429573"})]
    objects = %{uri(1) => book(%{"isbn_10" => "0-8044-2957-x"})}

    report = DataQuality.inspect_entries(entries, objects)

    assert report.issues == []
    assert report.duplicate_candidates == [%{entry_ids: [1, 2]}]
  end

  test "979 ISBN-13 identifiers remain distinct from a fabricated ISBN-10" do
    entries = [entry(1), entry(2, %{"isbn" => "9791090636071"})]
    objects = %{uri(1) => book(%{"isbn_13" => "979-10-90636-07-1"})}

    report = DataQuality.inspect_entries(entries, objects)

    assert report.issues == []
    assert report.duplicate_candidates == [%{entry_ids: [1, 2]}]
  end

  test "valid independent fields still identify candidates beside malformed fields" do
    entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
    objects = %{uri(1) => book(%{"isbn10" => @isbn13, "isbn13" => @isbn13})}

    report = DataQuality.inspect_entries(entries, objects)

    assert report.issues == [%{entry_id: 1, fields: ["object.isbn10"]}]
    assert report.duplicate_candidates == [%{entry_ids: [1, 2]}]
  end

  test "a valid local override remains usable without hiding malformed remote metadata" do
    entries = [entry(1, %{"isbn" => @isbn10}), entry(2, %{"isbn" => @isbn13})]
    objects = %{uri(1) => book(%{"isbn_13" => @isbn10})}

    report = DataQuality.inspect_entries(entries, objects)

    assert report.issues == [%{entry_id: 1, fields: ["object.isbn_13"]}]
    assert report.duplicate_candidates == [%{entry_ids: [1, 2]}]
  end

  test "matching ISBNs do not combine different readers' libraries" do
    entries = [entry(1, %{"isbn" => @isbn10}), entry(2, %{"isbn" => @isbn13}, "other")]

    assert DataQuality.inspect_entries(entries).duplicate_candidates == []
  end

  test "typed guards apply to Book, Edition, Work and list-valued book types" do
    for type <- ["Book", "Edition", "Work", ["Object", "Edition"]] do
      objects = %{uri(1) => book(%{"type" => type, "isbn13" => @isbn10})}

      assert DataQuality.inspect_entries([entry(1)], objects).issues == [
               %{entry_id: 1, fields: ["object.isbn13"]}
             ]
    end
  end

  test "non-book metadata does not become an ISBN identity" do
    objects = %{uri(1) => book(%{"type" => "Person", "isbn10" => @isbn13})}

    report = DataQuality.inspect_entries([entry(1), entry(2, %{"isbn" => @isbn13})], objects)

    assert report.issues == []
    assert report.duplicate_candidates == []
  end

  test "reports retain wire data and never expose bibliographic values as repair authority" do
    entries = [entry(1), entry(2, %{"isbn" => @isbn13})]
    objects = %{uri(1) => book(%{"isbn10" => @isbn13, "title" => "Private reading"})}
    before = :erlang.term_to_binary({entries, objects})

    report = DataQuality.inspect_entries(entries, objects)

    assert report.entries_checked == 2
    assert report.issues == [%{entry_id: 1, fields: ["object.isbn10"]}]
    assert report.duplicate_candidates == []
    assert :erlang.term_to_binary({entries, objects}) == before
    refute inspect(report) =~ "Private reading"
    refute inspect(report) =~ @isbn13
  end

  defp entry(id, presentation \\ %{}, user_id \\ "reader") do
    %BookShelfEntry{id: id, user_id: user_id, book_uri: uri(id), presentation: presentation}
  end

  defp uri(id), do: "https://books.example/edition/#{id}"

  defp book(fields), do: Map.merge(%{"id" => uri(1), "type" => "Edition"}, fields)
end

# end of data_quality_isbn_slots_test.exs
