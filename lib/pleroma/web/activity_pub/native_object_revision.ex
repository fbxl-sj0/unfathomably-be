# Project: Unfathomably native editing
# File: native_object_revision.ex
# Purpose: Compare editor snapshots and issue precise native update revisions.
# Responsibilities: Bounded revision inputs and strictly advancing timestamps.
# This file does not authorize users, lock rows or publish activities.

defmodule Pleroma.Web.ActivityPub.NativeObjectRevision do
  def current(data), do: data["updated"] || data["published"]

  def validate(_data, nil), do: :ok

  def validate(data, expected) when is_binary(expected) and byte_size(expected) <= 128 do
    if current(data) == expected,
      do: :ok,
      else: {:error, {:stale_native_edit, current(data)}}
  end

  def validate(_data, _expected), do: {:error, "Invalid native edit revision"}

  # Second-resolution timestamps cannot distinguish two quick saves. Advance
  # past the prior revision even if the wall clock has moved backwards.
  def next_timestamp(data) do
    now = DateTime.utc_now()

    next =
      case current(data) do
        value when is_binary(value) ->
          case DateTime.from_iso8601(value) do
            {:ok, previous, _offset} ->
              if DateTime.compare(now, previous) == :gt,
                do: now,
                else: DateTime.add(previous, 1, :microsecond)

            _ ->
              now
          end

        _ ->
          now
      end

    # Parsing an older timestamp retains its zero fractional precision.
    # Serialize all six digits so a one-microsecond advance remains visible.
    next = %{next | microsecond: {elem(next.microsecond, 0), 6}}
    DateTime.to_iso8601(next)
  end
end

# end of native_object_revision.ex
