# Project: Unfathomably
# File: forge_fed_object_discovery_test.exs
# Purpose: Cover actionable ForgeFed actor discovery.
#
# Responsibilities:
# - identify direct TicketTracker actors as issue destinations
# - use an advertised tracker for project and repository actors
# - avoid presenting Factory actors as issue trackers
#
# This file intentionally does not contact a remote forge or publish activities.

defmodule Pleroma.Web.ActivityPub.ForgeFedObjectDiscoveryTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ForgeFedObjectDiscovery

  test "offers issue filing only when a remote actor exposes a tracker destination" do
    tracker_url = "https://vervis.example/decks/issues"

    tracker =
      insert(:user,
        actor_type: "TicketTracker",
        ap_id: tracker_url,
        local: false,
        name: "Issue tracker",
        nickname: "issues@vervis.example"
      )

    project =
      insert(:user,
        actor_extensions: %{"ticketsTrackedBy" => tracker_url},
        actor_type: "Project",
        ap_id: "https://forge.example/projects/unfathomably",
        local: false,
        name: "Unfathomably",
        nickname: "unfathomably@forge.example"
      )

    factory =
      insert(:user,
        actor_type: "Factory",
        ap_id: "https://vervis.example/factories/community",
        local: false,
        name: "Community factory",
        nickname: "community@vervis.example"
      )

    items = ForgeFedObjectDiscovery.search(%{"limit" => 30})["items"]

    tracker_item = Enum.find(items, &(&1["id"] == tracker.id))
    project_item = Enum.find(items, &(&1["id"] == project.id))
    factory_item = Enum.find(items, &(&1["id"] == factory.id))

    assert tracker_item["can_file_locally"]
    assert project_item["can_file_locally"]
    assert project_item["tracker_url"] == tracker_url
    refute factory_item["can_file_locally"]
  end

  defp object_with_activity(user, data) do
    object = insert(:note, user: user, data: data)
    insert(:note_activity, user: user, note: object, local: user.local)
    object
  end

  test "filters project tickets before pagination and does not include commits" do
    user = insert(:user)

    project =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Example"
      })

    other =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Other"
      })

    wanted =
      for number <- 1..3 do
        object_with_activity(user, %{
          "type" => "Ticket",
          "name" => "Issue #{number}",
          "context" => project.data["id"]
        })
      end

    object_with_activity(user, %{
      "type" => "Ticket",
      "name" => "Unrelated",
      "context" => other.data["id"]
    })

    object_with_activity(user, %{
      "type" => "Commit",
      "name" => "Commit",
      "context" => project.data["id"]
    })

    first = ForgeFedObjectDiscovery.search(%{"project" => project.data["id"], "limit" => 2})
    assert first["scope"] == "tickets"
    assert first["project_reference"] == project.data["id"]
    assert first["project"]["title"] == "Example"
    assert first["project"]["can_file_locally"]
    assert first["has_more"]
    assert first["next_offset"] == 2

    second =
      ForgeFedObjectDiscovery.search(%{
        "project" => project.data["id"],
        "limit" => 2,
        "offset" => 2
      })

    refute second["has_more"]

    assert Enum.sort(Enum.map(first["items"] ++ second["items"], & &1["activitypub_url"])) ==
             Enum.sort(Enum.map(wanted, & &1.data["id"]))

    assert Enum.all?(first["items"] ++ second["items"], &(&1["kind"] == "ticket"))
  end

  test "includes tickets addressed to a project's advertised tracker and embedded context" do
    project =
      insert(:user,
        local: false,
        actor_type: "Project",
        actor_extensions: %{"ticketsTrackedBy" => "https://forge.example/tracker"}
      )

    author = insert(:user, local: false)

    wanted =
      for context <- [
            project.ap_id,
            %{"id" => "https://forge.example/tracker"},
            %{"href" => "https://forge.example/tracker"}
          ] do
        object_with_activity(author, %{
          "type" => "Ticket",
          "name" => "A ticket",
          "context" => context
        })
      end

    result = ForgeFedObjectDiscovery.search(%{"project" => project.ap_id})

    assert Enum.sort(Enum.map(result["items"], & &1["activitypub_url"])) ==
             Enum.sort(Enum.map(wanted, & &1.data["id"]))

    assert result["project"]["tracker_url"] == "https://forge.example/tracker"
  end

  test "does not turn an invalid project selector into an unfiltered board" do
    user = insert(:user)
    object_with_activity(user, %{"type" => "Ticket", "name" => "Public issue"})

    for reference <- [
          "",
          "javascript:alert(1)",
          "https://user:password@forge.example/project",
          String.duplicate("x", 2049)
        ] do
      result = ForgeFedObjectDiscovery.search(%{"project" => reference})
      assert result["items"] == []
      assert result["project"] == nil
      assert result["scope"] == "tickets"
    end
  end

  test "deduplicates Create and Update envelopes before limiting ticket pages" do
    user = insert(:user)
    first = object_with_activity(user, %{"type" => "Ticket", "name" => "First"})
    second = object_with_activity(user, %{"type" => "Ticket", "name" => "Second"})

    for _ <- 1..4 do
      insert(:note_activity, user: user, note: second, data_attrs: %{"type" => "Update"})
    end

    result = ForgeFedObjectDiscovery.search(%{"scope" => "tickets", "limit" => 2})

    assert Enum.sort(Enum.map(result["items"], & &1["activitypub_url"])) ==
             Enum.sort([first.data["id"], second.data["id"]])

    refute result["has_more"]
  end

  test "hides current private objects even when an old envelope was public" do
    user = insert(:user)

    project =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Private project"
      })

    ticket =
      object_with_activity(user, %{
        "type" => "Ticket",
        "name" => "Private issue",
        "context" => project.data["id"]
      })

    for object <- [project, ticket] do
      object
      |> Ecto.Changeset.change(data: Map.merge(object.data, %{"to" => [user.ap_id], "cc" => []}))
      |> Pleroma.Repo.update!()
    end

    result = ForgeFedObjectDiscovery.search(%{"project" => project.data["id"]})
    assert result["project"] == nil
    assert result["items"] == []
    unfiltered = ForgeFedObjectDiscovery.search(%{})

    refute Enum.any?(
             unfiltered["items"],
             &(&1["activitypub_url"] in [project.data["id"], ticket.data["id"]])
           )
  end

  test "does not offer filing on archived or moved destinations" do
    user = insert(:user)

    project =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Archived",
        "projectStatus" => "archived"
      })

    result = ForgeFedObjectDiscovery.search(%{"project" => project.data["id"]})
    refute result["project"]["can_file_locally"]
    assert result["project"]["is_archived"]

    for extensions <- [%{"isArchived" => true}, %{"movedTo" => "https://forge.example/new"}] do
      tracker =
        insert(:user, local: false, actor_type: "TicketTracker", actor_extensions: extensions)

      result = ForgeFedObjectDiscovery.search(%{"project" => tracker.ap_id})
      refute result["project"]["can_file_locally"]
    end
  end

  test "projects scope filters mixed activity before paging across local and remote projects" do
    user = insert(:user)

    local =
      for number <- 1..3 do
        object_with_activity(user, %{
          "type" => "https://unfathomably.social/ns#SoftwareProject",
          "name" => "Local project #{number}"
        })
      end

    remote =
      for type <- ["Project", "Repository", "TicketTracker", "PatchTracker"] do
        insert(:user, local: false, actor_type: type, name: "Remote #{type}")
      end

    for number <- 1..12 do
      object_with_activity(user, %{"type" => "Commit", "name" => "Busy commit #{number}"})
    end

    object_with_activity(user, %{"type" => "Ticket", "name" => "A ticket"})
    insert(:user, local: false, actor_type: "Factory")

    pages =
      for offset <- [0, 2, 4, 6] do
        ForgeFedObjectDiscovery.search(%{"scope" => "projects", "limit" => 2, "offset" => offset})
      end

    assert Enum.all?(pages, &(&1["scope"] == "projects"))
    assert hd(pages)["has_more"]
    refute List.last(pages)["has_more"]
    items = Enum.flat_map(pages, & &1["items"])
    expected = Enum.map(local, & &1.data["id"]) ++ Enum.map(remote, & &1.ap_id)
    assert Enum.sort(Enum.map(items, & &1["activitypub_url"])) == Enum.sort(expected)

    assert Enum.all?(
             items,
             &(&1["kind"] in ["project", "repository", "ticket_tracker", "patch_tracker"])
           )
  end

  test "projects scope deduplicates update envelopes before its page limit" do
    user = insert(:user)

    first =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "First"
      })

    second =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Second"
      })

    for _ <- 1..4 do
      insert(:note_activity, user: user, note: second, data_attrs: %{"type" => "Update"})
    end

    result = ForgeFedObjectDiscovery.search(%{"scope" => "projects", "limit" => 2})
    refute result["has_more"]

    assert Enum.sort(Enum.map(result["items"], & &1["activitypub_url"])) ==
             Enum.sort([first.data["id"], second.data["id"]])
  end

  test "projects scope excludes current private objects and hidden or inactive actors" do
    user = insert(:user)

    project =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Private"
      })

    project
    |> Ecto.Changeset.change(data: Map.merge(project.data, %{"to" => [user.ap_id], "cc" => []}))
    |> Pleroma.Repo.update!()

    insert(:user, local: false, actor_type: "Project", invisible: true)
    insert(:user, local: false, actor_type: "Repository", is_active: false)
    assert ForgeFedObjectDiscovery.search(%{"scope" => "projects"})["items"] == []
  end

  test "projects scope searches project names without admitting similarly named commits" do
    user = insert(:user)

    wanted =
      object_with_activity(user, %{
        "type" => "https://unfathomably.social/ns#SoftwareProject",
        "name" => "Needle toolkit"
      })

    remote = insert(:user, local: false, actor_type: "Project", name: "Needle project")

    object_with_activity(user, %{
      "type" => "https://unfathomably.social/ns#SoftwareProject",
      "name" => "Unrelated"
    })

    object_with_activity(user, %{"type" => "Commit", "name" => "Needle commit"})
    result = ForgeFedObjectDiscovery.search(%{"scope" => "projects", "q" => "needle"})

    assert Enum.sort(Enum.map(result["items"], & &1["activitypub_url"])) ==
             Enum.sort([wanted.data["id"], remote.ap_id])
  end

  test "an invalid project selector cannot fall back to the project directory" do
    user = insert(:user)

    object_with_activity(user, %{
      "type" => "https://unfathomably.social/ns#SoftwareProject",
      "name" => "Public project"
    })

    result = ForgeFedObjectDiscovery.search(%{"scope" => "projects", "project" => ""})
    assert result["scope"] == "tickets"
    assert result["items"] == []
  end
end

# end of test/pleroma/web/activity_pub/forge_fed_object_discovery_test.exs
