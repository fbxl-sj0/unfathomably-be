# Project: Unfathomably interaction state
# File: interaction_snapshot_test.exs
# Purpose: Preserve committed interactions and metadata when callers hold old objects.
# Responsibilities: Like, boost and emoji add/remove cardinality and unrelated data.
# Does not bypass actor authorization in production or publish fixture activities.

defmodule Pleroma.Web.ActivityPub.InteractionSnapshotTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  for {kind, add, remove, field, counter} <- [
        {:like, :add_like_to_object, :remove_like_from_object, "likes", "like_count"},
        {:boost, :add_announce_to_object, :remove_announce_from_object, "announcements",
         "announcement_count"},
        {:emoji, :add_emoji_reaction_to_object, :remove_emoji_reaction_from_object, "reactions",
         "reaction_count"},
        {:participation, :add_participation_to_object, :remove_participation_from_object,
         "participations", "participation_count"}
      ] do
    test "stale #{kind} addition preserves another actor and a later metadata edit" do
      first = insert(:user)
      second = insert(:user)
      stale = insert(:note)
      assert {:ok, one} = apply(Utils, unquote(add), [activity(first), stale])
      update_summary(one)

      assert {:ok, two} = apply(Utils, unquote(add), [activity(second), stale])
      assert Enum.sort(actors(two, unquote(field))) == Enum.sort([first.ap_id, second.ap_id])
      assert two.data[unquote(counter)] == 2
      assert two.data["summary"] == "A newer committed summary"
      assert Object.get_by_id(two.id).data["summary"] == "A newer committed summary"
    end

    test "stale repeated #{kind} removal preserves another actor without negative counts" do
      first = insert(:user)
      second = insert(:user)
      stale = insert(:note)
      assert {:ok, one} = apply(Utils, unquote(add), [activity(first), stale])
      assert {:ok, two} = apply(Utils, unquote(add), [activity(second), one])
      update_summary(two)

      Enum.each(1..2, fn _ ->
        assert {:ok, remaining} = apply(Utils, unquote(remove), [activity(first), one])
        assert actors(remaining, unquote(field)) == [second.ap_id]
        assert remaining.data[unquote(counter)] == 1
        assert remaining.data["summary"] == "A newer committed summary"
      end)

      Enum.each(1..2, fn _ ->
        assert {:ok, empty} = apply(Utils, unquote(remove), [activity(second), stale])
        assert actors(empty, unquote(field)) == []
        assert empty.data[unquote(counter)] == 0
        assert empty.data["summary"] == "A newer committed summary"
      end)
    end
  end

  test "a deleted object retains the existing changeset failure shape" do
    user = insert(:user)
    stale = insert(:note)

    stale
    |> Ecto.Changeset.change(data: Map.put(stale.data, "type", "Tombstone"))
    |> Repo.update!()

    assert {:error, %Ecto.Changeset{valid?: false}} =
             Utils.add_like_to_object(activity(user), stale)

    assert Object.get_by_id(stale.id).data["type"] == "Tombstone"
  end

  test "a missing object retains the existing changeset failure shape" do
    user = insert(:user)
    stale = insert(:note)
    Repo.delete!(stale)

    assert {:error, %Ecto.Changeset{valid?: false}} =
             Utils.remove_like_from_object(activity(user), stale)
  end

  test "stale repeated unpin preserves the other pin" do
    clear_config([:instance, :max_pinned_statuses], 3)
    stale = insert(:user)
    first = "https://qualification.invalid/objects/first-pin"
    second = "https://qualification.invalid/objects/second-pin"
    assert {:ok, _} = User.add_pinned_object_id(stale, first)
    assert {:ok, _} = User.add_pinned_object_id(stale, second)

    Enum.each(1..2, fn _ ->
      assert {:ok, remaining} = User.remove_pinned_object_id(stale, first)
      assert Map.keys(remaining.pinned_objects) == [second]
    end)

    assert {:ok, empty} = User.remove_pinned_object_id(stale, second)
    assert empty.pinned_objects == %{}
  end

  test "repeated shelf removal preserves another book and returns a missing no-op" do
    user = insert(:user)
    first = "https://qualification.invalid/books/first"
    second = "https://qualification.invalid/books/second"
    assert {:ok, entry} = BookShelfEntry.put(user, %{book_uri: first, shelf: "to-read"})
    assert {:ok, other} = BookShelfEntry.put(user, %{book_uri: second, shelf: "reading"})
    assert {:ok, removed} = BookShelfEntry.remove(user, first)
    assert removed.id == entry.id
    assert {:ok, nil} = BookShelfEntry.remove(user, first)
    assert Enum.map(BookShelfEntry.list(user), & &1.id) == [other.id]
    assert {:ok, _} = BookShelfEntry.remove(user, second)
    assert {:ok, nil} = BookShelfEntry.remove(user, second)
    assert BookShelfEntry.list(user) == []
  end

  defp activity(user) do
    %Activity{data: %{"actor" => user.ap_id, "content" => "\u{1F44D}"}}
  end

  defp update_summary(object) do
    object
    |> Ecto.Changeset.change(data: Map.put(object.data, "summary", "A newer committed summary"))
    |> Repo.update!()
  end

  defp actors(object, "reactions") do
    Enum.flat_map(object.data["reactions"] || [], fn [_, users, _] -> users end)
  end

  defp actors(object, field), do: object.data[field] || []
end

# end of interaction_snapshot_test.exs
