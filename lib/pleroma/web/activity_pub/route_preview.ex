# Unfathomably route preview
# ----------------------------
#
# File: route_preview.ex
#
# Purpose:
#   Turn a visible federated route's GPX attachment into bounded map geometry.
#
# Responsibilities:
#   - derive the GPX URL from the stored route object rather than request input
#   - enforce public-host and response-size limits before parsing remote data
#   - parse GPX with DTD and entity processing disabled
#   - return at most 2,000 valid latitude/longitude points
#
# This file intentionally does not fetch arbitrary URLs, retain GPX documents,
# or mutate the federated object.

defmodule Pleroma.Web.ActivityPub.RoutePreview do
  alias Pleroma.Activity
  alias Pleroma.HTTP
  alias Pleroma.Object
  alias Pleroma.Web.LocalOrigin
  alias Pleroma.Web.XML

  require Record

  Record.defrecordp(
    :xml_element,
    :xmlElement,
    Record.extract(:xmlElement, from_lib: "xmerl/include/xmerl.hrl")
  )

  @maximum_body_bytes 2_097_152
  @maximum_points 2_000
  @request_timeout 5_000

  @gpx_content_types [
    "application/gpx+xml",
    "application/octet-stream",
    "application/xml",
    "text/plain",
    "text/xml"
  ]

  def fetch(%Activity{object: %Object{data: data}}) when is_map(data) do
    with {:ok, url} <- gpx_url(data),
         {:ok, body} <- fetch_gpx(url),
         {:ok, preview} <- parse_gpx(body) do
      {:ok, Map.put(preview, :source_url, url)}
    end
  end

  def fetch(_activity), do: {:error, :not_found}

  def parse_gpx(body) when is_binary(body) and byte_size(body) <= @maximum_body_bytes do
    try do
      document = SweetXml.parse(body, dtd: :none, allow_entities: false, quiet: true)

      paths =
        :xmerl_xpath.string(
          ~c"//*[local-name()='trkseg' or local-name()='rte']",
          document
        )
        |> Enum.sort_by(&document_position/1)
        |> Enum.map(fn segment ->
          :xmerl_xpath.string(
            ~c"./*[local-name()='trkpt' or local-name()='rtept']",
            segment
          )
          |> Enum.flat_map(&coordinate/1)
        end)
        |> Enum.reject(&(&1 == []))

      case paths do
        [] ->
          {:error, :invalid_gpx}

        paths ->
          {paths, truncated} = preview_paths(paths)
          path = hd(paths)

          {:ok,
           %{
             path: path,
             paths: paths,
             point_count: length(path),
             total_point_count: Enum.reduce(paths, 0, &(length(&1) + &2)),
             truncated: truncated
           }}
      end
    rescue
      _error -> {:error, :invalid_gpx}
    catch
      :exit, _error -> {:error, :invalid_gpx}
    end
  end

  def parse_gpx(_body), do: {:error, :invalid_gpx}

  # xmerl's descendant-axis result can group nodes in reverse document order.
  # Sort by ancestor sibling positions before choosing the primary path, while
  # keeping disconnected tracks/routes separate rather than joining them.
  defp document_position(node) do
    parents =
      node
      |> xml_element(:parents)
      |> Enum.reverse()
      |> Enum.map(fn {_name, position} -> position end)

    parents ++ [xml_element(node, :pos)]
  end

  # Taking the first 2,000 points hides the destination of a long trail.
  # Spread the same bounded preview budget over the entire traversal instead.
  defp preview_paths(paths) do
    point_count = Enum.reduce(paths, 0, &(length(&1) + &2))

    if point_count <= @maximum_points do
      {paths, false}
    else
      last_point_index = point_count - 1
      last_preview_index = @maximum_points - 1

      selected_indices =
        0..last_preview_index
        |> Enum.map(&div(&1 * last_point_index, last_preview_index))
        |> MapSet.new()

      {sampled_paths, _next_index} =
        Enum.reduce(paths, {[], 0}, fn path, {sampled_paths, offset} ->
          {sampled_points, next_offset} =
            Enum.reduce(path, {[], offset}, fn point, {sampled_points, index} ->
              sampled_points =
                if MapSet.member?(selected_indices, index),
                  do: [point | sampled_points],
                  else: sampled_points

              {sampled_points, index + 1}
            end)

          case sampled_points do
            [] -> {sampled_paths, next_offset}
            points -> {[Enum.reverse(points) | sampled_paths], next_offset}
          end
        end)

      {Enum.reverse(sampled_paths), true}
    end
  end

  defp gpx_url(data) do
    direct = [data["gpxUrl"], data["gpx_url"]]

    attachments =
      data
      |> Map.get("attachment", [])
      |> List.wrap()
      |> Enum.flat_map(&attachment_gpx_urls/1)

    case Enum.find(direct ++ attachments, &safe_remote_url?/1) do
      nil -> {:error, :not_found}
      url -> {:ok, url}
    end
  end

  defp attachment_gpx_urls(attachment) when is_map(attachment) do
    media_type =
      attachment["mediaType"] || attachment["mimeType"] || attachment["media_type"]

    attachment
    |> attachment_urls()
    |> Enum.filter(fn url -> gpx_url_path?(url) or gpx_media_type?(media_type) end)
  end

  defp attachment_gpx_urls(_attachment), do: []

  defp attachment_urls(attachment) do
    [attachment["url"], attachment["href"]]
    |> Enum.flat_map(&url_values/1)
    |> Enum.uniq()
  end

  defp url_values(url) when is_binary(url), do: [url]
  defp url_values(urls) when is_list(urls), do: Enum.flat_map(urls, &url_values/1)

  defp url_values(url) when is_map(url) do
    [url["href"], url["url"]]
    |> Enum.flat_map(&url_values/1)
  end

  defp url_values(_url), do: []

  defp gpx_url_path?(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{path: path} when is_binary(path) -> String.ends_with?(String.downcase(path), ".gpx")
      _uri -> false
    end
  end

  defp gpx_url_path?(_url), do: false

  defp gpx_media_type?(media_type) when is_binary(media_type) do
    media_type = String.downcase(media_type)
    String.contains?(media_type, "gpx") or media_type in ["application/xml", "text/xml"]
  end

  defp gpx_media_type?(_media_type), do: false

  defp safe_remote_url?(url) when is_binary(url) and byte_size(url) <= 2_048 do
    with %URI{scheme: scheme, host: host, path: path, userinfo: nil} when is_binary(host) <-
           URI.parse(url),
         true <- scheme in ["http", "https"],
         true <- LocalOrigin.public_remote_host?(host),
         false <- String.contains?(path || "", ["..", "<", ">", "\\"]) do
      true
    else
      _error -> false
    end
  end

  defp safe_remote_url?(_url), do: false

  defp fetch_gpx(url) do
    headers = [{"accept", "application/gpx+xml, application/xml;q=0.9, text/xml;q=0.8"}]

    case HTTP.get(url, headers,
           pool: :federation,
           public_only: true,
           adapter: [max_body: @maximum_body_bytes],
           recv_timeout: @request_timeout
         ) do
      {:ok, %Tesla.Env{status: status, body: body, headers: headers}}
      when status in 200..299 and is_binary(body) and byte_size(body) <= @maximum_body_bytes ->
        if acceptable_content_type?(headers), do: {:ok, body}, else: {:error, :invalid_gpx}

      _response ->
        {:error, :unavailable}
    end
  end

  defp acceptable_content_type?(headers) do
    case response_content_type(headers) do
      nil -> true
      content_type -> Enum.any?(@gpx_content_types, &String.starts_with?(content_type, &1))
    end
  end

  defp response_content_type(headers) do
    Enum.find_value(headers, fn
      {name, value} when is_binary(name) and is_binary(value) ->
        if String.downcase(name) == "content-type", do: String.downcase(value)

      _header ->
        nil
    end)
  end

  defp coordinate(node) do
    with {:ok, latitude} <- parse_coordinate(XML.string_from_xpath("@lat", node), -90, 90),
         {:ok, longitude} <- parse_coordinate(XML.string_from_xpath("@lon", node), -180, 180) do
      [[latitude, longitude]]
    else
      _error -> []
    end
  end

  defp parse_coordinate(value, minimum, maximum) when is_binary(value) do
    case Float.parse(String.trim(value)) do
      {number, ""} when number >= minimum and number <= maximum -> {:ok, number}
      _result -> {:error, :invalid_coordinate}
    end
  end

  defp parse_coordinate(_value, _minimum, _maximum), do: {:error, :invalid_coordinate}
end

# end of route_preview.ex
