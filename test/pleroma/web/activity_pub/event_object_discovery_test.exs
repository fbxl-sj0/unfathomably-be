# Unfathomably event discovery tests
# -----------------------------------
#
# File: event_object_discovery_test.exs
#
# Purpose:
#   Protect the shared discovery boundary for local and federated Events.
#
# Responsibilities:
#   - prove a public locally-created Event appears in event search
#   - prove its local organizer metadata is hydrated for the frontend
#   - prove non-public local Events remain outside public discovery
#
# This file intentionally does not test browser interaction, remote Mobilizon
# state, or RSVP delivery. Those belong to the stock Mobilizon workflow harness.

defmodule Pleroma.Web.ActivityPub.EventObjectDiscoveryTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.EventObjectDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  test "public local events are searchable while private local events remain hidden" do
    organizer = insert(:user, nickname: "event-organizer")

    insert_event(organizer, [@public], "Public planning session", "public", true)
    insert_event(organizer, [organizer.ap_id], "Private planning session", "private", true)

    assert %{"items" => [event]} =
             EventObjectDiscovery.search(%{"q" => "Public planning", "limit" => "10"})

    assert event["kind"] == "local_event"
    assert event["title"] == "Public planning session"
    assert event["organizer"]["handle"] == "@event-organizer@localhost"

    assert %{"items" => []} =
             EventObjectDiscovery.search(%{"q" => "Private planning", "limit" => "10"})
  end

  defp insert_event(organizer, recipients, title, suffix, local) do
    object_id = "https://example.test/events/#{suffix}"

    event =
      insert(:note,
        user: organizer,
        data: %{
          "id" => object_id,
          "url" => object_id,
          "type" => "Event",
          "actor" => organizer.ap_id,
          "attributedTo" => organizer.ap_id,
          "name" => title,
          "content" => "A scheduled event",
          "startTime" =>
            DateTime.utc_now() |> DateTime.add(3_600, :second) |> DateTime.to_iso8601(),
          "endTime" =>
            DateTime.utc_now() |> DateTime.add(7_200, :second) |> DateTime.to_iso8601(),
          "to" => recipients,
          "cc" => []
        }
      )

    insert(:note_activity,
      user: organizer,
      note: event,
      local: local,
      recipients: recipients
    )
  end
end

# end of event_object_discovery_test.exs
