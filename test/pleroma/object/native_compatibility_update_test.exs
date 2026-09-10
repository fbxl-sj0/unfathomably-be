# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2026 Pleroma Authors and Unfathomably contributors
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.NativeCompatibilityUpdateTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.Web.ActivityPub.CustomObject

  test "a newer BookWyrm Article cannot downgrade its native Review" do
    actor = "https://bookwyrm.example/user/reader"
    object_id = "https://bookwyrm.example/user/reader/review/1"
    book_id = "https://bookwyrm.example/book/2"

    native_review =
      %{
        "id" => object_id,
        "type" => "Review",
        "attributedTo" => actor,
        "content" => "Native review",
        "published" => "2026-08-27T05:42:34Z",
        "inReplyToBook" => book_id,
        "rating" => 4.5,
        "readingStatus" => "read"
      }
      |> CustomObject.put_internal_metadata()

    compatibility_article =
      %{
        "id" => object_id,
        "type" => "Article",
        "attributedTo" => actor,
        "content" => "Compatibility review",
        "published" => "2026-08-27T05:42:34Z",
        "updated" => "2026-08-27T05:42:34.281990Z"
      }
      |> CustomObject.put_internal_metadata()

    assert {:ok, object} = Object.create(native_review)

    assert {:ok, updated_object, true} =
             Updater.do_update_and_invalidate_cache(object, compatibility_article, true)

    assert updated_object.data["type"] == "Review"
    assert updated_object.data["content"] == "Compatibility review"
    assert updated_object.data["inReplyToBook"] == book_id
    assert updated_object.data["rating"] == 4.5
    assert updated_object.data["readingStatus"] == "read"

    assert updated_object.data[CustomObject.internal_field()] ==
             native_review[CustomObject.internal_field()]
  end
end

# end of native_compatibility_update_test.exs
