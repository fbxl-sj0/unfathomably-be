# Project: Unfathomably BE WebSocket streaming
# File: websocket_queue_limit.ex
# Purpose: Bound memory retained by pending and currently handled WebSocket messages.
# Responsibilities: Estimate term sizes and enforce a per-connection byte budget.
# This file does not measure Cowboy's or the operating system's TCP send buffer.
defmodule Pleroma.Web.MastodonAPI.WebsocketQueueLimit do
  # The external term size counts referenced binary payloads, which makes this
  # a conservative queue budget rather than an exact measurement of BEAM heap use.
  @max_pending_bytes 8 * 1024 * 1024

  @spec max_pending_bytes() :: pos_integer()
  def max_pending_bytes, do: @max_pending_bytes

  @spec validate([term()]) ::
          :ok | {:error, {:pending_bytes_exceeded, non_neg_integer(), pos_integer()}}
  def validate(messages) when is_list(messages) do
    validate_messages(messages, 0)
  end

  def validate(_messages),
    do: {:error, {:pending_bytes_exceeded, @max_pending_bytes + 1, @max_pending_bytes}}

  @spec validate([term()], term()) ::
          :ok | {:error, {:pending_bytes_exceeded, non_neg_integer(), pos_integer()}}
  def validate(messages, current_message) when is_list(messages) do
    validate_messages([current_message | messages], 0)
  end

  def validate(_messages, _current_message) do
    {:error, {:pending_bytes_exceeded, @max_pending_bytes + 1, @max_pending_bytes}}
  end

  defp validate_messages([], _bytes), do: :ok

  defp validate_messages([message | remaining], bytes) do
    next_bytes = bytes + safe_external_size(message)

    if next_bytes > @max_pending_bytes do
      {:error, {:pending_bytes_exceeded, next_bytes, @max_pending_bytes}}
    else
      validate_messages(remaining, next_bytes)
    end
  end

  defp safe_external_size(message) do
    :erlang.external_size(message)
  rescue
    _error -> @max_pending_bytes + 1
  catch
    _kind, _reason -> @max_pending_bytes + 1
  end
end

# End of websocket_queue_limit.ex
