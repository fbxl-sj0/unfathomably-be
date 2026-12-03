# Project: Unfathomably BE ActivityPub tests
# File: recipient_normalization_test.exs
# Purpose: Guard recipient normalization against malformed peer addressing.
# Responsibilities: Verify nested recipient arrays flatten and invalid values drop.
# Does not resolve actors, publish activities or change recipient policy.
defmodule Pleroma.Web.ActivityPub.RecipientNormalizationTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.ActivityPub

  @actor "https://example.test/users/author"
  @alice "https://example.test/users/alice"
  @bob "https://example.test/users/bob"
  @carol "https://example.test/users/carol"
  @dave "https://example.test/users/dave"

  test "flattens nested recipient arrays and drops malformed members" do
    activity = %{
      "type" => "Create",
      "actor" => @actor,
      "to" => [
        @alice,
        [[@bob]],
        %{"id" => @carol},
        %{"href" => @dave},
        7,
        nil,
        %{"type" => "Group"}
      ],
      "cc" => []
    }

    {recipients, to, cc} = ActivityPub.get_recipients(activity)

    assert to == [@alice, @bob, @carol, @dave]
    assert cc == []
    assert Enum.sort(recipients) == Enum.sort([@alice, @bob, @carol, @dave, @actor])
    assert Enum.all?(recipients, &is_binary/1)
  end
end

# end of recipient_normalization_test.exs
