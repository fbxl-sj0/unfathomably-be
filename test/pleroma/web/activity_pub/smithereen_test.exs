# Project: Unfathomably Backend Test Suite
# ----------------------------------------
#
# File: test/pleroma/web/activity_pub/smithereen_test.exs
#
# Purpose:
#
#   Keep Smithereen's native Photo and PhotoAlbum contract usable by API
#   clients without replacing the original ActivityPub vocabulary.
#
# Responsibilities:
#
#   * validate a representative stock Smithereen Photo document
#   * expose Smithereen image data through the standard attachment pipeline
#   * retain album, likes, replies, and native presentation metadata
#
# This file intentionally does NOT contain:
#
#   * a simulated Smithereen server
#   * frontend-specific rendering assertions

defmodule Pleroma.Web.ActivityPub.SmithereenTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.CustomActivity
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.ObjectValidators.CustomObjectValidator

  @fixture_path Path.expand(
                  "../../../../build_scripts/fixtures/smithereen-photo.json",
                  __DIR__
                )

  test "normalizes stock Smithereen photo media and retains native metadata" do
    photo =
      @fixture_path
      |> File.read!()
      |> Jason.decode!()

    assert {:ok, normalized} =
             CustomObjectValidator.validate(photo, fetched_from: photo["id"])

    assert normalized["image"] == photo["image"]
    assert [%{"type" => "Image", "url" => media_url}] = normalized["attachment"]
    assert media_url == "https://smithereen-ref.test/media/photo.png"

    assert %{
             platform: "smithereen",
             family: "photo",
             kind: "photo",
             album: "https://smithereen-ref.test/albums/1"
           } = CustomObject.presentation(normalized).fields

    assert normalized["likes"] == "https://smithereen-ref.test/photos/1/likes"
    assert normalized["replies"] == "https://smithereen-ref.test/photos/1/replies"
  end

  test "recognizes stock Smithereen board topics as interactable group statuses" do
    topic = %{
      "@context" => [
        "https://www.w3.org/ns/activitystreams",
        %{"sm" => "http://smithereen.software/ns#"}
      ],
      "id" => "https://smithereen.example/topics/topic-1",
      "type" => "sm:BoardTopic",
      "attributedTo" => "https://smithereen.example/groups/1",
      "name" => "Interoperability notes",
      "first" => "https://smithereen.example/topics/topic-1/comments/1",
      "comments" => "https://smithereen.example/topics/topic-1/comments",
      "locked" => false,
      "pinned" => true
    }

    assert CustomObject.smithereen_object?(topic)
    assert CustomObject.class(topic) == "status"

    assert %{
             family: "groups",
             kind: "board_topic",
             first_comment: "https://smithereen.example/topics/topic-1/comments/1",
             group: "https://smithereen.example/groups/1",
             locked: false,
             pinned: true
           } = CustomObject.presentation(topic).fields
  end

  test "recognizes Smithereen board creation and rename transactions" do
    assert CustomActivity.custom_activity_type?("sm:TopicCreationRequest")

    assert CustomActivity.custom_activity_type?(
             "http://smithereen.software/ns#TopicRenameRequest"
           )
  end
end

# end of test/pleroma/web/activity_pub/smithereen_test.exs
