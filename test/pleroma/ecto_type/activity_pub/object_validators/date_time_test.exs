# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# Project: Unfathomably BE ActivityPub validator tests
# File: date_time_test.exs
# Purpose: Cover accepted and rejected ActivityStreams date-time values.
# Responsibilities: Check parsing, UTC normalization, and malformed input.
# This file intentionally does not exercise unrelated validator fields.

defmodule Pleroma.EctoType.ActivityPub.ObjectValidators.DateTimeTest do
  alias Pleroma.EctoType.ActivityPub.ObjectValidators.DateTime
  use Pleroma.DataCase, async: true

  test "it validates an xsd:Datetime" do
    valid_strings = [
      "2004-04-12T13:20:00",
      "2004-04-12T13:20:15.5",
      "2004-04-12T13:20:00-05:00",
      "2004-04-12T13:20:00Z",
      "2004-04-12T13:20",
      "2004-04-12T13:20Z",
      "2004-04-12T13:20-05:00",
      "2004-04-12T13:20.5Z",
      "2004-04-12T13:20.5-05:00"
    ]

    invalid_strings = [
      "2004-04-1213:20:00",
      "99-04-12T13:00",
      "2004-04-12",
      "2004-04-12T13:20.",
      "2004-02-31T13:20"
    ]

    assert {:ok, "2004-04-01T12:00:00Z"} == DateTime.cast("2004-04-01T12:00:00Z")
    assert {:ok, "2004-04-12T13:20:00Z"} == DateTime.cast("2004-04-12T13:20")
    assert {:ok, "2004-04-12T18:20:00Z"} == DateTime.cast("2004-04-12T13:20-05:00")
    assert {:ok, "2004-04-12T13:20:00.5Z"} == DateTime.cast("2004-04-12T13:20.5Z")
    assert {:ok, "2004-04-12T18:20:00.5Z"} == DateTime.cast("2004-04-12T13:20.5-05:00")

    Enum.each(valid_strings, fn date_time ->
      result = DateTime.cast(date_time)
      assert {:ok, _} = result
    end)

    Enum.each(invalid_strings, fn date_time ->
      result = DateTime.cast(date_time)
      assert :error == result
    end)
  end
end

# end of date_time_test.exs
