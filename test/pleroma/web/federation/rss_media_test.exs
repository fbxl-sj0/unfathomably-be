# Unfathomably feed materialization
# File: rss_media_test.exs
# Purpose: Prove decoded podcast media and duration boundary behavior.
# Responsibilities: Pure RSS timing, MIME and identifier contracts.
# Does not access production data, download media or exercise XML parsing.

defmodule Pleroma.Web.Federation.RssMediaTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.Federation.RssMedia

  for {input, expected} <- [
        {1, 1},
        {2_147_483_647, 2_147_483_647},
        {"65", 65},
        {" 65 ", 65},
        {"00065", 65},
        {"01:05", 65},
        {"120:00", 7_200},
        {"01:02:03", 3_723},
        {nil, nil},
        {0, nil},
        {-1, nil},
        {true, nil},
        {65.0, nil},
        {2_147_483_648, nil},
        {"", nil},
        {"0", nil},
        {"-1", nil},
        {"1.5", nil},
        {"1e3", nil},
        {"01:60", nil},
        {"01:60:00", nil},
        {"01:00:60", nil},
        {"1:2:3:4", nil},
        {"PT65S", nil},
        {"65seconds", nil},
        {"65\n1", nil},
        {<<255>>, nil},
        {String.duplicate("9", 33), nil}
      ] do
    @input input
    @expected expected
    test "normalizes RSS timing #{inspect(input)} without guessing units" do
      assert RssMedia.duration(@input) == @expected
    end
  end

  test "preserves signed enclosure identifiers and normalizes declared audio MIME" do
    url = "https://media.example/track%2Fone.mp3?signature=A%2BB&token=%00"

    assert %{"type" => "Audio", "url" => ^url, "mediaType" => "audio/mpeg"} =
             RssMedia.enclosure(%{"url" => url, "mediaType" => " Audio/MPEG "})
  end

  for {label, url, media_type} <- [
        {"credentials", "https://name:secret@media.example/track.mp3", "audio/mpeg"},
        {"control", "https://media.example/a\nb.mp3", "audio/mpeg"},
        {"NUL", "https://media.example/track.mp3" <> <<0>>, "audio/mpeg"},
        {"UTF-8", <<255>>, "audio/mpeg"},
        {"oversized URL", "https://media.example/" <> String.duplicate("a", 2_049), "audio/mpeg"},
        {"relative URL before resolution", "/track.mp3", "audio/mpeg"},
        {"data URL", "data:audio/mpeg;base64,AA", "audio/mpeg"},
        {"empty host", "https:///track.mp3", "audio/mpeg"},
        {"HTML enclosure", "https://media.example/track.mp3", "text/html"},
        {"missing MIME", "https://media.example/track.mp3", nil},
        {"MIME injection", "https://media.example/track.mp3", "audio/mpeg; anything"},
        {"invalid MIME UTF-8", "https://media.example/track.mp3", <<255>>}
      ] do
    @url url
    @media_type media_type
    test "rejects #{label} without manufacturing an audio entry" do
      refute RssMedia.enclosure(%{"url" => @url, "mediaType" => @media_type})
    end
  end

  test "keeps artwork and unknown timing while making a valid enclosure playable" do
    item = %{
      "type" => "Article",
      "name" => "Episode",
      "image" => "https://media.example/cover.jpg"
    }

    media = %{"url" => "https://media.example/track.mp3", "mediaType" => "audio/mpeg"}
    audio = RssMedia.enrich(item, media, "tomorrow")
    assert audio["type"] == "Audio"
    assert audio["image"] == item["image"]
    assert [%{"url" => "https://media.example/track.mp3"}] = audio["attachment"]
    refute Map.has_key?(audio, "duration")
  end

  test "emits ActivityStreams timing only for a playable enclosure" do
    item = %{"type" => "Article", "name" => "Episode"}
    media = %{"url" => "https://media.example/track.mp3", "mediaType" => "audio/mpeg"}
    assert RssMedia.enrich(item, media, "01:05")["duration"] == "PT65S"
    assert RssMedia.enrich(item, nil, "01:05") == item

    assert RssMedia.enrich(
             item,
             %{"url" => "https://media.example/", "mediaType" => "text/html"},
             "65"
           ) == item
  end
end

# end of rss_media_test.exs
