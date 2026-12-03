# Project: Unfathomably BE
# File: video_object_discovery_test.exs
# Purpose: Guard filtered discovery of public received videos.
# Responsibilities: Verify metadata filters and stable logical pagination.
# This file does not test remote crawling, playback, or media fetching.

defmodule Pleroma.Web.ActivityPub.VideoObjectDiscoveryTest do
  use Pleroma.DataCase

  alias Pleroma.Web.ActivityPub.VideoObjectDiscovery

  import Pleroma.Factory

  @public "https://www.w3.org/ns/activitystreams#Public"

  test "filters category and language before paginating received videos" do
    author = insert(:user, local: false)

    older_match = insert_video(author, "Older music video", %{"name" => "Music"}, "en", true)
    newer_match = insert_video(author, "Newer music video", "MUSIC", "EN", true)
    insert_video(author, "Newest gaming video", "Gaming", "fr", false)

    params = %{
      "category[]" => ["music"],
      "language[]" => ["en"],
      "live" => "true",
      "limit" => "1",
      "offset" => "0"
    }

    assert [newer_match.data["id"]] ==
             params
             |> VideoObjectDiscovery.search()
             |> Map.fetch!(:items)
             |> Enum.map(& &1.activitypub_url)

    assert [older_match.data["id"]] ==
             params
             |> Map.put("offset", "1")
             |> VideoObjectDiscovery.search()
             |> Map.fetch!(:items)
             |> Enum.map(& &1.activitypub_url)
  end

  test "distinguishes live broadcasts from video on demand" do
    author = insert(:user, local: false)

    live = insert_video(author, "Live broadcast", "News", "en", true)
    vod = insert_video(author, "Recorded video", "News", "en", false)
    unknown = insert_video(author, "Unspecified video", "News", "en", nil)

    live_ids =
      VideoObjectDiscovery.search(%{"live" => "true"}).items
      |> Enum.map(& &1.activitypub_url)

    vod_ids =
      VideoObjectDiscovery.search(%{"live" => "false"}).items
      |> Enum.map(& &1.activitypub_url)

    assert live.data["id"] in live_ids
    refute vod.data["id"] in live_ids
    refute unknown.data["id"] in live_ids
    assert vod.data["id"] in vod_ids
    assert unknown.data["id"] in vod_ids
    refute live.data["id"] in vod_ids
  end

  defp insert_video(author, title, category, language, is_live) do
    data = %{
      "id" => "https://videos.example/objects/#{Ecto.UUID.generate()}",
      "type" => "Video",
      "name" => title,
      "to" => [@public],
      "cc" => [],
      "category" => category,
      "language" => language
    }

    data = if is_boolean(is_live), do: Map.put(data, "isLiveBroadcast", is_live), else: data
    video = insert(:note, user: author, data: data)

    insert(:note_activity,
      user: author,
      note: video,
      local: false,
      recipients: [@public]
    )

    video
  end
end

# end of video_object_discovery_test.exs
