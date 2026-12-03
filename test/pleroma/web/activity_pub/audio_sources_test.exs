# Project: Unfathomably BE
# File: audio_sources_test.exs
# Purpose: Protect bounded audio alternatives and the provider-origin boundary.
# Responsibilities: Exercise normalized links, listen URLs, and MP3 fallback.
# This file does not contact a public catalog or generate transcoded files.

defmodule Pleroma.Web.ActivityPub.AudioSourcesTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.AudioSources

  @provider "https://music.example"
  @uuid "42342395-0208-4fee-a38d-259a6dae0871"
  @listen "/api/v1/listen/3901e5d8-0445-49d5-9711-e096cf32e515/"

  test "keeps distinct normalized attachment links and legacy MIME aliases" do
    sources =
      AudioSources.from_references([
        %{
          "mediaType" => "audio/ogg",
          "url" => [
            %{"href" => @provider <> "/a.ogg"},
            %{"href" => @provider <> "/a.mp3", "mediaType" => "audio/mpeg"}
          ]
        },
        %{"mimeType" => "audio/mpeg", "href" => @provider <> "/a.mp3"},
        %{"mediaType" => "text/html", "href" => @provider <> "/track"}
      ])

    assert sources == [
             %{"url" => @provider <> "/a.ogg", "media_type" => "audio/ogg"},
             %{"url" => @provider <> "/a.mp3", "media_type" => "audio/mpeg"}
           ]
  end

  test "drops malformed URLs without hiding later valid sources" do
    invalid = [
      "javascript:alert(1)",
      "https://u:p@music.example/a",
      "https://music.example:bad/a"
    ]

    references =
      Enum.map(invalid ++ [@provider <> "/valid.ogg"], fn url ->
        %{"mediaType" => "audio/ogg", "href" => url}
      end)

    assert [%{"url" => @provider <> "/valid.ogg"}] = AudioSources.from_references(references)
  end

  test "bounds sources and rejects oversized URLs" do
    references =
      Enum.map(1..40, fn number ->
        %{"mediaType" => "audio/ogg", "href" => @provider <> "/#{number}.ogg"}
      end)

    assert length(AudioSources.from_references(references)) == 6

    assert AudioSources.from_references([
             %{"type" => "Audio", "url" => @provider <> "/" <> String.duplicate("x", 4_096)}
           ]) == []
  end

  test "does not recursively unwrap URLs or disguise explicit non-audio links" do
    assert AudioSources.from_references([
             %{"mediaType" => "audio/ogg", "url" => %{"url" => %{"href" => @provider <> "/a"}}},
             %{
               "mediaType" => "audio/ogg",
               "url" => %{"href" => @provider <> "/page", "mediaType" => "text/html"}
             }
           ]) == []
  end

  test "keeps all public upload alternatives and an MP3 listen fallback" do
    track = %{
      "uploads" => [
        upload("audio/opus", @listen <> "?upload=" <> @uuid),
        upload("audio/ogg", @listen)
      ]
    }

    assert [opus, ogg, mp3] = AudioSources.from_funkwhale_track(track, @provider)
    assert opus["media_type"] == "audio/opus"
    assert ogg["media_type"] == "audio/ogg"
    assert mp3["media_type"] == "audio/mpeg"
    assert URI.decode_query(URI.parse(mp3["url"]).query) == %{"to" => "mp3", "upload" => @uuid}
  end

  test "supports a track-level stream when uploads are not prefetched" do
    assert [original, mp3] =
             AudioSources.from_funkwhale_track(%{"listen_url" => @listen}, @provider)

    assert original == %{"url" => @provider <> @listen, "media_type" => nil}
    assert mp3["media_type"] == "audio/mpeg"
  end

  test "accepts absolute provider listen URLs but rejects another authority" do
    assert [_, _] =
             AudioSources.from_funkwhale_track(
               %{"uploads" => [upload("audio/ogg", @provider <> @listen)]},
               @provider
             )

    for path <- ["//other.example/audio", "https://other.example/audio", "/\\other.example/audio"] do
      assert AudioSources.from_funkwhale_track(%{"listen_url" => path}, @provider) == []
    end
  end

  test "does not synthesize transcodes for generic links or non-listen paths" do
    source = %{"mediaType" => "audio/opus", "href" => @provider <> "/file.opus"}
    assert length(AudioSources.from_references([source])) == 1

    assert [%{"url" => @provider <> "/file.opus"}] =
             AudioSources.from_funkwhale_track(
               %{"uploads" => [upload("audio/opus", "/file.opus")]},
               @provider
             )
  end

  test "does not duplicate an advertised MP3 or exceed the playback bound" do
    assert [_] =
             AudioSources.from_funkwhale_track(
               %{"uploads" => [upload("audio/mpeg", @listen)]},
               @provider
             )

    uploads = Enum.map(1..20, &upload("audio/ogg", @listen <> "?variant=#{&1}"))
    sources = AudioSources.from_funkwhale_track(%{"uploads" => uploads}, @provider)
    assert length(sources) == 6
    assert List.last(sources)["media_type"] == "audio/mpeg"
  end

  defp upload(type, url), do: %{"uuid" => @uuid, "mimetype" => type, "listen_url" => url}
end

# end of audio_sources_test.exs
