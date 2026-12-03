# Project: Unfathomably ActivityPub validation tests
# File: indexed_recipients_test.exs
# Purpose: Exercise the narrow sparse-index JSON recipient compatibility path.
# Responsibilities: Verify normalization, invalid-shape rejection and bounds.
# Does not resolve actors, send federation activities or alter list semantics.
defmodule Pleroma.EctoType.ActivityPub.ObjectValidators.IndexedRecipientsTest do
  use ExUnit.Case, async: true

  alias Pleroma.EctoType.ActivityPub.ObjectValidators.Recipients

  @alice "https://example.org/users/alice"
  @bob "https://example.org/users/bob"

  test "normalizes sparse indexed objects using the existing list order" do
    assert {:ok, [@alice, @bob]} =
             Recipients.cast(%{"0" => @bob, "2" => @alice, "9999999999" => @bob})
  end

  test "accepts indexed object identifiers without preserving the wrapper" do
    assert {:ok, [@alice, @bob]} =
             Recipients.cast(%{"0" => %{"id" => @alice}, "4" => @bob})
  end

  test "preserves singleton object identifier casting" do
    assert {:ok, [@alice]} = Recipients.cast(%{"id" => @alice})
  end

  test "does not reinterpret named or empty objects as recipient arrays" do
    assert :error = Recipients.cast(%{})
    assert :error = Recipients.cast(%{"audience" => @alice})
    assert :error = Recipients.cast(%{"0" => @alice, "to" => @bob})
  end

  test "rejects noncanonical, nonstring and oversized indexes" do
    for index <- ["", "00", "01", "-1", "+1", "1.0", " 1", "1 ", "1\n", "10000000000", 0] do
      assert :error = Recipients.cast(%{index => @alice}), inspect(index)
    end
  end

  test "rejects an indexed object rather than silently dropping invalid recipients" do
    for recipient <- [nil, 7, "not-an-actor", [], %{"0" => @alice}, %{"id" => nil}] do
      assert :error = Recipients.cast(%{"0" => @alice, "2" => recipient}), inspect(recipient)
    end
  end

  test "bounds object entries without expanding sparse indexes" do
    accepted = Map.new(0..1_023, fn index -> {Integer.to_string(index), @alice} end)

    assert {:ok, [@alice]} = Recipients.cast(accepted)
    assert :error = Recipients.cast(Map.put(accepted, "1024", @bob))
  end

  test "retains the established invalid-entry behavior for actual arrays" do
    assert {:ok, [@alice]} = Recipients.cast([nil, @alice, "not-an-actor", @alice])
  end
end

# end of indexed_recipients_test.exs
