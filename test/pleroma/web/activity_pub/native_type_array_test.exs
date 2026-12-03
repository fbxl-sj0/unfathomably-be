# SPDX-License-Identifier: AGPL-3.0-only
# Project: Unfathomably native ActivityPub presentations
# File: native_type_array_test.exs
# Purpose: Prove type sets retain useful and deterministic native presentations.
# Responsibilities: Specificity, MIME-independent type selection and deletion.
# This file does not fetch remote contexts or authorize ActivityPub activities.

defmodule Pleroma.Web.ActivityPub.NativeTypeArrayTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.CustomObject

  test "media type sets do not depend on the order of their generic base" do
    assert CustomObject.short_type(["Document", "Audio"]) == "Audio"
    assert CustomObject.short_type(["Audio", "Document"]) == "Audio"
  end

  test "specialized vocabularies win over ordinary Note and media bases" do
    assert CustomObject.short_type(["Note", "Review"]) == "Review"
    assert CustomObject.short_type(["Image", "Book"]) == "Book"
    assert CustomObject.short_type(["Document", "Playlist"]) == "Playlist"
  end

  test "IRI media types remain intact in the bounded presentation" do
    type = "https://www.w3.org/ns/activitystreams#Audio"

    object = %{
      "id" => "https://native.example/audio",
      "type" => ["Document", type],
      "content" => "An audio post",
      "url" => "https://native.example/audio.ogg"
    }

    assert CustomObject.discoverable?(object)
    assert %{type: ^type} = CustomObject.presentation(object)
  end

  test "deleted type sets do not become discoverable through retained metadata" do
    assert CustomObject.short_type(["Image", "Tombstone"]) == "Tombstone"

    refute CustomObject.discoverable?(%{
             "type" => ["Image", "Tombstone"],
             "_unfathomably_native" => %{"discoverable" => true},
             "url" => "https://native.example/deleted"
           })
  end

  test "malformed type members cannot raise or be interpreted as names" do
    assert CustomObject.short_type([nil, true, %{}, "Image"]) == "Image"
    assert CustomObject.short_type([nil, true, %{}]) == nil
    assert CustomObject.short_type([]) == nil
  end
end

# end of native_type_array_test.exs
