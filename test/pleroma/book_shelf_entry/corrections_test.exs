# Project: Unfathomably book library
# File: corrections_test.exs
# Purpose: Prove bounded, private presentation repairs and concurrency guards.
# Responsibilities: Authority, input, revision and state-preservation contracts.
# Does not fetch catalogue data, merge books or create production activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.BookShelfEntry.CorrectionsTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Changeset
  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.BookShelfEntry.Corrections
  alias Pleroma.Notification
  alias Pleroma.Repo

  import Pleroma.Factory

  setup do
    admin = insert(:user, is_admin: true, is_active: true, is_approved: true, is_confirmed: true)
    reader = insert(:user, is_active: true, is_approved: true, is_confirmed: true)

    entry =
      Repo.insert!(%BookShelfEntry{
        user_id: reader.id,
        book_uri: "https://books.example/books/#{reader.id}",
        shelf: "reading",
        progress: 21,
        progress_mode: "page",
        started_at: ~U[2026-10-01 12:00:00.000000Z],
        presentation: %{"title" => "Old title", "isbn" => "9780140328721", "extra" => "keep"}
      })

    %{admin: admin, reader: reader, entry: entry}
  end

  test "preview identifies the selected reader and never silently changes an entry", ctx do
    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)
    assert detail.entry_id == Integer.to_string(ctx.entry.id)
    assert detail.reader.id == ctx.reader.id
    assert detail.presentation["title"] == "Old title"
    assert detail.shelf == "reading"
    assert detail.progress == 21
    assert detail.revision =~ ~r/\A[0-9a-f]{64}\z/
    assert Repo.get!(BookShelfEntry, ctx.entry.id) == ctx.entry
  end

  test "an explicit repair preserves ownership, reading state and remote data", ctx do
    object = insert(:note, data: %{"id" => ctx.entry.book_uri, "type" => "Edition"})
    before_counts = counts()
    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)

    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, ctx.entry.id, detail.revision, %{
               "title" => " Correct title ",
               "isbn" => "978-0-14-032872-1"
             })

    current = Repo.get!(BookShelfEntry, ctx.entry.id)
    assert repaired.presentation["title"] == "Correct title"
    assert repaired.presentation["isbn"] == "9780140328721"
    assert current.presentation["extra"] == "keep"
    assert preserved(current) == preserved(ctx.entry)
    assert Repo.get!(Pleroma.Object, object.id).data == object.data
    assert counts() == before_counts
  end

  test "blank and null values remove only selected local overrides", ctx do
    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)

    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, ctx.entry.id, detail.revision, %{
               "title" => "  ",
               "isbn" => nil
             })

    refute Map.has_key?(repaired.presentation, "title")
    refute Map.has_key?(repaired.presentation, "isbn")
    assert Repo.get!(BookShelfEntry, ctx.entry.id).presentation == %{"extra" => "keep"}
  end

  test "a no-op keeps its revision and timestamps", ctx do
    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)

    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, ctx.entry.id, detail.revision, %{
               "title" => "Old title"
             })

    assert repaired.revision == detail.revision
    assert Repo.get!(BookShelfEntry, ctx.entry.id) == ctx.entry
  end

  test "changed presentation conflicts even when updated_at is identical", ctx do
    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)

    newer =
      ctx.entry
      |> Changeset.change(
        presentation: %{"title" => "Reader's correction"},
        updated_at: ctx.entry.updated_at
      )
      |> Repo.update!()

    assert newer.updated_at == ctx.entry.updated_at

    assert {:error, :stale_entry} =
             Corrections.correct(ctx.admin, ctx.entry.id, detail.revision, %{"title" => "Stale"})

    assert Repo.get!(BookShelfEntry, ctx.entry.id).presentation == newer.presentation
  end

  test "changed reading progress also invalidates an outstanding correction", ctx do
    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)

    newer =
      ctx.entry
      |> Changeset.change(progress: 22)
      |> Changeset.force_change(:updated_at, ctx.entry.updated_at)
      |> Repo.update!()

    assert newer.updated_at == ctx.entry.updated_at

    assert {:error, :stale_entry} =
             Corrections.correct(ctx.admin, ctx.entry.id, detail.revision, %{"author" => "Stale"})

    assert Repo.get!(BookShelfEntry, ctx.entry.id).progress == 22
  end

  test "a cached administrator cannot retain privileges after demotion", ctx do
    Repo.update!(Changeset.change(ctx.admin, is_admin: false))
    assert {:error, :forbidden} = Corrections.preview(ctx.admin, ctx.entry.id)

    assert {:error, :forbidden} =
             Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
               "title" => "No"
             })
  end

  test "ordinary users, moderators and inactive administrators cannot inspect", ctx do
    moderator = insert(:user, is_moderator: true, is_admin: false)
    inactive = insert(:user, is_admin: true, is_active: false)

    for actor <- [ctx.reader, moderator, inactive, nil] do
      assert {:error, :forbidden} = Corrections.preview(actor, ctx.entry.id)
    end
  end

  test "remote reader entries are not local repair targets", ctx do
    remote = insert(:user, local: false)
    Repo.update!(Changeset.change(ctx.entry, user_id: remote.id))
    assert {:error, :non_local_library} = Corrections.preview(ctx.admin, ctx.entry.id)
  end

  test "missing and out-of-range entry identities remain explicit", ctx do
    assert {:error, :not_found} = Corrections.preview(ctx.admin, ctx.entry.id + 1)

    for id <- [0, -1, 9_223_372_036_854_775_808, "undefined", nil] do
      assert {:error, :invalid_input} = Corrections.preview(ctx.admin, id)
    end
  end

  test "revision tokens reject truncation, nonhex and newline suffixes", ctx do
    for revision <- [
          nil,
          "",
          String.duplicate("a", 63),
          String.duplicate("G", 64),
          Corrections.revision(ctx.entry) <> "\n"
        ] do
      assert {:error, :invalid_input} =
               Corrections.correct(ctx.admin, ctx.entry.id, revision, %{"title" => "No"})
    end
  end

  test "unknown, empty, typed or duplicate-normalized fields cannot change state", ctx do
    for fields <- [
          %{},
          %{"shelf" => "read"},
          %{"title" => 9},
          %{"title" => []},
          %{"title" => "a", title: "b"}
        ] do
      assert {:error, :invalid_input} =
               Corrections.correct(
                 ctx.admin,
                 ctx.entry.id,
                 Corrections.revision(ctx.entry),
                 fields
               )
    end

    assert Repo.get!(BookShelfEntry, ctx.entry.id) == ctx.entry
  end

  test "bad ISBN checksums do not become supposedly repaired metadata", ctx do
    for isbn <- ["9780140328722", "0140328722", "1234567890123"] do
      assert {:error, :invalid_input} =
               Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
                 "isbn" => isbn
               })
    end
  end

  test "valid ISBN-10 X checksums are retained", ctx do
    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
               "isbn" => "0-8044-2957-x"
             })

    assert repaired.presentation["isbn"] == "080442957X"
  end

  test "cover metadata rejects unsafe schemes and embedded credentials", ctx do
    for image <- [
          "javascript:alert(1)",
          "file:///tmp/book",
          "https://reader:secret@books.example/cover.jpg",
          "https:///",
          "relative.jpg"
        ] do
      assert {:error, :invalid_input} =
               Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
                 "image" => image
               })
    end
  end

  test "a valid cover URL is stored without network hydration", ctx do
    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
               "image" => "https://covers.example/book.jpg"
             })

    assert repaired.presentation["image"] == "https://covers.example/book.jpg"
  end

  test "UTF-8 limits are byte bounds rather than character counts", ctx do
    value = String.duplicate(<<0xC3, 0xA9>>, 1_025)

    assert {:error, :invalid_input} =
             Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
               "title" => value
             })

    assert {:error, :invalid_input} =
             Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
               "title" => <<255>>
             })

    # PostgreSQL JSONB cannot store NUL even though it is valid UTF-8.
    assert {:error, :invalid_input} =
             Corrections.correct(ctx.admin, ctx.entry.id, Corrections.revision(ctx.entry), %{
               "title" => <<"Name", 0, "Part">>
             })
  end

  test "legacy invalid local ISBN can be reviewed and explicitly cleared", ctx do
    entry = Repo.update!(Changeset.change(ctx.entry, presentation: %{"isbn" => "bad-isbn"}))
    assert {:ok, detail} = Corrections.preview(ctx.admin, entry.id)
    assert "isbn" in detail.invalid_fields

    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, entry.id, detail.revision, %{"isbn" => nil})

    assert repaired.invalid_fields == []
  end

  test "legacy non-object and oversized metadata is rejected before map loading", ctx do
    for presentation <- [[], %{"extra" => String.duplicate("x", 16_385)}] do
      Repo.query!("UPDATE book_shelf_entries SET presentation = $1::text::jsonb WHERE id = $2", [
        Jason.encode!(presentation),
        ctx.entry.id
      ])

      assert {:error, :invalid_metadata} = Corrections.preview(ctx.admin, ctx.entry.id)
    end
  end

  test "publisher-side ISBN problems stay separate from local repairs", ctx do
    insert(:note,
      data: %{"id" => ctx.entry.book_uri, "type" => "Edition", "isbn13" => "bad-isbn"}
    )

    assert {:ok, detail} = Corrections.preview(ctx.admin, ctx.entry.id)
    assert "object.isbn13" in detail.remote_issues

    assert {:ok, repaired} =
             Corrections.correct(ctx.admin, ctx.entry.id, detail.revision, %{
               "title" => "Local label"
             })

    assert repaired.remote_issues == detail.remote_issues
  end

  @tag :stored_size_contract
  test "corrections cannot make valid metadata unreadable through JSONB spacing", ctx do
    presentation = Map.put(ctx.entry.presentation, "extra", String.duplicate("x", 16_300))
    entry = Repo.update!(Changeset.change(ctx.entry, presentation: presentation))
    assert {:ok, detail} = Corrections.preview(ctx.admin, entry.id)
    empty_title = Map.put(presentation, "title", "")
    title = String.duplicate("t", 16_384 - byte_size(Jason.encode!(empty_title)))
    candidate = Map.put(presentation, "title", title)
    assert byte_size(Jason.encode!(candidate)) == 16_384

    assert [[stored_bytes]] =
             Repo.query!("SELECT octet_length($1::text::jsonb::text)", [Jason.encode!(candidate)]).rows

    assert stored_bytes > 16_384

    assert {:error, :invalid_metadata} =
             Corrections.correct(ctx.admin, entry.id, detail.revision, %{"title" => title})

    assert Repo.get!(BookShelfEntry, entry.id).presentation == presentation
    assert {:ok, _detail} = Corrections.preview(ctx.admin, entry.id)
  end

  defp preserved(entry) do
    Map.take(entry, [
      :id,
      :user_id,
      :book_uri,
      :shelf,
      :progress,
      :progress_mode,
      :started_at,
      :finished_at,
      :inserted_at
    ])
  end

  defp counts do
    Enum.map([Activity, Notification, Oban.Job], &Repo.aggregate(&1, :count, :id))
  end
end

# End of corrections_test.exs.
