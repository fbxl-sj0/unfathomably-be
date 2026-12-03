# Project: Unfathomably
# File: neo_db_metadata_text_test.exs
# Purpose: Keep NeoDB catalogue descriptions useful across old metadata shapes.
# Responsibilities: Cover plain text, rich-text maps, and legacy encoded values.
# This file intentionally does not perform remote fetches or database writes.

defmodule Pleroma.NeoDBMetadataTextTest do
  use ExUnit.Case, async: true

  alias Pleroma.NeoDBMetadataText

  test "prefers plainText from a rich-text map" do
    item = %{
      "description" => %{"plainText" => "A book about gardens", "__typename" => "Markdown"},
      "brief" => "Fallback"
    }

    assert NeoDBMetadataText.first(item, ["description", "brief"]) == "A book about gardens"
  end

  test "reads a JSON-encoded rich-text value" do
    item = %{"description" => ~s({"plainText":"A filmed journey"})}

    assert NeoDBMetadataText.first(item, ["description", "brief"]) == "A filmed journey"
  end

  test "reads a simple legacy Python representation without evaluating it" do
    item = %{"description" => "{'plainText': 'An old review', '__typename': 'Markdown'}"}

    assert NeoDBMetadataText.first(item, ["description", "brief"]) == "An old review"
  end

  test "falls back to brief when a rich-text map has no display text" do
    item = %{"description" => %{"__typename" => "Markdown"}, "brief" => "Fallback"}

    assert NeoDBMetadataText.first(item, ["description", "brief"]) == "Fallback"
  end
end

# end of neo_db_metadata_text_test.exs
