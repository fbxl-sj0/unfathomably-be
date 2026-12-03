# Unfathomably BE
# File: event_text.ex
# Purpose: Preserve Event meaning in text-only protocol, feed and mail output.
# Owns bounded display metadata and escaped HTML/Markdown representations.
# Does not authorize access, fetch URLs, alter stored objects or grant attendance.

defmodule Pleroma.EventText do
  alias Pleroma.HTML

  # Remote display fields are not schemas. Bound them before parsing and keep
  # malformed optional dates readable without timezone conversion or exceptions.
  @field_bytes 4_096
  @field_chars 500
  @url_bytes 2_048

  def plain(data, body), do: append(data, body, :plain)
  def markdown(data, body), do: append(data, body, :markdown)
  def html(data, body), do: append(data, body, :html)

  defp append(%{"type" => "Event"} = data, body, format) do
    details = details(data)

    prefix =
      case format do
        :html -> "<p>" <> Enum.map_join(details, "<br/>", &html_field/1) <> "</p>"
        :markdown -> Enum.map_join(details, "\n", &markdown_field/1)
        :plain -> Enum.map_join(details, "\n", &plain_field/1)
      end

    separator = if format == :html, do: "\n", else: "\n\n"
    [prefix, body_text(body)] |> Enum.reject(&(&1 == "")) |> Enum.join(separator)
  end

  defp append(_data, body, _format), do: body_text(body)

  defp details(data) do
    all_day = data["unfathomably:allDay"] == true or data["allDay"] == true

    [
      {nil, field(data["name"]) || "Event"},
      {"Status", data |> Pleroma.EventStatus.from_object() |> status_text()},
      {"Starts", date(data["startTime"], all_day, data["startTimezone"] || data["timezone"])},
      {"Ends", date(data["endTime"], all_day, data["endTimezone"] || data["timezone"])},
      {"Location", location(data["location"])},
      {"Link", url(data["url"], 0) || url(data["id"], 0)}
    ]
    |> Enum.reject(fn {_label, value} -> is_nil(value) end)
  end

  defp status_text("cancelled"), do: "Cancelled"
  defp status_text("postponed"), do: "Postponed"
  defp status_text("rescheduled"), do: "Rescheduled"
  defp status_text("moved_online"), do: "Moved online"
  defp status_text("tentative"), do: "Tentative"
  defp status_text(_status), do: nil

  defp date(value, true, _timezone) do
    with value when is_binary(value) <- field(value),
         {:ok, day} <- Date.from_iso8601(String.slice(value, 0, 10)) do
      Date.to_iso8601(day) <> " (all day)"
    else
      _ -> field(value)
    end
  end

  defp date(value, false, timezone) do
    case {field(value), field(timezone)} do
      {nil, _timezone} -> nil
      {value, nil} -> value
      {value, timezone} -> value <> " (" <> timezone <> ")"
    end
  end

  defp location(%{} = place) do
    address =
      case place["address"] do
        %{} = address ->
          Enum.map(
            ~w[streetAddress postalCode addressLocality addressRegion addressCountry],
            &field(address[&1])
          )

        address ->
          [field(address)]
      end

    [field(place["name"]) | address]
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.join(", ")
    |> field()
  end

  defp location(value), do: field(value)

  defp field(value) when is_binary(value) and byte_size(value) <= @field_bytes do
    if String.valid?(value) do
      value =
        value
        |> HTML.strip_tags()
        |> HtmlEntities.decode()
        |> String.replace(~r/[\x00-\x1f\x7f]/u, " ")
        |> String.trim()
        |> String.slice(0, @field_chars)

      if value != "", do: value
    end
  end

  defp field(_value), do: nil

  defp url(_value, depth) when depth > 4, do: nil

  defp url(value, _depth) when is_binary(value) and byte_size(value) <= @url_bytes do
    with true <- String.valid?(value),
         false <- Regex.match?(~r/[\s\x00-\x1f\x7f<>"\\]/u, value),
         {:ok, %URI{scheme: scheme, host: host, userinfo: nil, port: port}} <- URI.new(value),
         true <- is_nil(port) or (is_integer(port) and port in 1..65_535),
         true <- scheme in ["https", "http"] and is_binary(host) and host != "" do
      value
    else
      _ -> nil
    end
  end

  defp url(%{} = value, depth),
    do: url(value["href"] || value["url"] || value["id"], depth + 1)

  defp url(values, depth) when is_list(values),
    do: values |> Enum.take(16) |> Enum.find_value(&url(&1, depth + 1))

  defp url(_value, _depth), do: nil

  defp plain_field({nil, value}), do: value
  defp plain_field({label, value}), do: label <> ": " <> value

  defp markdown_field({"Link", value}),
    do:
      "Link: <" <>
        String.replace(value, ["(", ")"], fn
          "(" -> "%28"
          ")" -> "%29"
        end) <> ">"

  defp markdown_field(field) do
    field
    |> plain_field()
    |> String.replace(~r/([\\`*_{}\[\]()<>#!|])/u, fn value -> "\\" <> value end)
  end

  defp html_field({"Link", value}),
    do: "Link: <a href=\"" <> escape(value) <> "\">" <> escape(value) <> "</a>"

  defp html_field(field), do: field |> plain_field() |> escape()
  defp escape(value), do: value |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
  defp body_text(value) when is_binary(value), do: value
  defp body_text(_value), do: ""
end

# end of event_text.ex
