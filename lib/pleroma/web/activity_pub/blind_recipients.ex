# Unfathomably ActivityPub
# File: blind_recipients.ex
# Purpose: Remove private addressing from externally visible ActivityPub data.
# Responsibilities: Sanitize nested JSON-compatible maps and lists at output boundaries.
# This file does not select recipients or change stored activity data.

defmodule Pleroma.Web.ActivityPub.BlindRecipients do
  @moduledoc """
  Remove blind audience fields from a wire or read copy after delivery targets
  have been selected from the original activity.
  """

  def omit(values) when is_list(values), do: Enum.map(values, &omit/1)

  def omit(data) when is_map(data) do
    data
    # JSON decoders supply strings, while native producers can supply atoms.
    # Both encode to the same addressing fields, so neither may cross a read
    # boundary. Only sanitize this copy; delivery uses the original audience.
    |> Map.drop(["bto", "bcc", :bto, :bcc])
    |> Map.new(fn {key, value} -> {key, omit(value)} end)
  end

  def omit(value), do: value
end

# end of blind_recipients.ex
