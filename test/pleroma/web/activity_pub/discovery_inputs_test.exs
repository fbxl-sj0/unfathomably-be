# Project: Unfathomably discovery communications
# File: discovery_inputs_test.exs
# Purpose: Verify the shared pagination boundary used by discovery providers.
# Responsibilities: Cover complete parsing, clamping and invalid configuration.
# Does not contact providers or duplicate adapter-specific response tests.
defmodule Pleroma.Web.ActivityPub.DiscoveryInputsTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.DiscoveryInputs

  test "accepts complete integer inputs and clamps both boundaries" do
    for {value, expected} <- [{4, 4}, {"4", 4}, {-2, 1}, {"-2", 1}, {50, 20}, {"50", 20}] do
      assert DiscoveryInputs.bounded_integer(value, 12, 1, 20) == expected
    end
  end

  test "uses the caller default for malformed or missing values" do
    for value <- [nil, "", "4extra", " 4", "4 ", "4.0", 4.0, false, %{}, []] do
      assert DiscoveryInputs.bounded_integer(value, 12, 1, 20) == 12
    end
  end

  test "clamps defaults and preserves zero offsets" do
    assert DiscoveryInputs.bounded_integer(nil, 40, 1, 20) == 20
    assert DiscoveryInputs.bounded_integer("0", 8, 0, 5_000) == 0
    assert DiscoveryInputs.bounded_integer(nil, -2, 0, 5_000) == 0
  end

  test "rejects a reversed range instead of returning an out-of-range result" do
    assert_raise FunctionClauseError, fn ->
      DiscoveryInputs.bounded_integer("4", 12, 20, 1)
    end
  end
end

# end of discovery_inputs_test.exs
