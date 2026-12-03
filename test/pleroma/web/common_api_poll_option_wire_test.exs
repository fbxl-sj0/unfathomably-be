# Project: Unfathomably BE
# File: common_api_poll_option_wire_test.exs
# Purpose: Keep outbound ActivityPub poll option names as plain text.
# Responsibilities: Cover poll option normalization before Question serialization.
# This file intentionally does not test poll voting or API rendering.

defmodule Pleroma.Web.CommonApiPollOptionWireTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.CommonAPI.Utils

  test "poll option names preserve literal text instead of interpreting it as HTML" do
    assert {:ok, {%{"oneOf" => options}, _emoji}} =
             Utils.make_poll_data(%{
               poll: %{options: ["<strong>Choice</strong>", "Plain"], expires_in: 60}
             })

    assert [%{"name" => "<strong>Choice</strong>"}, %{"name" => "Plain"}] = options
  end
end

# end of common_api_poll_option_wire_test.exs
