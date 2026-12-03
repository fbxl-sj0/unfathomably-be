# Project: Unfathomably BE
# File: audio_object_discovery_test.exs
# Purpose: Guard public Audio discovery against private delivery envelopes.
# Responsibilities: Exercise Audio browse and search audience filtering.
# This file does not test audio playback or remote transport.

defmodule Pleroma.Web.ActivityPub.AudioObjectDiscoveryTest do
  use Pleroma.DataCase

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.AudioObjectDiscovery

  import Pleroma.Factory

  @public "https://www.w3.org/ns/activitystreams#Public"

  test "public received audio preserves safe playback alternatives" do
    clear_config([:media_proxy, :enabled], false)
    author = insert(:user, local: false)

    audio =
      insert(:note,
        user: author,
        data: %{
          "type" => "Audio",
          "name" => "Alternative formats",
          "to" => [@public],
          "cc" => [],
          "attachment" => [
            %{
              "mediaType" => "audio/ogg",
              "url" => [
                %{"href" => "https://music.example/song.ogg", "mediaType" => "audio/ogg"},
                %{"href" => "https://music.example/song.mp3", "mediaType" => "audio/mpeg"}
              ]
            }
          ]
        }
      )

    insert(:note_activity, user: author, note: audio, local: false, recipients: [@public])

    item =
      Enum.find(
        AudioObjectDiscovery.search(%{})["items"],
        &(&1["activitypub_url"] == audio.data["id"])
      )

    assert item["media_url"] == "https://music.example/song.ogg"
    assert item["media_type"] == "audio/ogg"
    assert length(item["media_sources"]) == 2
    assert List.last(item["media_sources"])["url"] == "https://music.example/song.mp3"
  end

  test "a private Create cannot expose a public-looking Audio object" do
    author = insert(:user, local: false)

    audio =
      insert(:note,
        user: author,
        data: %{
          "type" => "Audio",
          "name" => "Private delivery song",
          "content" => "A playable audio recording",
          "to" => [@public],
          "cc" => []
        }
      )

    activity =
      insert(:note_activity,
        user: author,
        note: audio,
        local: false,
        recipients: [@public]
      )

    assert audio_in?(AudioObjectDiscovery.search(%{}), audio.data["id"])

    assert audio_in?(
             AudioObjectDiscovery.search(%{"q" => "Private delivery song"}),
             audio.data["id"]
           )

    private_data =
      activity.data
      |> Map.put("to", [author.ap_id])
      |> Map.put("cc", [])

    activity
    |> Ecto.Changeset.change(recipients: [author.ap_id], data: private_data)
    |> Repo.update!()

    refute audio_in?(AudioObjectDiscovery.search(%{}), audio.data["id"])

    refute audio_in?(
             AudioObjectDiscovery.search(%{"q" => "Private delivery song"}),
             audio.data["id"]
           )
  end

  defp audio_in?(%{"items" => items}, id) do
    Enum.any?(items, fn item -> item["activitypub_url"] == id end)
  end
end

# end of audio_object_discovery_test.exs
