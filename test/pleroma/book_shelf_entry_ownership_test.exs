# Project: Unfathomably BE
# File: test/pleroma/book_shelf_entry_ownership_test.exs
# Purpose: Protect personal book progress from cross-account mutation.
# Responsibilities: Exercise owner-scoped shelf writes and removals.
# This file intentionally does not test ActivityPub delivery or rendering.

defmodule Pleroma.BookShelfEntryOwnershipTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.BookShelfEntry

  import Pleroma.Factory

  test "shelf mutations ignore caller-supplied entry and owner ids" do
    owner = insert(:user)
    other_user = insert(:user)
    book_uri = "https://books.example/book/shared-edition"

    assert {:ok, owner_entry} =
             BookShelfEntry.put(owner, %{
               "book_uri" => book_uri,
               "shelf" => "reading",
               "progress" => 25,
               "progress_mode" => "percent"
             })

    assert {:ok, other_entry} =
             BookShelfEntry.put(other_user, %{
               "id" => to_string(owner_entry.id),
               "user_id" => owner.id,
               "book_uri" => book_uri,
               "shelf" => "reading",
               "progress" => 90,
               "progress_mode" => "percent"
             })

    assert other_entry.id != owner_entry.id
    assert other_entry.user_id == other_user.id
    assert BookShelfEntry.get(owner, book_uri).progress == 25

    assert {:ok, _removed_entry} = BookShelfEntry.remove(other_user, book_uri)

    assert is_nil(BookShelfEntry.get(other_user, book_uri))
    assert BookShelfEntry.get(owner, book_uri).progress == 25
  end
end

# end of test/pleroma/book_shelf_entry_ownership_test.exs
