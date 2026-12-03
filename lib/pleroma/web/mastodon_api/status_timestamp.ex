# Project: Unfathomably backend
# File: status_timestamp.ex
# Purpose: Preserve useful creation dates for ActivityStreams and linked data.
# Responsibilities: Prefer rendered publication dates, Dublin Core creation,
# then persisted receipt timestamps when a remote object has no usable date.
# This file does not invent publication times or change stored federation data.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.StatusTimestamp do
  alias Pleroma.Web.CommonAPI.Utils

  def created_at(rendered, object, received_at \\ nil)

  def created_at(rendered, _object, _received_at)
      when is_binary(rendered) and rendered != "",
      do: rendered

  def created_at(_rendered, object, received_at) do
    data = if is_map(object), do: Map.get(object, :data) || %{}, else: %{}
    inserted_at = if is_map(object), do: Map.get(object, :inserted_at), else: nil

    # ActivityPods and its applications publish ordinary Dublin Core dates.
    # Receipt time is only a last resort, not a replacement for an author date.
    [
      data["dc:created"],
      data["dcterms:created"],
      data["http://purl.org/dc/terms/created"],
      inserted_at,
      received_at
    ]
    |> Enum.find_value("", fn value ->
      value =
        case value do
          %{"@value" => date} -> date
          date -> date
        end

      case Utils.to_masto_date(value) do
        "" -> nil
        date -> date
      end
    end)
  end
end

# end of status_timestamp.ex
