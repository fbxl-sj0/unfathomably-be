# Project: Unfathomably Smithereen workflows
# File: smithereen_native_presentation_test.exs
# Purpose: Keep native album descriptions and discussion identity useful to clients.
# Responsibilities: Exercise real create/edit rendering and structural metadata.
# This file does not contact a remote peer or claim native browser qualification.

defmodule Pleroma.Web.ActivityPub.SmithereenNativePresentationTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.MastodonAPI.StatusView

  @album %{
    "template" => "smithereen_album",
    "title" => "My photographs",
    "content" => "An album description, not a warning",
    "fields" => %{},
    "visibility" => "public"
  }

  test "album descriptions do not become warnings in status or source responses" do
    author = insert(:user)
    assert {:ok, activity} = NativeObject.create(author, @album)
    object = Object.normalize(activity, fetch: false)
    assert object.data["summary"] =~ "An album description"
    rendered = StatusView.render("show.json", activity: activity, for: author)
    assert rendered.spoiler_text == ""
    assert rendered.pleroma.spoiler_text == %{"text/plain" => ""}
    refute rendered.sensitive
    source = StatusView.render("source.json", activity: activity)
    assert source.text == @album["content"]
    assert source.spoiler_text == ""
  end

  test "explicit album warnings survive native edits without replacing the description" do
    author = insert(:user)
    params = Map.put(@album, "spoiler_text", "Flashing lights")
    assert {:ok, activity} = NativeObject.create(author, params)

    assert {:ok, updated} =
             NativeObject.update(author, activity.id, Map.put(params, "title", "New name"))

    object = Object.normalize(updated, fetch: false)
    assert object.data["summary"] =~ "An album description"
    rendered = StatusView.render("show.json", activity: updated, for: author)
    assert rendered.spoiler_text == "Flashing lights"
    assert rendered.sensitive
    assert StatusView.render("source.json", activity: updated).spoiler_text == "Flashing lights"
  end

  test "native discussion openings retain groups family and their persisted kind" do
    object = %{
      "id" => "https://example.test/objects/topic",
      "type" => "Note",
      "attributedTo" => "https://example.test/users/alice",
      "name" => "A discussion",
      "https://unfathomably.social/ns#family" => "groups",
      "https://unfathomably.social/ns#kind" => "smithereen_board_topic"
    }

    assert %{fields: %{family: "groups", kind: "smithereen_board_topic"}} =
             CustomObject.presentation(object)

    refute Map.has_key?(
             CustomObject.presentation(
               Map.put(object, "attributedTo", "https://other.test/alice")
             ).fields,
             :kind
           )
  end

  test "discussion roots keep separate thread contexts in the same community" do
    author = insert(:user)
    group = insert(:user, local: false, actor_type: "Group")

    params = %{
      "template" => "smithereen_topic",
      "title" => "First topic",
      "content" => "The first opening post",
      "visibility" => "public",
      "fields" => %{"target_group" => group.ap_id}
    }

    assert {:ok, first} = NativeObject.create(author, params)
    assert {:ok, second} = NativeObject.create(author, Map.put(params, "title", "Second topic"))
    first_object = Object.normalize(first, fetch: false)
    second_object = Object.normalize(second, fetch: false)

    assert is_binary(first_object.data["context"])
    refute first_object.data["context"] == group.ap_id
    refute first_object.data["context"] == second_object.data["context"]
    assert CustomObject.presentation(first_object.data).fields.target_group == group.ap_id

    assert {:ok, updated} =
             NativeObject.update(author, first.id, Map.put(params, "title", "Edited topic"))

    assert Object.normalize(updated, fetch: false).data["context"] == first_object.data["context"]
  end
end

# end of smithereen_native_presentation_test.exs
