# Project: Unfathomably route discovery
# File: route_object_discovery_visibility_test.exs
# Purpose: Exercise public-cache visibility at the real PostgreSQL boundary.
# Responsibilities: Object audience authority, legacy recipients and opt-outs.
# This file does not contact peers or mutate production content.

defmodule Pleroma.Web.ActivityPub.RouteObjectDiscoveryVisibilityTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.RouteObjectDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  for {name, audience} <- [
        {"public to array", %{"to" => [@public], "cc" => []}},
        {"public cc array", %{"to" => [], "cc" => [@public]}},
        {"public to string", %{"to" => @public}},
        {"public cc string", %{"cc" => @public}}
      ] do
    test "discovers #{name} even with a private envelope" do
      trail = stored_trail(unquote(Macro.escape(audience)), %{"to" => [], "cc" => []})
      assert Enum.any?(RouteObjectDiscovery.search(%{})["items"], &(&1["id"] == trail.id))
    end
  end

  for {name, audience} <- [
        {"addressed object", %{"to" => ["https://routes.example/users/reader"], "cc" => []}},
        {"followers-only object", %{"cc" => ["https://routes.example/users/author/followers"]}},
        {"explicit empty audience", %{"to" => [], "cc" => []}},
        {"null audience", %{"to" => nil}},
        {"non-recipient value", %{"cc" => true}}
      ] do
    test "does not expose #{name} through a public envelope" do
      stored_trail(unquote(Macro.escape(audience)))
      assert RouteObjectDiscovery.search(%{})["items"] == []
    end
  end

  test "retains public envelope recipients for legacy objects with no audience fields" do
    trail = stored_trail(%{})
    assert [%{"id" => id}] = RouteObjectDiscovery.search(%{})["items"]
    assert id == trail.id
  end

  test "discovers a public Wanderer list without requiring route metadata" do
    list =
      stored_trail(%{
        "id" => "https://routes.example/api/v1/list/reading-list",
        "url" => "https://routes.example/lists/@walker/reading-list",
        "tag" => []
      })

    assert [%{"id" => id, "kind" => "list"}] = RouteObjectDiscovery.search(%{})["items"]
    assert id == list.id
  end

  test "does not promote an audience-less legacy object with a private envelope" do
    stored_trail(%{}, %{"to" => [], "cc" => []})
    assert RouteObjectDiscovery.search(%{})["items"] == []
  end

  test "text search finds both trails and lists with matching public records" do
    trail = stored_trail(%{"name" => "Orchard route", "to" => [@public]})

    list =
      stored_trail(%{
        "id" => "https://routes.example/api/v1/list/orchard",
        "url" => "https://routes.example/lists/@walker/orchard",
        "name" => "Orchard collection",
        "tag" => [],
        "to" => [@public]
      })

    stored_trail(%{"name" => "Orchard draft", "to" => []})
    stored_trail(%{"name" => "Unrelated route", "to" => [@public]})

    results = RouteObjectDiscovery.search(%{"q" => "orchard"})["items"]
    assert Enum.sort(Enum.map(results, & &1["id"])) == Enum.sort([trail.id, list.id])
  end

  for field <- ["indexable", "discoverable"] do
    test "respects explicit #{field} opt-out before pagination" do
      visible = stored_trail(%{"to" => [@public]})
      stored_trail(%{"to" => [@public], unquote(field) => false})
      result = RouteObjectDiscovery.search(%{"limit" => 1})
      assert [%{"id" => id}] = result["items"]
      assert id == visible.id
      refute result["has_more"]
    end
  end

  test "does not treat string opt-out lookalikes as boolean policy" do
    trail = stored_trail(%{"to" => [@public], "indexable" => "false"})
    assert [%{"id" => id}] = RouteObjectDiscovery.search(%{})["items"]
    assert id == trail.id
  end

  test "excludes a cached tombstone even when its envelope remains public" do
    stored_trail(%{"type" => "Tombstone", "to" => [@public]})
    assert RouteObjectDiscovery.search(%{})["items"] == []
  end

  test "private newer routes cannot consume a public discovery page" do
    first = stored_trail(%{"to" => [@public]})
    second = stored_trail(%{"cc" => [@public]})
    stored_trail(%{"to" => []})
    page = RouteObjectDiscovery.search(%{"limit" => 1})
    assert page["has_more"]
    assert page["next_offset"] == 1
    next = RouteObjectDiscovery.search(%{"limit" => 1, "offset" => 1})

    assert Enum.sort(Enum.map(page["items"] ++ next["items"], & &1["id"])) ==
             Enum.sort([first.id, second.id])

    refute next["has_more"]
  end

  defp stored_trail(object_fields, envelope_fields \\ %{"to" => [@public], "cc" => []}) do
    actor = insert(:user, local: false)
    identifier = Ecto.UUID.generate()

    data =
      %{
        "id" => "https://routes.example/api/v1/trail/#{identifier}",
        "type" => "Note",
        "name" => "Cached trail",
        "attributedTo" => actor.ap_id,
        "tag" => [%{"type" => "Note", "name" => "distance", "content" => "1250 m"}]
      }
      |> Map.merge(object_fields)

    object = Repo.insert!(%Object{data: data})

    envelope =
      %{
        "id" => "https://routes.example/activities/#{identifier}",
        "type" => "Create",
        "actor" => actor.ap_id,
        "object" => object.data["id"]
      }
      |> Map.merge(envelope_fields)

    Repo.insert!(%Activity{
      data: envelope,
      actor: actor.ap_id,
      recipients: [@public],
      local: false
    })
  end
end

# end of route_object_discovery_visibility_test.exs
