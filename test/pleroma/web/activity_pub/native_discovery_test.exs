# Unfathomably BE Test Suite
# --------------------------
#
# File: native_discovery_test.exs
#
# Purpose:
#   Verify remote native-object catalogue compatibility and normalization.
#
# Responsibilities:
#   - prefer the current Funkwhale v2 track API
#   - retain the older v1 endpoint as a compatibility fallback
#   - expose the playable Audio upload rather than a metadata-only Track
#
# This file intentionally does not contact live discovery providers.

defmodule Pleroma.Web.ActivityPub.NativeDiscoveryTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.Web.ActivityPub.NativeDiscovery

  setup do
    clear_config([:native_discovery, :funkwhale_indexes], ["https://music.example"])
    :ok
  end

  test "uses Funkwhale v2 and exposes its playable Audio upload" do
    parent = self()

    mock(fn %{method: :get, url: url} ->
      send(parent, {:requested, url})

      %Tesla.Env{
        status: 200,
        body: Jason.encode!(funkwhale_response())
      }
    end)

    assert %{items: items} =
             NativeDiscovery.search(%{
               "family" => "audio",
               "limit" => "12",
               "offset" => "0",
               "q" => "Smoke Track"
             })

    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _query}

    assert %{
             activitypub_url:
               "https://music.example/federation/music/uploads/82e15f4c-4d8a-407f-97d5-efef047fb2cd",
             actor_url: "https://music.example/federation/actors/whale",
             media_type: "audio/mpeg",
             media_url:
               "https://music.example/api/v2/listen/track-uuid/?upload=82e15f4c-4d8a-407f-97d5-efef047fb2cd",
             track_url: "https://music.example/federation/music/tracks/track-uuid"
           } = Enum.find(items, &(&1.id == "funkwhale:music.example:1"))
  end

  test "falls back to the Funkwhale v1 endpoint for older servers" do
    parent = self()

    mock(fn %{method: :get, url: url} ->
      send(parent, {:requested, url})

      if String.contains?(url, "/api/v2/tracks/") do
        %Tesla.Env{status: 404, body: "not found"}
      else
        %Tesla.Env{status: 200, body: Jason.encode!(funkwhale_response())}
      end
    end)

    assert %{items: items} =
             NativeDiscovery.search(%{
               "family" => "audio",
               "limit" => "12",
               "offset" => "0",
               "q" => "Smoke Track"
             })

    assert Enum.any?(items, &(&1.id == "funkwhale:music.example:1"))
    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _query}
    assert_received {:requested, "https://music.example/api/v1/tracks/?" <> _query}
  end

  defp funkwhale_response do
    %{
      "count" => 1,
      "results" => [
        %{
          "album" => %{"title" => "Smoke Album"},
          "artist" => %{"name" => "Smoke Artist"},
          "attributed_to" => %{
            "fid" => "https://music.example/federation/actors/whale",
            "full_username" => "whale@music.example",
            "name" => "Whale"
          },
          "creation_date" => "2026-08-26T11:36:27Z",
          "fid" => "https://music.example/federation/music/tracks/track-uuid",
          "id" => 1,
          "is_playable" => true,
          "title" => "Smoke Track",
          "uploads" => [
            %{
              "duration" => 8,
              "listen_url" =>
                "/api/v2/listen/track-uuid/?upload=82e15f4c-4d8a-407f-97d5-efef047fb2cd",
              "mimetype" => "audio/mpeg",
              "uuid" => "82e15f4c-4d8a-407f-97d5-efef047fb2cd"
            }
          ]
        }
      ]
    }
  end
end

# end of native_discovery_test.exs
