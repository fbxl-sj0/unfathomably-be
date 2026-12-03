# Project: Unfathomably tests
# File: neo_db_metadata_text_projection_test.exs
# Purpose: Qualify bounded, read-time recovery of legacy catalogue labels.
# Responsibilities: Localized text, encoded metadata and hostile nesting limits.
# This file does not migrate records or evaluate metadata as source code.

defmodule Pleroma.NeoDBMetadataTextProjectionTest do
  use ExUnit.Case, async: true

  alias Pleroma.NeoDBMetadataText

  test "plain catalogue strings keep their text" do
    assert NeoDBMetadataText.first(%{"name" => "  Arrival  "}, ["name"]) == "Arrival"
  end

  test "Markdown plainText maps are decoded" do
    assert NeoDBMetadataText.first(%{"name" => %{"plainText" => "Arrival"}}, ["name"]) ==
             "Arrival"
  end

  test "localized labels can wrap a Markdown map" do
    value = [%{"lang" => "en", "text" => %{"plainText" => "A useful description"}}]
    assert NeoDBMetadataText.first(%{"labels" => value}, ["labels"]) == "A useful description"
  end

  test "blank and malformed localized labels do not suppress usable text" do
    labels = [%{"text" => " "}, %{"text" => 42}, %{"text" => "Usable"}]
    assert NeoDBMetadataText.first(%{"labels" => labels}, ["labels"]) == "Usable"
  end

  test "a malformed preferred field falls back to the next catalogue field" do
    assert NeoDBMetadataText.first(%{"name" => %{}, "title" => "Fallback"}, ["name", "title"]) ==
             "Fallback"
  end

  test "encoded localized label arrays are decoded without evaluation" do
    labels = Jason.encode!([%{"text" => %{"plainText" => "Encoded"}}])
    assert NeoDBMetadataText.first(%{"labels" => labels}, ["labels"]) == "Encoded"
  end

  test "JSON escapes keep their normal text semantics" do
    encoded = Jason.encode!(%{"plainText" => "O'Brien\nSecond line"})
    assert NeoDBMetadataText.first(%{"name" => encoded}, ["name"]) == "O'Brien\nSecond line"
  end

  test "ordinary titles beginning with a bracket are not mistaken for metadata" do
    assert NeoDBMetadataText.first(%{"name" => "[REC]"}, ["name"]) == "[REC]"
  end

  test "simple old Python representations remain readable" do
    value = "{'plainText': 'Legacy', '__typename': 'Markdown'}"
    assert NeoDBMetadataText.first(%{"name" => value}, ["name"]) == "Legacy"
  end

  test "unsupported legacy escapes fall back instead of exposing representation syntax" do
    value = "{'plainText': 'O\\'Brien'}"

    assert NeoDBMetadataText.first(%{"name" => value, "title" => "Fallback"}, ["name", "title"]) ==
             "Fallback"
  end

  test "oversized encoded metadata is not parsed" do
    value = Jason.encode!(%{"plainText" => String.duplicate("T", 16_384)})

    assert NeoDBMetadataText.first(%{"name" => value, "title" => "Fallback"}, ["name", "title"]) ==
             "Fallback"
  end

  test "nested remote wrappers are bounded" do
    nested = Enum.reduce(1..8, "Deep", fn _index, value -> %{"text" => value} end)

    assert NeoDBMetadataText.first(%{"name" => nested, "title" => "Fallback"}, ["name", "title"]) ==
             "Fallback"
  end

  test "localized label scans have a fixed bound" do
    labels = List.duplicate(%{"text" => ""}, 32) ++ [%{"text" => "Beyond limit"}]

    assert NeoDBMetadataText.first(%{"labels" => labels, "title" => "Fallback"}, [
             "labels",
             "title"
           ]) ==
             "Fallback"
  end
end

# end of neo_db_metadata_text_projection_test.exs
