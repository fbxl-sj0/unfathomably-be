# Project: Unfathomably
# File: fedi_buzz_connector_test.exs
# Purpose: Keep streamed FediBuzz event chunks consumable by the connector.
# Responsibilities: Cover connection state and fragmented server-sent events.
# This file intentionally does not contact the remote service or create data.

defmodule Pleroma.Web.ActivityPub.FediBuzzConnectorTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.FediBuzzConnector

  test "consumes fragmented event-stream chunks and dispatches the event" do
    chunks = [
      "event: update\ndata: {\"uri\":\"https://example.social/objects/1\",",
      "\"content\":\"hello\"}\n\n"
    ]

    state = FediBuzzConnector.consume_chunks(chunks, self())

    assert_receive {:fedibuzz_connected, connected_task}
    assert is_pid(connected_task)

    assert_receive {:fedibuzz_event, "update",
                    %{"uri" => "https://example.social/objects/1", "content" => "hello"}}

    assert state.connected
    assert state.buffer == ""
  end
end

# end of fedi_buzz_connector_test.exs
