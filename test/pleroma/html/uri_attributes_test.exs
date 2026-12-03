# Project: Unfathomably BE
# File: uri_attributes_test.exs
# Purpose: Guard HTML scrubbers against browser-normalized unsafe URL schemes.
# Responsibilities: Cover links, images, embeds, safe relative URLs, and malformed input.
# This file intentionally does not test unrelated markup sanitization rules.

defmodule Pleroma.HTML.URIAttributesTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTML

  test "removes javascript links hidden with control characters" do
    hidden_schemes = [
      "java\tscript:alert(1)",
      "java&#x09;script:alert(1)",
      "java\nscript:alert(1)",
      "&#x0d;javascript:alert(1)",
      " javascript:alert(1)",
      <<1, "javascript:alert(1)">>
    ]

    scrubbers = [
      Pleroma.HTML.Scrubber.Default,
      Pleroma.HTML.Scrubber.TwitterText,
      Pleroma.HTML.Scrubber.LinksOnly
    ]

    for href <- hidden_schemes, scrubber <- scrubbers do
      html = HTML.filter_tags(~s(<a href="#{href}">x</a>), scrubber)
      refute html =~ "href", "#{inspect(href)} survived #{inspect(scrubber)}: #{html}"
    end
  end

  test "keeps ordinary absolute and relative links" do
    for href <- ["https://example.org/a?b=c", "/relative/path", "#fragment"] do
      assert HTML.filter_tags(~s(<a href="#{href}">x</a>), Pleroma.HTML.Scrubber.Default) ==
               ~s(<a href="#{href}">x</a>)
    end
  end

  test "removes images and embedded frames with hidden schemes" do
    image =
      HTML.filter_tags(~s|<img src="java\tscript:alert(1)"/>|, Pleroma.HTML.Scrubber.Default)

    frame =
      HTML.filter_tags(
        ~s|<iframe src="java\tscript:alert(1)"></iframe>|,
        Pleroma.HTML.Scrubber.OEmbed
      )

    refute image =~ "src"
    refute frame =~ "src"
  end

  test "fails closed for malformed UTF-8 URL attributes" do
    refute Pleroma.HTML.URIAttributes.valid_scheme?(<<255, "javascript:alert(1)">>, ["https"])
  end
end

# end of uri_attributes_test.exs
