# Project: Unfathomably native editing
# File: native_object_revision_test.exs
# Purpose: Protect stale-edit detection and precise advancing timestamps.
# Responsibilities: Legacy timestamps, bounded inputs and clock rollback.
# This file does not publish activities or replace database race tests.

defmodule Pleroma.Web.ActivityPub.NativeObjectRevisionTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.NativeObjectRevision, as: Revision

  test "published is the initial revision and matching edits remain valid" do
    data = %{"published" => "2026-10-14T12:00:00Z"}
    assert Revision.current(data) == data["published"]
    assert Revision.validate(data, data["published"]) == :ok
    assert Revision.validate(data, nil) == :ok
  end

  test "a newer content revision rejects an older editor" do
    data = %{"published" => "2026-10-14T12:00:00Z", "updated" => "2026-10-14T12:00:00.000001Z"}

    assert Revision.validate(data, data["published"]) ==
             {:error, {:stale_native_edit, data["updated"]}}
  end

  test "malformed and oversized revisions are rejected" do
    for value <- [false, 42, [], %{}, String.duplicate("x", 129)] do
      assert {:error, "Invalid native edit revision"} = Revision.validate(%{}, value)
    end
  end

  test "a future prior timestamp still advances by one microsecond" do
    previous = DateTime.utc_now() |> DateTime.add(3600, :second)
    next = Revision.next_timestamp(%{"updated" => DateTime.to_iso8601(previous)})
    assert {:ok, parsed, 0} = DateTime.from_iso8601(next)
    assert DateTime.diff(parsed, previous, :microsecond) == 1
  end

  test "a malformed old timestamp does not prevent issuing a valid revision" do
    assert {:ok, _next, 0} = DateTime.from_iso8601(Revision.next_timestamp(%{"updated" => "bad"}))
  end

  test "advancing a second-precision future revision retains the fractional increment" do
    previous = DateTime.utc_now() |> DateTime.add(3600, :second) |> DateTime.truncate(:second)
    next = Revision.next_timestamp(%{"updated" => DateTime.to_iso8601(previous)})
    assert {:ok, parsed, 0} = DateTime.from_iso8601(next)
    assert DateTime.diff(parsed, previous, :microsecond) == 1
    assert elem(parsed.microsecond, 1) == 6
  end
end

# end of native_object_revision_test.exs
