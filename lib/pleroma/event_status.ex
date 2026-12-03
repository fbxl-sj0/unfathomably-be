# Project: Unfathomably BE
# File: event_status.ex
# Purpose: Normalize organizer status and derive an event lifecycle from its schedule.
# Event access, persistence, and user-facing labels belong to callers.

defmodule Pleroma.EventStatus do
  # Compact terms and their absolute vocabulary URLs fit in this bound.
  @max_status_bytes 1024

  @doc "Returns the explicit lifecycle status, or nil when the producer omitted it."
  def from_object(%{} = data) do
    # An unknown newer term must not bring back a stale legacy status.
    value =
      Enum.find([data["eventStatus"], data["ical:status"], data["status"]], fn
        value when is_binary(value) -> value != ""
        _ -> false
      end)

    normalize(value)
  end

  @doc "Returns the organizer lifecycle when explicit, otherwise derives it from ISO 8601 dates."
  def lifecycle(status, _begins_at, _ends_at)
      when status in ~w[cancelled postponed rescheduled moved_online tentative],
      do: status

  def lifecycle(_status, begins_at, ends_at), do: schedule_lifecycle(begins_at, ends_at)

  defp schedule_lifecycle(begins_at, ends_at) do
    now = DateTime.utc_now()

    case {parse_datetime(begins_at), parse_datetime(ends_at)} do
      {{:ok, begins}, {:ok, ends}} ->
        cond do
          DateTime.compare(ends, now) == :lt -> "past"
          DateTime.compare(begins, now) in [:lt, :eq] -> "ongoing"
          true -> "upcoming"
        end

      {{:ok, begins}, :error} ->
        if DateTime.compare(begins, now) == :gt, do: "upcoming", else: "ongoing"

      _ ->
        "unknown"
    end
  end

  defp parse_datetime(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} -> {:ok, datetime}
      _ -> :error
    end
  end

  defp parse_datetime(_value), do: :error

  defp normalize(value) when is_binary(value) and byte_size(value) <= @max_status_bytes do
    term = value |> String.trim() |> String.downcase() |> String.split(~r/[\/#:]/) |> List.last()

    case term do
      value when value in ~w[eventscheduled scheduled confirmed] -> "scheduled"
      value when value in ~w[eventcancelled eventcanceled cancelled canceled] -> "cancelled"
      value when value in ~w[eventpostponed postponed] -> "postponed"
      value when value in ~w[eventrescheduled rescheduled] -> "rescheduled"
      value when value in ~w[eventmovedonline movedonline moved_online] -> "moved_online"
      value when value in ~w[eventtentative tentative] -> "tentative"
      _ -> nil
    end
  end

  defp normalize(_value), do: nil
end

# end of event_status.ex
