# Project: Unfathomably BE notification filtering
# File: filter_content_test.exs
# Purpose: Keep optional object content from crashing notification delivery.
# Responsibilities: Text matching and absent, malformed, or unavailable content.
# This file does not fetch remote objects or produce production notifications.

defmodule Pleroma.Notification.FilterContentTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Activity
  alias Pleroma.Filter
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.User

  @recipient "https://local.example/users/reader"
  @actor "https://remote.example/users/author"

  for {content, label} <- [
        {nil, "nil"},
        {42, "integer"},
        {1.5, "float"},
        {true, "boolean"},
        {[], "empty list"},
        {%{}, "map"},
        {["blocked"], "text list"}
      ] do
    test "does not filter malformed #{label} content" do
      object = %Object{data: %{"actor" => @actor, "content" => unquote(Macro.escape(content))}}

      refute filtered?(object)
    end
  end

  test "does not filter an object with no content field" do
    refute filtered?(%Object{data: %{"actor" => @actor, "type" => "Document"}})
  end

  test "does not filter empty text" do
    refute filtered?(%Object{data: %{"actor" => @actor, "content" => ""}})
  end

  test "still filters matching text" do
    assert filtered?(%Object{data: %{"actor" => @actor, "content" => "A blocked phrase"}})
  end

  test "does not filter nonmatching text" do
    refute filtered?(%Object{data: %{"actor" => @actor, "content" => "An ordinary phrase"}})
  end

  test "does not filter the recipient's own text" do
    refute filtered?(%Object{data: %{"actor" => @recipient, "content" => "blocked"}})
  end

  test "does not filter an uncached object" do
    refute filtered?(nil)
  end

  test "does not filter when the recipient has no active pattern" do
    object = %Object{data: %{"actor" => @actor, "content" => "blocked"}}

    refute filtered?(object, nil)
  end

  defp filtered?(object, regex \\ ~r/blocked/iu) do
    activity = %Activity{data: %{"actor" => @actor, "type" => "Create"}}
    recipient = %User{ap_id: @recipient}

    with_mocks([
      {Object, [], [normalize: fn ^activity, [fetch: false] -> object end]},
      {Filter, [], [compose_regex: fn ^recipient, :re -> regex end]}
    ]) do
      Notification.skip?(:filtered, activity, recipient, [])
    end
  end
end

# end of filter_content_test.exs
