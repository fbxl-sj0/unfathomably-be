# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.UpdaterTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Object.Updater

  describe "make_update_object_data/3" do
    setup do
      note = insert(:note)
      %{original_data: note.data}
    end

    test "it makes an updated field", %{original_data: original_data} do
      new_data = Map.put(original_data, "content", "new content")

      {:ok, published, _} = DateTime.from_iso8601(original_data["published"])
      date = published |> DateTime.add(1, :second) |> DateTime.to_iso8601()
      update_object_data = Updater.make_update_object_data(original_data, new_data, date)
      assert %{"updated" => ^date} = update_object_data
    end

    test "it creates formerRepresentations", %{original_data: original_data} do
      new_data = Map.put(original_data, "content", "new content")

      {:ok, published, _} = DateTime.from_iso8601(original_data["published"])
      date = published |> DateTime.add(1, :second) |> DateTime.to_iso8601()
      update_object_data = Updater.make_update_object_data(original_data, new_data, date)

      history_item = original_data |> Map.drop(["id", "formerRepresentations"])

      assert %{
               "formerRepresentations" => %{
                 "totalItems" => 1,
                 "orderedItems" => [^history_item]
               }
             } = update_object_data
    end
  end

  describe "make_new_object_data_from_update_object/2" do
    test "an omitted URL withdraws a previously stored link URL" do
      original_data = %{
        "id" => "https://example.test/posts/link-post",
        "type" => "Page",
        "published" => "2026-06-29T00:00:00Z",
        "name" => "Interesting article",
        "url" => "https://articles.example/story"
      }

      update_object =
        original_data
        |> Map.delete("url")
        |> Map.put("updated", "2026-06-29T00:01:00Z")

      %{updated_data: updated_data, updated: true} =
        Updater.make_new_object_data_from_update_object(original_data, update_object)

      refute Map.has_key?(updated_data, "url")
    end

    test "an explicit null location withdraws previously stored event place data" do
      original_data = %{
        "id" => "https://example.test/events/hike",
        "type" => "Event",
        "published" => "2026-06-29T00:00:00Z",
        "content" => "Trail cleanup",
        "location" => %{
          "type" => "Place",
          "name" => "Old park",
          "latitude" => 43.6532,
          "longitude" => -79.3832
        }
      }

      update_object =
        original_data
        |> Map.put("location", nil)
        |> Map.put("updated", "2026-06-29T00:01:00Z")

      %{updated_data: updated_data, updated: true} =
        Updater.make_new_object_data_from_update_object(original_data, update_object)

      assert is_nil(Map.get(updated_data, "location"))
    end

    test "an explicit quote withdrawal clears its stored target and authorization" do
      original_data = %{
        "id" => "https://example.test/objects/quote",
        "type" => "Note",
        "published" => "2026-06-29T00:00:00Z",
        "content" => "A quoted post",
        "quoteUrl" => "https://example.test/objects/quoted",
        "quoteAuthorization" => "https://example.test/objects/authorization"
      }

      withdrawal =
        original_data
        |> Map.put("quoteUrl", nil)
        |> Map.put("updated", "2026-06-29T00:01:00Z")

      %{updated_data: updated_data, updated: updated} =
        Updater.make_new_object_data_from_update_object(original_data, withdrawal)

      assert updated
      refute Map.has_key?(updated_data, "quoteUrl")
      refute Map.has_key?(updated_data, "quoteAuthorization")

      %{updated_data: partial_update} =
        Updater.make_new_object_data_from_update_object(
          original_data,
          original_data
          |> Map.delete("quoteUrl")
          |> Map.put("updated", "2026-06-29T00:01:00Z")
        )

      assert partial_update["quoteUrl"] == original_data["quoteUrl"]
    end

    test "it reuses formerRepresentations if it exists" do
      %{data: original_data} = insert(:note)

      new_data =
        original_data
        |> Map.put("content", "edited")

      date = Pleroma.Web.ActivityPub.Utils.make_date()
      update_object_data = Updater.make_update_object_data(original_data, new_data, date)

      history = update_object_data["formerRepresentations"]["orderedItems"]

      update_object_data =
        update_object_data
        |> put_in(
          ["formerRepresentations", "orderedItems"],
          history ++ [Map.put(original_data, "summary", "additional summary")]
        )
        |> put_in(["formerRepresentations", "totalItems"], length(history) + 1)

      %{
        updated_data: updated_data,
        updated: updated,
        used_history_in_new_object?: used_history_in_new_object?
      } = Updater.make_new_object_data_from_update_object(original_data, update_object_data)

      assert updated
      assert used_history_in_new_object?
      assert updated_data["formerRepresentations"] == update_object_data["formerRepresentations"]
    end

    test "it ignores malformed poll choices instead of raising" do
      original_data = %{
        "id" => "https://example.test/objects/question",
        "type" => "Question",
        "published" => "2026-06-29T00:00:00Z",
        "oneOf" => [
          %{"name" => "Tea", "type" => "Note", "replies" => %{"totalItems" => 1}},
          %{"name" => "Coffee", "type" => "Note", "replies" => %{"totalItems" => 2}}
        ]
      }

      update_data =
        original_data
        |> Map.put("updated", "2026-06-29T00:01:00Z")
        |> Map.put("oneOf", [
          %{"name" => "Tea", "type" => "Note", "replies" => %{"totalItems" => 10}},
          "not a choice"
        ])

      %{updated_data: updated_data} =
        Updater.make_new_object_data_from_update_object(original_data, update_data)

      assert updated_data["oneOf"] == original_data["oneOf"]
    end

    test "metadata-only updates do not create edit history or replace edited_at" do
      original_data = %{
        "id" => "https://example.test/objects/note",
        "type" => "Note",
        "published" => "2026-06-29T00:00:00Z",
        "updated" => "2026-06-29T00:01:00Z",
        "content" => "unchanged",
        "tag" => []
      }

      update_data =
        original_data
        |> Map.put("updated", "2026-06-29T00:02:00Z")
        |> Map.put("tag", [%{"type" => "Hashtag", "name" => "#metadata"}])

      %{updated_data: updated_data, updated: updated} =
        Updater.make_new_object_data_from_update_object(original_data, update_data)

      assert updated
      assert updated_data["tag"] == update_data["tag"]
      assert updated_data["updated"] == original_data["updated"]
      refute Map.has_key?(updated_data, "formerRepresentations")
    end
  end

  describe "do_update_and_invalidate_cache/3" do
    test "reloads a stale object before deciding whether an edit is newer" do
      original = insert(:note)
      {:ok, published, _offset} = DateTime.from_iso8601(original.data["published"])

      older_update =
        original.data
        |> Map.put("content", "older edit")
        |> Map.put("updated", published |> DateTime.add(1, :second) |> DateTime.to_iso8601())

      newer_update =
        original.data
        |> Map.put("content", "newer edit")
        |> Map.put("updated", published |> DateTime.add(2, :second) |> DateTime.to_iso8601())

      assert {:ok, _object, true} =
               Updater.do_update_and_invalidate_cache(original, newer_update)

      assert {:ok, _object, false} =
               Updater.do_update_and_invalidate_cache(original, older_update)

      assert Object.get_by_id(original.id).data["content"] == "newer edit"
    end

    test "orders inherited whole-second updates inside the object lock" do
      original = insert(:note)
      {:ok, published, _offset} = DateTime.from_iso8601(original.data["published"])
      timestamp = published |> DateTime.add(1, :second) |> DateTime.to_iso8601()

      first_update =
        original.data
        |> Map.put("content", "first same-second edit")
        |> Map.put("updated", timestamp)

      second_update = Map.put(first_update, "content", "second same-second edit")

      assert {:ok, _object, true} =
               Updater.do_update_and_invalidate_cache(original, first_update)

      assert {:ok, updated_object, true} =
               Updater.do_update_and_invalidate_cache(
                 original,
                 second_update,
                 false,
                 allow_inherited_timestamp_order: true
               )

      assert updated_object.data["content"] == "second same-second edit"
      assert {:ok, updated_at, _offset} = DateTime.from_iso8601(updated_object.data["updated"])
      assert {:ok, first_at, _offset} = DateTime.from_iso8601(timestamp)
      assert DateTime.compare(updated_at, first_at) == :gt
    end
  end

  describe "do_custom_update_and_invalidate_cache/3" do
    test "orders inherited whole-second native updates after serialization" do
      original = insert(:note)
      {:ok, published, _offset} = DateTime.from_iso8601(original.data["published"])
      timestamp = published |> DateTime.add(1, :second) |> DateTime.to_iso8601()

      first_update =
        original.data
        |> Map.put("content", "first native edit")
        |> Map.put("updated", timestamp)

      second_update = Map.put(first_update, "content", "second native edit")

      assert {:ok, first_object, true} =
               Updater.do_custom_update_and_invalidate_cache(original, first_update)

      assert {:ok, updated_object, true} =
               Updater.do_custom_update_and_invalidate_cache(
                 first_object,
                 second_update,
                 allow_inherited_timestamp_order: true
               )

      assert updated_object.data["content"] == "second native edit"
      assert {:ok, updated_at, _offset} = DateTime.from_iso8601(updated_object.data["updated"])
      assert {:ok, first_at, _offset} = DateTime.from_iso8601(timestamp)
      assert DateTime.compare(updated_at, first_at) == :gt
    end
  end
end

# end of updater_test.exs
