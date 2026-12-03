# Project: Unfathomably BE RichMedia
# File: twitter_card_plain_description_test.exs
# Purpose: Cover ordinary HTML description metadata in rich cards.
# Responsibilities: Guard social-tag precedence and title-only rejection.
# This file intentionally does not contain network or worker tests.

defmodule Pleroma.Web.RichMedia.Parsers.TwitterCardPlainDescriptionTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.RichMedia.Parsers.TwitterCard

  test "uses an ordinary description and HTML title when social tags are absent" do
    html =
      Floki.parse_document!(
        ~s(<html><head><title>AskFedi</title><meta name="description" content="An open knowledge commons"></head></html>)
      )

    assert TwitterCard.parse(html, %{}) == %{
             "title" => "AskFedi",
             "description" => "An open knowledge commons"
           }
  end

  test "prefers social metadata to the ordinary description" do
    html =
      Floki.parse_document!(
        ~s(<html><head><title>AskFedi</title><meta name="description" content="Plain description"><meta property="og:description" content="Social description"></head></html>)
      )

    assert TwitterCard.parse(html, %{})["description"] == "Social description"
  end

  test "does not turn a title-only page into a rich card" do
    html = Floki.parse_document!("<html><head><title>Title only</title></head></html>")

    assert TwitterCard.parse(html, %{}) == %{}
  end
end

# end of twitter_card_plain_description_test.exs
