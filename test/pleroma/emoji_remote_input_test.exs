# Project: Unfathomably backend
# File: emoji_remote_input_test.exs
#
# Purpose:
#   Verify validation of remote custom-emoji reaction tags and media URLs.
#
# Responsibilities:
#   - Cover malformed ActivityPub EmojiReact tag and icon shapes.
#   - Preserve valid HTTP(S) icons and local emoji media paths.
#
# This file intentionally does not contain:
#   - ActivityPub ingestion or remote media download implementation.

defmodule Pleroma.EmojiRemoteInputTest do
  use ExUnit.Case, async: true

  alias Pleroma.Emoji

  test "returns a web URL from a well-formed remote EmojiReact tag" do
    assert Emoji.emoji_url(reaction("https://cdn.example/party.png")) ==
             "https://cdn.example/party.png"
  end

  test "ignores malformed remote EmojiReact tags and icons" do
    malformed_activities = [
      %{"type" => "EmojiReact", "content" => "party", "tag" => nil},
      %{"type" => "EmojiReact", "content" => "party", "tag" => ["not an object"]},
      %{
        "type" => "EmojiReact",
        "content" => "party",
        "tag" => [%{"type" => "Emoji", "name" => "party", "icon" => nil}]
      },
      reaction("data:image/png;base64,AAAA"),
      reaction("javascript:alert(1)")
    ]

    Enum.each(malformed_activities, fn activity ->
      assert Emoji.emoji_url(activity) == nil
    end)
  end

  test "only treats relative media paths and HTTP(S) URLs as renderable" do
    assert Emoji.renderable?({"party", Emoji.build({"party", "emoji/party.png"})})
    assert Emoji.renderable?({"party", Emoji.build({"party", "https://cdn.example/party.png"})})

    refute Emoji.renderable?({"party", Emoji.build({"party", "javascript:alert(1)"})})
    refute Emoji.renderable?({"party", Emoji.build({"party", "//cdn.example/party.png"})})
  end

  defp reaction(icon_url) do
    %{
      "type" => "EmojiReact",
      "content" => ":party:",
      "tag" => [
        %{
          "type" => "Emoji",
          "name" => "party",
          "icon" => %{"url" => icon_url}
        }
      ]
    }
  end
end

# end of emoji_remote_input_test.exs
