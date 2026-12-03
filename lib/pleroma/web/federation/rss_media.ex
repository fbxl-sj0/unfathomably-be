# Unfathomably feed materialization
# File: rss_media.ex
# Purpose: Preserve playable podcast enclosures and their optional timing.
# Responsibilities: Decoded media validation and RSS clock-to-second conversion.
# Does not fetch URLs, parse XML documents or create timeline activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Federation.RssMedia do
  # Retain the peer's positive signed-32-bit duration contract. This is seconds,
  # not milliseconds, and absent timing is not an episode with zero runtime.
  @maximum_seconds 2_147_483_647
  @maximum_duration_bytes 32
  @maximum_url_bytes 2_048
  @digits ~r/\A[0-9]+\z/
  @audio_type ~r/\Aaudio\/[a-z0-9][a-z0-9.+-]*\z/
  @url_controls ~r/[\x00-\x20\x7F]/u

  @spec duration(term()) :: pos_integer() | nil
  def duration(value) when is_integer(value) and value > 0 and value <= @maximum_seconds,
    do: value

  def duration(value) when is_binary(value) and byte_size(value) <= @maximum_duration_bytes do
    if String.valid?(value) do
      value
      |> String.trim()
      |> String.split(":")
      |> clock_seconds()
      |> duration()
    end
  end

  def duration(_value), do: nil

  defp clock_seconds(parts) do
    if Enum.all?(parts, &Regex.match?(@digits, &1)) do
      parts |> Enum.map(&String.to_integer/1) |> clock_parts()
    end
  end

  defp clock_parts([seconds]), do: seconds
  defp clock_parts([minutes, seconds]) when seconds < 60, do: minutes * 60 + seconds

  defp clock_parts([hours, minutes, seconds]) when minutes < 60 and seconds < 60,
    do: hours * 3_600 + minutes * 60 + seconds

  defp clock_parts(_parts), do: nil

  @spec enclosure(term()) :: map() | nil
  def enclosure(%{"url" => url, "mediaType" => media_type})
      when is_binary(url) and is_binary(media_type) do
    with true <- valid_url_text?(url),
         %URI{scheme: scheme, host: host, userinfo: nil} <- URI.parse(url),
         true <- scheme in ["http", "https"] and is_binary(host) and host != "",
         true <- String.valid?(media_type),
         media_type <- media_type |> String.trim() |> String.downcase(),
         true <- Regex.match?(@audio_type, media_type) do
      %{"type" => "Audio", "url" => url, "mediaType" => media_type}
    else
      _ -> nil
    end
  end

  def enclosure(_enclosure), do: nil

  defp valid_url_text?(url) do
    byte_size(url) <= @maximum_url_bytes and String.valid?(url) and
      not Regex.match?(@url_controls, url)
  end

  @spec enrich(map(), term(), term()) :: map()
  def enrich(item, candidate, raw_duration) do
    case enclosure(candidate) do
      nil -> item
      media -> audio_item(item, media, duration(raw_duration))
    end
  end

  defp audio_item(item, media, seconds) do
    item = item |> Map.put("type", "Audio") |> Map.put("attachment", [media])

    # ActivityStreams duration is an xsd:duration string. Keep normalized seconds
    # at the parser boundary, then emit that wire representation without dates.
    if is_integer(seconds), do: Map.put(item, "duration", "PT#{seconds}S"), else: item
  end
end

# end of rss_media.ex
