# Unfathomably BE: event_calendar.ex
# Encodes cached ActivityPub Events as portable RFC 5545 calendar downloads.
# Owns date normalization, stable identity and escaped/folded calendar fields.
# Does not fetch remote objects, authorize requests or send invitations.

defmodule Pleroma.Web.PleromaAPI.EventCalendar do
  alias Pleroma.Object
  alias Pleroma.Upload
  alias Pleroma.User
  alias Pleroma.Web.MediaProxy

  # RFC 5545 limits physical content lines to 75 octets. Continuation lines
  # include their leading space in that limit; never split a UTF-8 codepoint.
  @line_octets 75
  @text_bytes 65_536
  @uri_bytes 2_048
  # Calendar downloads cap remote category metadata independently of event text.
  @category_limit 32
  @category_bytes 255
  # Bound the work and output for events with remote attachment arrays.
  @attachment_limit 16

  def encode(%Object{data: %{"type" => "Event"} = data} = object, %User{} = user) do
    with %DateTime{} = start_time <- date(data["startTime"]),
         uid when is_binary(uid) <- uri(data["id"]) || text(object.id) do
      created = date(data["published"])
      modified = date(data["updated"])

      # Without METHOD, DTSTAMP describes the stored component revision, not
      # the download time. Keep repeated exports stable when wire dates exist.
      stamp = modified || created || date(object.updated_at) || DateTime.utc_now()

      fields = [
        {"BEGIN", "VCALENDAR"},
        {"CALSCALE", "GREGORIAN"},
        {"VERSION", "2.0"},
        {"PRODID", "-//Unfathomably//Events//EN"},
        {"BEGIN", "VEVENT"},
        {"UID", escape(uid)},
        {"DTSTAMP", timestamp(stamp)},
        {"CREATED", timestamp(created)},
        {"LAST-MODIFIED", timestamp(modified)},
        {"DTSTART", timestamp(start_time)},
        {"DTEND", timestamp(end_time(data["endTime"], start_time))},
        {"SUMMARY", escape(text(data["name"]) || "")},
        {"DESCRIPTION", escape(plain_text(data["content"]))},
        {"CATEGORIES", categories(object)},
        {"URL", uri(data["url"]) || uri(data["id"])},
        {"ORGANIZER", uri(user.ap_id)},
        {"LOCATION", escape(location(data))},
        {"GEO", coordinates(data["location"])},
        {"STATUS", data |> Pleroma.EventStatus.from_object() |> calendar_status()}
      ]

      calendar =
        (fields ++ attachments(data) ++ [{"END", "VEVENT"}, {"END", "VCALENDAR"}])
        |> Enum.reject(fn {_key, value} -> is_nil(value) end)
        |> Enum.map_join("", fn {key, value} -> fold(key <> ":" <> value) <> "\r\n" end)

      {:ok, calendar}
    else
      _ -> {:error, :invalid_event}
    end
  end

  def encode(_object, _user), do: {:error, :invalid_event}

  defp date(value) when is_binary(value) and byte_size(value) <= 64 do
    case DateTime.from_iso8601(value) do
      {:ok, %DateTime{year: year} = date, _offset} when year in 0..9999 -> date
      _ -> nil
    end
  end

  defp date(%NaiveDateTime{} = value), do: value |> DateTime.from_naive!("Etc/UTC") |> date()
  defp date(%DateTime{} = value), do: value |> DateTime.to_iso8601() |> date()
  defp date(_value), do: nil

  # ActivityPub permits equal event endpoints. iCalendar's DTEND must be
  # later than DTSTART; omitting it represents a zero-duration timed event.
  defp end_time(value, start_time) do
    case date(value) do
      %DateTime{} = end_time ->
        if DateTime.compare(end_time, start_time) == :gt, do: end_time

      _ ->
        nil
    end
  end

  defp timestamp(%DateTime{} = value), do: Calendar.strftime(value, "%Y%m%dT%H%M%SZ")
  defp timestamp(_value), do: nil

  defp text(value) when is_binary(value) and byte_size(value) <= @text_bytes do
    if String.valid?(value), do: value
  end

  defp text(value) when is_integer(value), do: Integer.to_string(value)
  defp text(_value), do: nil

  defp plain_text(value), do: Pleroma.HTML.strip_tags(text(value) || "")

  # RFC 5545 CATEGORIES is a list of TEXT values. Escape each value before
  # joining so a comma in one label cannot become a category separator.
  defp categories(object) do
    object
    |> Object.hashtags()
    |> Enum.filter(&(byte_size(&1) <= @category_bytes and String.valid?(&1)))
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or Regex.match?(~r/[\x00-\x09\x0b\x0c\x0e-\x1f\x7f]/, &1)))
    |> Enum.uniq()
    |> Enum.take(@category_limit)
    |> case do
      [] -> nil
      names -> Enum.map_join(names, ",", &escape/1)
    end
  end

  # Calendar TEXT escaping differs from HTML escaping. Normalize every line
  # ending before escaping so remote text cannot introduce calendar properties.
  defp escape(nil), do: nil

  defp escape(value) do
    value
    |> String.replace("\\", "\\\\")
    |> String.replace("\r\n", "\n")
    |> String.replace("\r", "\n")
    |> String.replace("\n", "\\n")
    |> String.replace(";", "\\;")
    |> String.replace(",", "\\,")
  end

  defp uri(value) when is_binary(value) and byte_size(value) <= @uri_bytes do
    with true <- String.valid?(value),
         false <- Regex.match?(~r/[\s\x00-\x1f\x7f]/u, value),
         %URI{scheme: scheme, host: host, userinfo: nil} <- URI.parse(value),
         true <- scheme in ["http", "https"] and is_binary(host) and host != "" do
      value
    else
      _ -> nil
    end
  end

  defp uri(%{"href" => value}), do: uri(value)
  defp uri(%{"url" => value}), do: uri(value)
  defp uri(%{"id" => value}), do: uri(value)
  defp uri(values) when is_list(values), do: values |> Enum.take(16) |> Enum.find_value(&uri/1)
  defp uri(_value), do: nil

  # ATTACH defaults to a URI. Calendars may load that URI outside the browser,
  # so keep the upload origin or route a remote image through our media proxy.
  defp attachments(data) do
    images = data["image"] |> List.wrap() |> Enum.take(@attachment_limit)

    attached_images =
      data["attachment"]
      |> List.wrap()
      |> Enum.take(@attachment_limit)
      |> Enum.filter(&image_attachment?/1)

    (images ++ attached_images)
    |> Enum.map(&attachment_uri/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.take(@attachment_limit)
    |> Enum.map(&{"ATTACH", &1})
  end

  defp image_attachment?(%{"type" => "Image"}), do: true
  defp image_attachment?(%{"mediaType" => "image/" <> _}), do: true
  defp image_attachment?(_attachment), do: false

  defp attachment_uri(value) do
    with url when is_binary(url) <- uri(value),
         {:ok, %URI{path: path}} when is_binary(path) <- URI.new(url) do
      cond do
        upload_attachment?(url, path) ->
          url

        MediaProxy.enabled?() and not MediaProxy.local?(url) and
            MediaProxy.remote_http_url?(url) ->
          url |> MediaProxy.encode_url() |> uri()

        true ->
          nil
      end
    else
      _ -> nil
    end
  end

  defp upload_attachment?(url, path) do
    base = String.trim_trailing(Upload.base_url(), "/") <> "/"

    String.starts_with?(url, base) and
      safe_upload_path?(URI.decode(path))
  end

  defp safe_upload_path?(path) do
    String.valid?(path) and not String.contains?(path, "\\") and
      not Enum.any?(String.split(path, "/"), &(&1 in [".", ".."]))
  end

  defp location(%{"location" => %{} = place} = data) do
    values = [place["name"] | address(place["address"])]

    case values
         |> Enum.filter(&is_binary/1)
         |> Enum.map(&String.trim/1)
         |> Enum.reject(&(&1 == "")) do
      [] -> uri(data["onlineAddress"])
      values -> values |> Enum.join(" ") |> text()
    end
  end

  defp location(data), do: uri(data["onlineAddress"])

  defp address(%{} = address) do
    Enum.map(
      ~w[streetAddress postalCode addressLocality addressRegion addressCountry],
      &text(address[&1])
    )
  end

  defp address(value), do: [text(value)]

  defp coordinates(%{"latitude" => latitude, "longitude" => longitude})
       when is_number(latitude) and is_number(longitude) and latitude >= -90 and latitude <= 90 and
              longitude >= -180 and longitude <= 180 do
    "#{latitude};#{longitude}"
  end

  defp coordinates(_place), do: nil

  defp calendar_status("cancelled"), do: "CANCELLED"
  defp calendar_status("scheduled"), do: "CONFIRMED"
  defp calendar_status(value) when value in ["postponed", "tentative"], do: "TENTATIVE"
  defp calendar_status(_value), do: nil

  defp fold(line) do
    {parts, _octets} =
      line
      |> String.codepoints()
      |> Enum.reduce({[], 0}, fn point, {parts, octets} ->
        width = byte_size(point)

        if octets + width > @line_octets do
          {[point, "\r\n " | parts], width + 1}
        else
          {[point | parts], octets + width}
        end
      end)

    parts |> Enum.reverse() |> IO.iodata_to_binary()
  end
end

# end of event_calendar.ex
