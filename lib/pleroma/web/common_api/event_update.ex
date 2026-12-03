# Project: Unfathomably event editing
# File: event_update.ex
# Purpose: Translate partial API changes without erasing omitted event fields.
# Responsibilities: Fixed request keys, date defaults and explicit field ownership.
# Does not persist, authorize actors, fetch places or invalidate caches.

defmodule Pleroma.Web.CommonAPI.EventUpdate do
  @moduledoc false

  @request_fields ~w[name status banner_id start_time end_time timezone location_id join_mode language content_type generator]a
  @field_groups %{
    name: ~w[name],
    status: ~w[content source tag emoji],
    banner_id: ~w[attachment],
    start_time: ~w[startTime],
    end_time: ~w[endTime],
    timezone: ~w[timezone],
    location_id: ~w[location location_id location_provider],
    join_mode: ~w[joinMode],
    language: ~w[language],
    generator: ~w[generator]
  }

  def prepare(original, changes, kept) when is_map(changes) do
    with {:ok, patch} <- normalize(changes),
         {:ok, start_time} <- default_date(original, patch, :start_time, "startTime"),
         {:ok, end_time} <- default_date(original, patch, :end_time, "endTime") do
      params =
        %{
          name: original["name"],
          # Unchanged content is not reconstructed. An empty draft avoids
          # re-parsing a large stored description for a date or place edit.
          status: "",
          content_type: source_type(original),
          start_time: start_time,
          end_time: end_time,
          timezone: Map.get(patch, :timezone, original["timezone"]),
          join_mode: original["joinMode"] || "free",
          language: original["language"]
        }
        |> Map.merge(patch)
        |> Map.merge(kept)

      if valid_params?(params),
        do: {:ok, params, patch},
        else: {:error, :invalid_event}
    end
  end

  def prepare(_original, _changes, _kept), do: {:error, :invalid_event}

  def apply(original, draft, patch, location) do
    fields =
      patch
      |> Map.keys()
      |> Enum.flat_map(&Map.get(@field_groups, &1, []))

    fields =
      if is_nil(location),
        do: fields,
        else: fields ++ @field_groups.location_id

    # A missing request key retains the stored value. A present null owns its
    # field group even when Builder intentionally omits that group in the draft.
    # This removes a cleared place/end/banner without deleting unrelated data.
    original
    |> Map.drop(fields)
    |> Map.merge(Map.take(draft, fields))
  end

  defp normalize(changes) do
    Enum.reduce_while(@request_fields, {:ok, %{}}, fn key, {:ok, patch} ->
      string_key = Atom.to_string(key)

      case {Map.fetch(changes, key), Map.fetch(changes, string_key)} do
        {{:ok, value}, {:ok, other}} when value != other ->
          {:halt, {:error, :invalid_event}}

        {{:ok, value}, _} ->
          {:cont, {:ok, Map.put(patch, key, value)}}

        {:error, {:ok, value}} ->
          {:cont, {:ok, Map.put(patch, key, value)}}

        {:error, :error} ->
          {:cont, {:ok, patch}}
      end
    end)
  end

  defp default_date(original, patch, request, field) do
    if Map.has_key?(patch, request) do
      {:ok, patch[request]}
    else
      case original[field] do
        nil ->
          {:ok, nil}

        value when is_binary(value) ->
          case DateTime.from_iso8601(value) do
            {:ok, date, _} -> {:ok, date}
            _ -> {:error, :invalid_event}
          end

        _ ->
          {:error, :invalid_event}
      end
    end
  end

  defp source_type(%{"source" => %{"mediaType" => type}}) when is_binary(type), do: type
  defp source_type(_original), do: "text/plain"

  defp valid_params?(params) do
    is_binary(params.name) and String.trim(params.name) != "" and
      match?(%DateTime{}, params.start_time) and
      (is_nil(params.end_time) or match?(%DateTime{}, params.end_time)) and
      params.join_mode in ["free", "restricted"]
  end
end

# end of event_update.ex
