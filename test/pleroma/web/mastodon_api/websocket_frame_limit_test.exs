# Project: Unfathomably BE WebSocket streaming tests
# File: websocket_frame_limit_test.exs
# Purpose: Verify the outgoing WebSocket frame byte limit at its boundaries.
# Responsibilities: Cover accepted, oversized, and non-binary frame values.
# This file does not open sockets or create persisted activities.
defmodule Pleroma.Web.MastodonAPI.WebsocketFrameLimitTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.MastodonAPI.WebsocketFrameLimit

  test "accepts a frame at the configured byte limit and rejects the next byte" do
    max_bytes = WebsocketFrameLimit.max_frame_bytes()
    over_limit = max_bytes + 1
    frame = :binary.copy("x", over_limit)

    assert :ok = WebsocketFrameLimit.validate(binary_part(frame, 0, max_bytes))

    assert {:error, {:frame_too_large, ^over_limit, ^max_bytes}} =
             WebsocketFrameLimit.validate(frame)
  end

  test "rejects non-binary frame values" do
    assert {:error, :not_binary} = WebsocketFrameLimit.validate(nil)
    assert {:error, :not_binary} = WebsocketFrameLimit.validate(%{})
  end
end

# End of websocket_frame_limit_test.exs
