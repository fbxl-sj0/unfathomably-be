# Project: Unfathomably BE WebSocket streaming tests
# File: websocket_queue_limit_test.exs
# Purpose: Verify aggregate pending-message byte limits.
# Responsibilities: Cover accepted queues, aggregate overflow, and invalid input.
# This file does not open sockets or create persisted activities.
defmodule Pleroma.Web.MastodonAPI.WebsocketQueueLimitTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.MastodonAPI.WebsocketQueueLimit

  test "accepts pending messages below the aggregate byte limit" do
    assert :ok = WebsocketQueueLimit.validate([{:event, "small"}, {:ping, ""}])
  end

  test "rejects aggregate backlog above the byte limit" do
    maximum = WebsocketQueueLimit.max_pending_bytes()
    payload = :binary.copy("x", div(maximum, 2) + 1024)

    assert :erlang.external_size({:event, payload}) < maximum

    assert {:error, {:pending_bytes_exceeded, bytes, ^maximum}} =
             WebsocketQueueLimit.validate([{:event, payload}, {:event, payload}])

    assert bytes > maximum
  end

  test "counts the event being processed with the queued mailbox" do
    maximum = WebsocketQueueLimit.max_pending_bytes()
    payload = :binary.copy("x", div(maximum, 2) + 1024)
    current_message = {:event, payload}
    queued_message = {:event, payload}

    assert :erlang.external_size(current_message) < maximum

    assert {:error, {:pending_bytes_exceeded, bytes, ^maximum}} =
             WebsocketQueueLimit.validate([queued_message], current_message)

    assert bytes > maximum
  end

  test "counts an oversized active event even when the mailbox is empty" do
    maximum = WebsocketQueueLimit.max_pending_bytes()
    current_message = {:event, :binary.copy("x", maximum + 1)}

    assert {:error, {:pending_bytes_exceeded, bytes, ^maximum}} =
             WebsocketQueueLimit.validate([], current_message)

    assert bytes > maximum
  end

  test "rejects an unreadable mailbox value instead of assuming it is small" do
    assert {:error, {:pending_bytes_exceeded, bytes, maximum}} =
             WebsocketQueueLimit.validate(:unavailable)

    assert bytes == maximum + 1
    assert maximum == WebsocketQueueLimit.max_pending_bytes()
  end

  test "rejects an unreadable mailbox when an active event is supplied" do
    assert {:error, {:pending_bytes_exceeded, bytes, maximum}} =
             WebsocketQueueLimit.validate(:unavailable, {:event, "small"})

    assert bytes == maximum + 1
    assert maximum == WebsocketQueueLimit.max_pending_bytes()
  end
end

# End of websocket_queue_limit_test.exs
