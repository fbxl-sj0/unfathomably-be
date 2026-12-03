# Unfathomably BE: event_calendar_test.exs
# Covers portable calendar metadata and hostile or legacy cached Event fields.
# Does not perform remote fetches, attendance writes or invitation delivery.

defmodule Pleroma.Web.PleromaAPI.EventCalendarTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers

  alias Pleroma.Object
  alias Pleroma.Upload
  alias Pleroma.User
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.MediaProxy
  alias Pleroma.Web.PleromaAPI.EventCalendar

  defp object(changes) do
    %Object{
      id: 123,
      updated_at: ~N[2026-10-02 10:00:00],
      data:
        Map.merge(
          %{
            "id" => "https://events.example/events/1",
            "type" => "Event",
            "name" => "A public event",
            "content" => "<p>Event description</p>",
            "startTime" => "2026-10-04T14:00:00+02:00",
            "endTime" => "2026-10-04T15:00:00+02:00",
            "published" => "2026-09-28T11:02:03.456Z",
            "updated" => "2026-10-01T13:04:05.789Z"
          },
          changes
        )
    }
  end

  defp calendar(changes \\ %{}) do
    assert {:ok, calendar} =
             EventCalendar.encode(object(changes), %User{ap_id: "https://events.example/@owner"})

    calendar
  end

  defp unfold(calendar), do: String.replace(calendar, "\r\n ", "")

  test "exports stable source identity and UTC revision timestamps" do
    calendar = calendar() |> unfold()

    assert calendar =~ "UID:https://events.example/events/1\r\n"
    assert calendar =~ "DTSTAMP:20261001T130405Z\r\n"
    assert calendar =~ "CREATED:20260928T110203Z\r\n"
    assert calendar =~ "LAST-MODIFIED:20261001T130405Z\r\n"
    assert calendar =~ "DTSTART:20261004T120000Z\r\n"
    assert calendar =~ "DTEND:20261004T130000Z\r\n"
    assert calendar =~ "ORGANIZER:https://events.example/@owner\r\n"
    assert calendar == calendar() |> unfold()
  end

  test "edits retain UID and advance revision metadata" do
    calendar = unfold(calendar(%{"updated" => "2026-10-02T09:00:00Z"}))
    assert calendar =~ "UID:https://events.example/events/1\r\n"
    assert calendar =~ "LAST-MODIFIED:20261002T090000Z\r\n"
    assert calendar =~ "DTSTAMP:20261002T090000Z\r\n"
  end

  test "nullable content and missing wire timestamps do not invent source metadata" do
    calendar = unfold(calendar(%{"content" => nil, "published" => nil, "updated" => nil}))
    assert calendar =~ "DESCRIPTION:\r\n"
    assert calendar =~ "DTSTAMP:20261002T100000Z\r\n"
    refute calendar =~ "CREATED:"
    refute calendar =~ "LAST-MODIFIED:"
  end

  test "malformed required dates return an error rather than raising" do
    for value <- [nil, "not a date", %{"date" => "tomorrow"}, String.duplicate("1", 100)] do
      assert {:error, :invalid_event} =
               EventCalendar.encode(object(%{"startTime" => value}), %User{})
    end
  end

  test "malformed optional dates are omitted" do
    calendar = calendar(%{"endTime" => "tomorrow", "updated" => %{}, "published" => "yesterday"})
    refute calendar =~ "DTEND:"
    refute calendar =~ "CREATED:"
    refute calendar =~ "LAST-MODIFIED:"
  end

  test "equal or reversed legacy endpoints do not produce an invalid DTEND" do
    for value <- ["2026-10-04T12:00:00Z", "2026-10-04T11:59:59Z"] do
      refute calendar(%{"endTime" => value}) =~ "DTEND:"
    end
  end

  test "wire URL maps and lists retain usable public event links" do
    calendar =
      calendar(%{
        "url" => [
          %{"href" => "javascript:alert(1)"},
          %{"href" => "https://events.example/event/1"}
        ]
      })

    assert unfold(calendar) =~ "URL:https://events.example/event/1\r\n"
  end

  test "credential-bearing or injected URLs fall back to canonical event identity" do
    for url <- [
          "https://owner:secret@events.example/event/1",
          "https://events.example/1\r\nSTATUS:CANCELLED"
        ] do
      calendar = unfold(calendar(%{"url" => url}))
      assert calendar =~ "URL:https://events.example/events/1\r\n"
      refute calendar =~ "STATUS:CANCELLED"
      refute calendar =~ "secret"
    end
  end

  test "remote TEXT values cannot inject properties and punctuation is escaped" do
    calendar = unfold(calendar(%{"name" => "Room; A,B\\C\r\nBEGIN:VEVENT\rSTATUS:CANCELLED"}))
    assert calendar =~ "SUMMARY:Room\\; A\\,B\\\\C\\nBEGIN:VEVENT\\nSTATUS:CANCELLED\r\n"
    assert length(String.split(calendar, "\r\nBEGIN:VEVENT\r\n")) == 2
    refute calendar =~ "\r\nSTATUS:CANCELLED\r\n"
  end

  test "folds multibyte text by octets without corrupting UTF-8" do
    title = String.duplicate("\u00e9", 120)
    calendar = calendar(%{"name" => title})

    for line <- String.split(calendar, "\r\n") do
      assert String.valid?(line)
      assert byte_size(line) <= 75
    end

    assert unfold(calendar) =~ "SUMMARY:" <> title <> "\r\n"
  end

  test "exports event hashtags as individually escaped calendar categories" do
    tags = [
      %{"type" => "Hashtag", "name" => "#Music"},
      "music",
      %{"type" => "Mention", "name" => "@guest"},
      %{"type" => "Hashtag", "name" => "#arts,crafts;live"},
      "label\r\nSTATUS:CANCELLED"
    ]

    calendar = unfold(calendar(%{"tag" => tags}))

    assert calendar =~ "CATEGORIES:music,arts\\,crafts\\;live,label\\nstatus:cancelled\r\n"
    refute calendar =~ "\r\nstatus:cancelled\r\n"
    refute calendar() =~ "CATEGORIES:"
  end

  test "exports uploaded event images as deduplicated calendar attachments" do
    upload_base = Endpoint.url() <> "/media/"
    clear_config([Upload, :base_url], upload_base)
    clear_config([:media_proxy, :enabled], false)
    cover = upload_base <> "event%20cover.png"
    poster = upload_base <> "poster.jpg"

    document =
      calendar(%{
        "image" => %{"url" => cover},
        "attachment" => [
          %{"type" => "Image", "url" => cover},
          %{"mediaType" => "image/jpeg", "url" => [%{"href" => poster}]},
          %{"mediaType" => "application/pdf", "url" => upload_base <> "programme.pdf"},
          %{"type" => "Image", "url" => Endpoint.url() <> "/api/preview"},
          %{"type" => "Image", "url" => upload_base <> "%2e%2e/api/preview"},
          %{"type" => "Image", "url" => "https://remote.example/cover.png"},
          %{"type" => "Image", "url" => "https://remote.example/cover.png\r\nSTATUS:CANCELLED"}
        ]
      })

    fields = document |> unfold() |> String.split("\r\n")

    assert Enum.filter(fields, &String.starts_with?(&1, "ATTACH:")) == [
             "ATTACH:" <> cover,
             "ATTACH:" <> poster
           ]

    refute "STATUS:CANCELLED" in fields
  end

  test "uses a media proxy URL for a remote calendar image when enabled" do
    clear_config([:media_proxy, :enabled], true)
    clear_config([:media_proxy, :base_url], Endpoint.url())
    original = "https://remote.example/images/conference.png"
    document = calendar(%{"image" => [%{"url" => original}]})

    assert [_, proxy | _] = document |> unfold() |> String.split("ATTACH:")
    [proxy | _] = String.split(proxy, "\r\n")
    assert MediaProxy.local?(proxy)
    assert {:ok, ^original} = MediaProxy.decode_url(proxy)
  end

  test "exports name-only and legacy string-address venues and bounded coordinates" do
    assert calendar(%{"location" => %{"name" => "Community hall"}}) =~
             "LOCATION:Community hall\r\n"

    calendar =
      calendar(%{
        "location" => %{
          "name" => "Hall",
          "address" => "5 Main Street",
          "latitude" => 45.5,
          "longitude" => -75.2
        }
      })

    assert calendar =~ "LOCATION:Hall 5 Main Street\r\n"
    assert calendar =~ "GEO:45.5;-75.2\r\n"
    refute calendar(%{"location" => %{"latitude" => 91, "longitude" => 0}}) =~ "GEO:"
  end

  test "online-only events retain the joining link as their venue" do
    assert calendar(%{"onlineAddress" => "https://events.example/stream"}) =~
             "LOCATION:https://events.example/stream\r\n"
  end

  test "cancelled event lifecycle is reflected in downloaded calendars" do
    for value <- ["EventCancelled", "https://schema.org/EventCancelled", "CANCELLED"] do
      assert calendar(%{"eventStatus" => value}) =~ "STATUS:CANCELLED\r\n"
    end
  end

  test "expired recurrence metadata does not erase the last known event dates" do
    calendar =
      calendar(%{
        "startTime" => "2020-01-04T14:00:00+02:00",
        "endTime" => "2020-01-04T15:00:00+02:00",
        "eventStatus" => "completed",
        "recurrence" => %{"expired" => true}
      })

    assert calendar =~ "DTSTART:20200104T120000Z\r\n"
    assert calendar =~ "DTEND:20200104T130000Z\r\n"
    refute calendar =~ "RRULE:"
  end

  test "historical cancelled exports retain their original date and timezone offset" do
    calendar =
      calendar(%{
        "startTime" => "2020-01-04T00:30:00+02:00",
        "endTime" => "2020-01-04T01:30:00+02:00",
        "eventStatus" => "EventCancelled"
      })

    assert calendar =~ "DTSTART:20200103T223000Z\r\n"
    assert calendar =~ "DTEND:20200103T233000Z\r\n"
    assert calendar =~ "STATUS:CANCELLED\r\n"
  end

  test "expired metadata cannot invent a date for an undated source event" do
    assert {:error, :invalid_event} =
             EventCalendar.encode(
               object(%{"startTime" => nil, "recurrence" => %{"expired" => true}}),
               %User{ap_id: "https://events.example/@owner"}
             )
  end
end

# end of event_calendar_test.exs
