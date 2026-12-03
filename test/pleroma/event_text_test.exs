# Unfathomably BE: event_text_test.exs
# Verifies bounded, safe Event text without database, network or timezone guesses.
# Does not replace publisher, mail or public API integration tests.

defmodule Pleroma.EventTextTest do
  use ExUnit.Case, async: true

  alias Pleroma.EventText

  @event %{
    "type" => "Event",
    "name" => "Community [meetup]",
    "startTime" => "2026-10-15T18:00:00-04:00",
    "endTime" => "2026-10-15T20:00:00-04:00",
    "timezone" => "America/Toronto",
    "location" => %{
      "name" => "Hall &amp; garden",
      "address" => %{"streetAddress" => "1 Main St", "addressLocality" => "Toronto"}
    },
    "id" => "https://events.example/objects/one",
    "url" => [%{"href" => "https://events.example/meet(up)"}]
  }

  test "retains meaningful metadata, explicit offset and authored description" do
    text = EventText.plain(@event, "Bring a book.")
    assert text =~ "Community [meetup]"
    assert text =~ "Starts: 2026-10-15T18:00:00-04:00 (America/Toronto)"
    assert text =~ "Ends: 2026-10-15T20:00:00-04:00 (America/Toronto)"
    assert text =~ "Location: Hall & garden, 1 Main St, Toronto"
    assert text =~ "Link: https://events.example/meet(up)"
    assert String.ends_with?(text, "\n\nBring a book.")
  end

  test "does not invent a timezone for a wire date" do
    text = EventText.plain(Map.delete(@event, "timezone"), "")
    assert text =~ "Starts: 2026-10-15T18:00:00-04:00"
    refute text =~ "UTC"
  end

  test "includes the lifecycle in text for readers without an event renderer" do
    event = Map.put(@event, "eventStatus", "https://schema.org/EventMovedOnline")
    assert EventText.plain(event, "Bring a book.") =~ "Status: Moved online"
  end

  test "uses a legacy calendar status only when the explicit status is absent" do
    legacy = Map.put(@event, "ical:status", "CANCELLED")
    assert EventText.plain(legacy, "") =~ "Status: Cancelled"

    current = Map.put(legacy, "eventStatus", "EventScheduled")
    refute EventText.plain(current, "") =~ "Status: Cancelled"
  end

  test "preserves all-day endpoints without shifting them to another date" do
    data =
      Map.merge(@event, %{
        "unfathomably:allDay" => true,
        "startTime" => "2026-10-15T00:00:00Z",
        "endTime" => "2026-10-16"
      })

    text = EventText.plain(data, nil)
    assert text =~ "Starts: 2026-10-15 (all day)"
    assert text =~ "Ends: 2026-10-16 (all day)"
    refute text =~ "America/Toronto"
  end

  test "keeps malformed optional dates readable" do
    text =
      EventText.plain(%{"type" => "Event", "startTime" => "not-a-date", "endTime" => %{}}, "")

    assert text == "Event\nStarts: not-a-date"

    assert EventText.plain(
             %{"type" => "Event", "allDay" => true, "startTime" => "not-a-date"},
             ""
           ) == text
  end

  test "escapes metadata HTML without re-encoding the already-rendered body" do
    data = %{
      "type" => "Event",
      "name" => "<b>Meetup</b> &amp; friends",
      "location" => "<img src=x onerror=alert(1)>Hall"
    }

    html = EventText.html(data, "<p>Authored <strong>description</strong>.</p>")
    assert html =~ "Meetup &amp; friends"
    assert html =~ "Location: Hall"
    assert html =~ "<strong>description</strong>"
    refute html =~ "onerror"
  end

  test "escapes Markdown metadata but preserves authored Markdown" do
    text = EventText.markdown(@event, "Authored **description**")
    assert text =~ ~S(Community \[meetup\])
    assert text =~ "Link: <https://events.example/meet%28up%29>"
    assert String.ends_with?(text, "Authored **description**")
  end

  for unsafe <- [
        "javascript:alert(1)",
        "data:text/html,unsafe",
        "file:///etc/passwd",
        "https://user:pass@events.example/",
        "https://events.example/\r\nx",
        "https://events.example/a b",
        "https://events.example/<x>",
        "https://events.example/\\x"
      ] do
    @unsafe unsafe
    test "rejects unsafe event link #{inspect(unsafe)}" do
      text =
        EventText.plain(
          %{"type" => "Event", "url" => @unsafe, "id" => "https://events.example/one"},
          ""
        )

      assert text == "Event\nLink: https://events.example/one"
    end
  end

  test "bounds nested and oversized optional URL forms" do
    nested = Enum.reduce(1..8, "https://events.example/hidden", fn _, value -> [value] end)

    for value <- [nested, "https://events.example/" <> String.duplicate("x", 2_048)] do
      assert EventText.plain(%{"type" => "Event", "url" => value}, "") == "Event"
    end
  end

  test "rejects invalid UTF-8 and oversized display fields without exceptions" do
    for value <- [<<255>>, String.duplicate("x", 4_097), %{}, [], 10] do
      assert EventText.plain(
               %{"type" => "Event", "name" => value, "startTime" => value, "location" => value},
               ""
             ) == "Event"
    end
  end

  test "normalizes control characters in display fields" do
    assert EventText.plain(%{"type" => "Event", "location" => "Hall\r\nannex"}, "") ==
             "Event\nLocation: Hall annex"
  end

  test "accepts case-insensitive HTTP schemes without dropping the event link" do
    for url <- ["HTTPS://events.example/one", "HTTP://events.example/one"] do
      assert EventText.plain(%{"type" => "Event", "url" => url}, "") =~ url
    end
  end

  test "malformed URI authorities do not raise while rendering" do
    for url <- [
          "https://events.example:bad/one",
          "https://[bad/one",
          "https://events.example:999999/one"
        ] do
      assert EventText.plain(
               %{"type" => "Event", "url" => url, "id" => "https://events.example/fallback"},
               ""
             ) == "Event\nLink: https://events.example/fallback"
    end
  end

  test "leaves ordinary objects unchanged in every output mode" do
    for data <- [%{"type" => "Note"}, %{}, nil] do
      assert EventText.plain(data, " unchanged ") == " unchanged "
      assert EventText.html(data, "<p>unchanged</p>") == "<p>unchanged</p>"
      assert EventText.markdown(data, "**unchanged**") == "**unchanged**"
    end
  end
end

# end of event_text_test.exs
