# Project: Unfathomably
# File: indexed_id_test.exs
# Purpose: Prevent oversized remote IDs from reaching unique B-tree indexes.
# Responsibilities: Exercise the byte boundary and object/activity validation.
# This file does not fetch remote objects or write production data.

defmodule Pleroma.Web.ActivityPub.IndexedIdTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.IndexedId

  test "the index-safe bound counts bytes, not characters" do
    assert IndexedId.valid?(String.duplicate("a", 2_048))
    refute IndexedId.valid?(String.duplicate("a", 2_049))
    refute IndexedId.valid?(String.duplicate("é", 1_025))
  end

  test "object creation rejects an overlong remote ID before insertion" do
    id = "https://remote.example/objects/" <> String.duplicate("a", 2_048)

    assert {:error, %Ecto.Changeset{} = changeset} =
             Object.create(%{"id" => id, "type" => "Note"})

    assert {"ActivityPub object ID exceeds index limit", _} = changeset.errors[:data]
  end

  test "activity changesets reject an overlong remote ID" do
    id = "https://remote.example/activities/" <> String.duplicate("a", 2_048)
    changeset = Activity.change(%Activity{}, %{data: %{"id" => id, "type" => "Create"}})

    refute changeset.valid?
    assert {"ActivityPub activity ID exceeds index limit", _} = changeset.errors[:data]
  end
end

# end of indexed_id_test.exs
