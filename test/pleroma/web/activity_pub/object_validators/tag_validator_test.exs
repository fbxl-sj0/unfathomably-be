# Project: Unfathomably ActivityPub validation
#
# File: tag_validator_test.exs
#
# Purpose:
#
#   Protect the optional ActivityPub hashtag boundary from oversized names.
#
# Responsibilities:
#
#   * verify the indexed-name byte limit at and beyond its boundary
#   * ensure case conversion cannot expand a name beyond that limit
#
# This file intentionally does NOT test inbox delivery or hashtag persistence.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.TagValidatorTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.ObjectValidators.TagValidator

  @max_hashtag_name_bytes 2_048

  test "accepts a hashtag name at the byte limit" do
    name = String.duplicate("a", @max_hashtag_name_bytes)

    changeset = TagValidator.cast_data(%{"type" => "Hashtag", "name" => name})

    assert changeset.valid?
    assert changeset.changes.name == name
  end

  test "preserves underscores in WordPress-style hashtag names" do
    name = "veranda_vestli"

    changeset = TagValidator.cast_data(%{"type" => "Hashtag", "name" => name})

    assert changeset.valid?
    assert changeset.changes.name == name
  end

  test "ignores a hashtag name larger than the byte limit" do
    name = String.duplicate("a", @max_hashtag_name_bytes + 1)

    changeset = TagValidator.cast_data(%{"type" => "Hashtag", "name" => name})

    assert changeset.action == :ignore
    refute Map.has_key?(changeset.changes, :name)
  end

  test "ignores a name whose lowercase form expands beyond the byte limit" do
    name = String.duplicate("\u0130", div(@max_hashtag_name_bytes, 2))
    assert byte_size(name) == @max_hashtag_name_bytes

    changeset = TagValidator.cast_data(%{"type" => "Hashtag", "name" => name})

    assert changeset.action == :ignore
    refute Map.has_key?(changeset.changes, :name)
  end
end

# end of tag_validator_test.exs
