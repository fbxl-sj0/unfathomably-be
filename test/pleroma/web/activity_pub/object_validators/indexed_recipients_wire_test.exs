# Project: Unfathomably incoming ActivityPub tests
# File: indexed_recipients_wire_test.exs
# Purpose: Validate sparse-index recipients through the actual post schema.
# Responsibilities: Exercise wire JSON decoding, casting and output encoding.
# Does not publish posts, perform network requests or change audience policy.
defmodule Pleroma.Web.ActivityPub.ObjectValidators.IndexedRecipientsWireTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ObjectValidators.ArticleNotePageValidator
  alias Pleroma.Web.ActivityPub.Utils

  import Pleroma.Factory

  setup do
    user = insert(:user)

    note = %{
      "id" => Utils.generate_activity_id(),
      "type" => "Note",
      "actor" => user.ap_id,
      "to" => [user.follower_address],
      "cc" => [],
      "content" => "A post with sparse recipient indexes.",
      "context" => "indexed-recipient-test",
      "summary" => "a post"
    }

    %{user: user, note: note}
  end

  test "normalizes legacy PHP dictionaries in both audience fields", %{user: user, note: note} do
    wire =
      note
      |> Map.put("to", %{"0" => user.follower_address, "2" => user.follower_address})
      |> Map.put("cc", %{"1" => "https://example.org/users/reader"})
      |> Jason.encode!()
      |> Jason.decode!()

    changeset = ArticleNotePageValidator.cast_and_validate(wire)
    assert changeset.valid?, inspect(changeset.errors)

    normalized = Ecto.Changeset.apply_changes(changeset)
    assert normalized.to == [user.follower_address]
    assert normalized.cc == ["https://example.org/users/reader"]

    encoded = Jason.encode!(%{to: normalized.to, cc: normalized.cc})
    assert %{"to" => [_], "cc" => [_]} = Jason.decode!(encoded)
  end

  test "still rejects arbitrary audience maps", %{note: note} do
    wire = Map.put(note, "to", %{"audience" => "https://example.org/users/reader"})
    changeset = ArticleNotePageValidator.cast_and_validate(wire)

    refute changeset.valid?
    assert Keyword.has_key?(changeset.errors, :to)
  end

  test "ignores malformed recipient array members without dropping valid recipients",
       %{user: user, note: note} do
    wire =
      note
      |> Map.put("to", [user.follower_address, 7, ["https://example.org/users/nested"]])
      |> Map.put("cc", [7])
      |> Jason.encode!()
      |> Jason.decode!()

    changeset = ArticleNotePageValidator.cast_and_validate(wire)
    assert changeset.valid?, inspect(changeset.errors)

    normalized = Ecto.Changeset.apply_changes(changeset)
    assert normalized.to == [user.follower_address, "https://example.org/users/nested"]
    assert normalized.cc == []
  end
end

# end of indexed_recipients_wire_test.exs
