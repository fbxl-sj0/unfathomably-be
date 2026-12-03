# Project: Unfathomably BE WebSocket streaming
# File: websocket_frame_limit.ex
# Purpose: Bound the size of serialized frames sent to streaming clients.
# Responsibilities: Validate outgoing frame byte lengths before transport.
# This file does not render statuses or manage socket lifecycle.
defmodule Pleroma.Web.MastodonAPI.WebsocketFrameLimit do
  # Keep a single rendered event from consuming an unbounded amount of socket
  # buffer space. The existing mailbox-count guard separately bounds event bursts.
  @max_frame_bytes 8 * 1024 * 1024

  @doc false
  @spec max_frame_bytes() :: pos_integer()
  def max_frame_bytes, do: @max_frame_bytes

  @spec validate(term()) ::
          :ok
          | {:error, :not_binary}
          | {:error, {:frame_too_large, non_neg_integer(), pos_integer()}}
  def validate(frame) when is_binary(frame) do
    frame_bytes = byte_size(frame)

    if frame_bytes <= @max_frame_bytes do
      :ok
    else
      {:error, {:frame_too_large, frame_bytes, @max_frame_bytes}}
    end
  end

  def validate(_frame), do: {:error, :not_binary}
end

# End of websocket_frame_limit.ex
