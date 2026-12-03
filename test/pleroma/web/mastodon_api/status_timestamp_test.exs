# Project: Unfathomably backend
# File: status_timestamp_test.exs
# Purpose: Qualify native-object dates without a live database or remote peer.
# Responsibilities: Date precedence, JSON-LD literals and receipt fallbacks.
# This file does not replace status rendering or federation workflow tests.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.StatusTimestampTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.MastodonAPI.StatusTimestamp

  @author_date "2026-11-06T13:03:35.114Z"
  @rendered_date "2026-11-06T13:03:35.000Z"
  @received ~N[2026-11-06 13:03:39]

  test "keeps the normal ActivityStreams publication timestamp" do
    object = %{data: %{"dc:created" => @author_date}, inserted_at: @received}

    assert StatusTimestamp.created_at("2026-01-02T03:04:05.000Z", object) ==
             "2026-01-02T03:04:05.000Z"
  end

  test "uses Dublin Core creation instead of a later receipt timestamp" do
    object = %{data: %{"dc:created" => @author_date}, inserted_at: @received}
    assert StatusTimestamp.created_at("", object) == @rendered_date
  end

  test "accepts the dcterms compact alias" do
    assert StatusTimestamp.created_at(nil, %{data: %{"dcterms:created" => @author_date}}) ==
             @rendered_date
  end

  test "accepts the expanded Dublin Core creation predicate" do
    object = %{data: %{"http://purl.org/dc/terms/created" => @author_date}}
    assert StatusTimestamp.created_at("", object) == @rendered_date
  end

  test "accepts a JSON-LD date literal" do
    object = %{data: %{"dc:created" => %{"@value" => @author_date}}}
    assert StatusTimestamp.created_at("", object) == @rendered_date
  end

  test "skips malformed native dates before using the persisted receipt" do
    object = %{data: %{"dc:created" => "not a date"}, inserted_at: @received}
    assert StatusTimestamp.created_at("", object) == "2026-11-06T13:03:39.000Z"
  end

  test "uses the activity receipt when the object has no timestamp" do
    assert StatusTimestamp.created_at("", %{data: %{}}, @received) ==
             "2026-11-06T13:03:39.000Z"
  end

  test "handles an absent object for an undated boost" do
    assert StatusTimestamp.created_at(nil, nil, @received) == "2026-11-06T13:03:39.000Z"
  end

  test "does not invent a date when no persisted timestamp exists" do
    assert StatusTimestamp.created_at("", nil) == ""
  end
end

# end of status_timestamp_test.exs
