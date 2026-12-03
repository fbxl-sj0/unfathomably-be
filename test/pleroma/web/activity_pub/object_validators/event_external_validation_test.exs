# Unfathomably BE: external event registration validation.
# Checks the ActivityPub Event contract without creating an attendance record.
# This file does not test remote registration services.
defmodule Pleroma.Web.ActivityPub.ObjectValidators.EventExternalValidationTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ObjectValidators.EventValidator

  defp event(changes) do
    actor = insert(:user, local: false, ap_id: "https://events.example/@organizer")

    Map.merge(
      %{
        "id" => "https://events.example/events/1",
        "type" => "Event",
        "actor" => actor.ap_id,
        "attributedTo" => actor.ap_id,
        "context" => "https://events.example/contexts/1",
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "startTime" => "2026-10-04T14:00:00+02:00"
      },
      changes
    )
  end

  test "rejects remote events ending before their start instant" do
    assert %{valid?: false, errors: errors} =
             %{"endTime" => "2026-10-04T11:59:59Z"}
             |> event()
             |> EventValidator.cast_and_validate()

    assert Keyword.has_key?(errors, :endTime)
  end

  test "accepts equal endpoints expressed with different timezone offsets" do
    assert %{valid?: true} =
             %{"endTime" => "2026-10-04T12:00:00Z"}
             |> event()
             |> EventValidator.cast_and_validate()
  end

  test "accepts FEP-8a8e displayEndTime as a boolean" do
    assert %{valid?: true, changes: %{displayEndTime: false}} =
             %{
               "endTime" => "2026-10-04T15:00:00+02:00",
               "displayEndTime" => false
             }
             |> event()
             |> EventValidator.cast_and_validate()
  end

  test "accepts an unnamed physical place with coordinates and an online location" do
    assert %{valid?: true, changes: %{location: location}} =
             %{
               "location" => [
                 %{
                   "type" => "Place",
                   "latitude" => 43.0,
                   "longitude" => -79.0,
                   "address" => %{
                     "type" => "PostalAddress",
                     "addressLocality" => "Toronto"
                   }
                 },
                 %{
                   "type" => "VirtualLocation",
                   "url" => "https://events.example/live"
                 }
               ]
             }
             |> event()
             |> EventValidator.cast_and_validate()

    location = Ecto.Changeset.apply_changes(location)
    assert is_nil(location.name)
    assert location.latitude == 43.0
    assert location.longitude == -79.0
  end

  test "preserves the name on a structured Event Place" do
    assert %{valid?: true, changes: %{location: location}} =
             %{
               "location" => %{
                 "type" => "Place",
                 "name" => "Community hall",
                 "latitude" => 43.0,
                 "longitude" => -79.0
               }
             }
             |> event()
             |> EventValidator.cast_and_validate()

    place = Ecto.Changeset.apply_changes(location)
    assert place.name == "Community hall"
    assert place.latitude == 43.0
    assert place.longitude == -79.0
  end

  test "keeps an event when an optional attachment has an unsupported shape" do
    assert %{valid?: true, changes: %{attachment: [image]}} =
             %{
               "attachment" => [
                 %{
                   "type" => "Image",
                   "mediaType" => "image/jpeg",
                   "url" => "https://events.example/banner.jpg"
                 },
                 %{"type" => "Service", "url" => "https://events.example/unknown"},
                 "malformed attachment"
               ],
               "futureEventProperty" => %{"type" => "FutureEventExtension"}
             }
             |> event()
             |> EventValidator.cast_and_validate()

    image = Ecto.Changeset.apply_changes(image)
    assert image.type == "Image"
    assert image.mediaType == "image/jpeg"
  end

  test "rejects a non-boolean FEP-8a8e displayEndTime value" do
    assert %{valid?: false, errors: errors} =
             %{"displayEndTime" => "hidden"}
             |> event()
             |> EventValidator.cast_and_validate()

    assert Keyword.has_key?(errors, :displayEndTime)
  end

  test "accepts nullable summaries and content with full ISO revision dates" do
    assert %{valid?: true} =
             %{
               "content" => nil,
               "summary" => nil,
               "published" => "2026-10-01T01:02:03.456Z",
               "updated" => "2026-10-02T01:02:03.456Z",
               "interactionPolicy" => %{
                 "canQuote" => %{
                   "automaticApproval" => "https://www.w3.org/ns/activitystreams#Public"
                 }
               }
             }
             |> event()
             |> EventValidator.cast_and_validate()
  end

  test "keeps endpoint casting failures instead of raising during order validation" do
    assert %{valid?: false, errors: errors} =
             %{"endTime" => "tomorrow"} |> event() |> EventValidator.cast_and_validate()

    assert Keyword.has_key?(errors, :endTime)
  end

  test "accepts Mobilizon external registration and still rejects unknown join modes" do
    actor = insert(:user, local: false, ap_id: "https://mobilizon.example/@organizer")

    event = %{
      "id" => "https://mobilizon.example/events/external-registration",
      "type" => "Event",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "context" => "https://mobilizon.example/contexts/external-registration",
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "joinMode" => "external",
      "startTime" => "2026-10-04T07:00:00Z"
    }

    assert %{valid?: true} = EventValidator.cast_and_validate(event)

    assert %{valid?: false, errors: errors} =
             EventValidator.cast_and_validate(%{event | "joinMode" => "unknown"})

    assert Keyword.has_key?(errors, :joinMode)
  end
end

# end of event_external_validation_test.exs
