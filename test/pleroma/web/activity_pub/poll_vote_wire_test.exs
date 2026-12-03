# Project: Unfathomably ActivityPub federation tests
# File: poll_vote_wire_test.exs
# Purpose: Protect the ActivityPub poll-vote wire representation.
# Responsibilities: Verify poll vote conversion and preservation of other activities.
# This file intentionally does not require database or network services.

defmodule Pleroma.Web.ActivityPub.PollVoteWireTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.PollVoteWire

  test "serializes a stored poll Answer as an ActivityStreams Note vote" do
    answer = %{
      "id" => "https://local.example/votes/1",
      "type" => "Answer",
      "attributedTo" => "https://local.example/users/voter",
      "name" => "Option A",
      "inReplyTo" => "https://remote.example/posts/poll-1",
      "to" => ["https://remote.example/users/author"]
    }

    activity = %{
      "id" => "https://local.example/activities/vote-1",
      "type" => "Create",
      "actor" => "https://local.example/users/voter",
      "object" => answer
    }

    assert PollVoteWire.prepare(activity) == %{
             activity
             | "object" => Map.put(answer, "type", "Note")
           }
  end

  test "leaves non-poll Answer objects unchanged" do
    activity = %{
      "type" => "Create",
      "object" => %{"type" => "Answer", "name" => "Answer without a poll parent"}
    }

    assert PollVoteWire.prepare(activity) == activity
  end

  test "leaves non-Answer activities unchanged" do
    activity = %{"type" => "Create", "object" => %{"type" => "Note", "content" => "post"}}

    assert PollVoteWire.prepare(activity) == activity
  end
end

# end of poll_vote_wire_test.exs
