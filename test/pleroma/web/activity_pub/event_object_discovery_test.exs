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

  alias Pleroma.Repo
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

  test "search matches event tags without exposing a private event with the same tag" do
    organizer = insert(:user)
    tags = %{"tag" => [%{"type" => "Hashtag", "name" => "#SeedSwap"}]}

    insert_event(organizer, [@public], "Public gathering", "tag-public", true, tags)
    insert_event(organizer, [organizer.ap_id], "Private gathering", "tag-private", true, tags)

    assert %{"items" => [%{"title" => "Public gathering"}]} =
             EventObjectDiscovery.search(%{"q" => "seedswap"})
  end

  test "a public Event object does not override a private Create audience" do
    organizer = insert(:user)

    {_object, activity} =
      insert_event(organizer, [@public], "Private envelope", "private-envelope", true)

    activity
    |> Ecto.Changeset.change(
      data: Map.put(activity.data, "to", [organizer.ap_id]),
      recipients: [organizer.ap_id]
    )
    |> Repo.update!()

    assert %{"items" => []} = EventObjectDiscovery.search(%{"q" => "Private envelope"})
  end

  test "duplicate Create envelopes do not hide another event behind pagination" do
    organizer = insert(:user, nickname: "event-pagination-organizer")

    {earlier_event, _activity} =
      insert_event(organizer, [@public], "Earlier event", "earlier", true)

    insert_event(organizer, [@public], "Later event", "later", true)

    insert(:note_activity,
      user: organizer,
      note: earlier_event,
      local: true,
      recipients: [@public]
    )

    assert %{
             "items" => [%{"title" => "Earlier event"}],
             "has_more" => true,
             "next_offset" => next_offset
           } = EventObjectDiscovery.search(%{"limit" => "1"})

    assert %{"items" => [%{"title" => "Later event"}], "has_more" => false} =
             EventObjectDiscovery.search(%{"limit" => "1", "offset" => next_offset})
  end

  test "Mobilizon organizer collections expose bounded local-resolvable actors" do
    organizer = insert(:user, nickname: "event-organizer")
    cohost = insert(:user, nickname: "event-cohost")
    remote_url = "https://mobilizon.example/@community"

    insert_event(organizer, [@public], "Community gathering", "organizers", true, %{
      "organizers" => %{
        "type" => "OrganizersCollection",
        "items" => [
          %{"type" => "Person", "id" => cohost.ap_id, "name" => "Local co-host"},
          %{"type" => "Organization", "id" => remote_url, "name" => "Community group"},
          %{"type" => "Person", "id" => "javascript:alert(1)", "name" => "Invalid actor"}
        ]
      }
    })

    assert %{"items" => [event]} =
             EventObjectDiscovery.search(%{"q" => "Community gathering", "limit" => "10"})

    assert Enum.map(event["organizers"], & &1["url"]) == [cohost.ap_id, remote_url]
    assert hd(event["organizers"])["handle"] == "@event-cohost@localhost"
    assert List.last(event["organizers"])["name"] == "Community group"
  end

  defp insert_event(organizer, recipients, title, suffix, local, extra_data \\ %{}) do
    object_id = "https://example.test/events/#{suffix}"

    event =
      insert(:note,
        user: organizer,
        data:
          Map.merge(
            %{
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
            },
            extra_data
          )
      )

    activity =
      insert(:note_activity,
        user: organizer,
        note: event,
        local: local,
        recipients: recipients
      )

    {event, activity}
  end
end

# end of event_object_discovery_test.exs
