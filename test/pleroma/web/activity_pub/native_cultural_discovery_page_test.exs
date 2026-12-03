# Project: Unfathomably
# File: native_cultural_discovery_page_test.exs
# Purpose: Check public cultural discovery across legacy Create envelopes.
# Responsibilities: Audience guards, stable pages, deduplication and viewer blocks.
# This file does not fetch peers, publish federation traffic or replace stock tests.

defmodule Pleroma.Web.ActivityPub.NativeCulturalDiscoveryPageTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.NeoDBActivityDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["read:search"])

    conn =
      build_conn()
      |> assign(:user, user)
      |> assign(:token, token)

    {:ok, conn: conn, user: user}
  end

  test "public cultural discovery requires a public Create envelope" do
    record = cultural_activity("Public object")

    record.activity
    |> Ecto.Changeset.change(recipients: [record.user.ap_id])
    |> Repo.update!()

    assert %{"items" => [], "has_more" => false} = NeoDBActivityDiscovery.search(%{})
  end

  test "legacy Create duplicates do not produce a phantom next page", %{conn: conn} do
    record = cultural_activity("One review")
    latest = envelope(record, true, record.activity.inserted_at)

    result =
      conn
      |> get("/api/v1/discovery/native", %{"family" => "neodb_activity", "limit" => "1"})
      |> json_response(200)

    assert [%{"id" => id}] = result["items"]
    assert id == latest.id
    assert result["has_more"] == false
    assert result["next_offset"] == nil
  end

  test "cultural pages keep activity ordering while selecting one envelope per object" do
    first = cultural_activity("First review")
    second = cultural_activity("Second review", first.activity.inserted_at)
    latest = envelope(first, true, first.activity.inserted_at)

    assert %{"items" => [%{"id" => first_id}], "has_more" => true, "next_offset" => 1} =
             NeoDBActivityDiscovery.search(%{"limit" => "1"})

    assert first_id == latest.id

    assert %{"items" => [%{"id" => second_id}], "has_more" => false, "next_offset" => nil} =
             NeoDBActivityDiscovery.search(%{"limit" => "1", "offset" => "1"})

    assert second_id == second.activity.id
  end

  test "a private duplicate cannot suppress a public cultural post" do
    record = cultural_activity("Public review")
    envelope(record, false, record.activity.inserted_at)

    assert %{"items" => [%{"id" => id}], "has_more" => false} =
             NeoDBActivityDiscovery.search(%{"limit" => "1"})

    assert id == record.activity.id
  end

  test "authenticated cultural discovery hides a blocked author", %{conn: conn, user: user} do
    record = cultural_activity("Blocked review")
    assert {:ok, _} = User.block(user, record.user)

    result =
      conn
      |> assign(:user, User.get_cached_by_id(user.id))
      |> get("/api/v1/discovery/native", %{"family" => "neodb_activity"})
      |> json_response(200)

    assert result["items"] == []
  end

  test "direct cultural discovery applies the current reader's author blocks", %{user: user} do
    record = cultural_activity("Blocked direct review")
    assert {:ok, _} = User.block(user, record.user)

    assert %{"items" => [], "has_more" => false, "next_offset" => nil} =
             NeoDBActivityDiscovery.search(%{reading_user: user})

    assert %{"items" => [_item]} = NeoDBActivityDiscovery.search(%{})
  end

  test "blocked cultural authors do not consume the first visible page", %{conn: conn, user: user} do
    visible = cultural_activity("Visible review")
    blocked = cultural_activity("Blocked newer review", visible.activity.inserted_at)
    envelope(blocked, true, visible.activity.inserted_at)
    assert {:ok, _} = User.block(user, blocked.user)

    result =
      conn
      |> assign(:user, User.get_cached_by_id(user.id))
      |> get("/api/v1/discovery/native", %{"family" => "neodb_activity", "limit" => "1"})
      |> json_response(200)

    assert [%{"id" => id}] = result["items"]
    assert id == visible.activity.id
    refute result["has_more"]
    assert result["next_offset"] == nil
  end

  test "followed cultural activity is filtered before pagination", %{conn: conn, user: user} do
    followed = cultural_activity("Followed review")
    cultural_activity("Newer review from another account")

    assert {:ok, _follower, _following} = FollowingRelationship.follow(user, followed.user)

    result =
      conn
      |> get("/api/v1/discovery/native", %{
        "family" => "neodb_activity",
        "limit" => "1",
        "source" => "following"
      })
      |> json_response(200)

    assert [%{"id" => id}] = result["items"]
    assert id == followed.activity.id
    assert result["source"] == "following"
    assert result["available_sources"] == ["all", "following"]
    refute result["has_more"]
  end

  test "anonymous readers cannot request followed cultural activity" do
    cultural_activity("Private to the follow filter")

    assert %{
             "items" => [],
             "source" => "following",
             "available_sources" => ["all"],
             "has_more" => false
           } = NeoDBActivityDiscovery.search(%{"source" => "following"})
  end

  test "cultural collection discovery includes ordered typed items and pending references" do
    user = insert(:user, local: false)
    catalog = "https://culture.example/movie/collection-fixture"

    insert(:note,
      data: %{"id" => catalog, "type" => "Movie", "name" => "Arrival", "to" => [@public]}
    )

    object =
      insert(:note,
        user: user,
        data: %{
          "attributedTo" => user.ap_id,
          "to" => [@public],
          "relatedWith" => [
            %{
              "id" => "https://culture.example/collections/list",
              "type" => "OrderedCollection",
              "attributedTo" => user.ap_id,
              "name" => "Films to watch",
              "items" => [
                %{"withRegardTo" => catalog},
                %{"withRegardTo" => "https://culture.example/movie/not-received"}
              ]
            }
          ]
        }
      )

    envelope(%{user: user, object: object}, true, nil)
    assert %{"items" => [item]} = NeoDBActivityDiscovery.search(%{})
    assert item["kind"] == "neodb_collection"
    assert [%{"title" => "Arrival"}, %{"resolved" => false}] = item["collection_items"]
    assert item["collection_items_complete"]
    assert item["collection_pending_items"] == 1
  end

  test "legacy localized metadata renders from cultural cache without rewriting its object" do
    record = cultural_activity("Cached review")

    data =
      Map.put(record.object.data, "tag", [
        %{
          "type" => "Movie",
          "id" => "https://culture.example/movie/legacy",
          "localized_title" => [%{"lang" => "en", "text" => %{"plainText" => "Legacy film"}}],
          "localized_description" => [%{"text" => %{"plainText" => "Legacy <b>description</b>"}}]
        }
      ])

    object = record.object |> Ecto.Changeset.change(data: data) |> Repo.update!()

    assert %{"items" => [item]} = NeoDBActivityDiscovery.search(%{})
    assert item["catalog_name"] == "Legacy film"
    assert item["catalog_description"] == "Legacy description"
    assert Repo.get!(Pleroma.Object, object.id).data == data
  end

  defp cultural_activity(name, timestamp \\ nil) do
    user = insert(:user, local: false)
    catalog = "https://culture.example/movie/" <> Ecto.UUID.generate()

    object =
      insert(:note,
        user: user,
        data: %{
          "name" => name,
          "attributedTo" => user.ap_id,
          "to" => [@public],
          "cc" => [],
          "tag" => [%{"type" => "Movie", "id" => catalog, "name" => name}],
          "relatedWith" => [
            %{"type" => "Review", "withRegardTo" => catalog, "content" => "Worth watching"}
          ]
        }
      )

    record = %{user: user, object: object}
    Map.put(record, :activity, envelope(record, true, timestamp))
  end

  defp envelope(record, public?, timestamp) do
    activity = insert(:note_activity, user: record.user, note: record.object, local: false)
    recipients = if public?, do: [@public], else: [record.user.ap_id]

    changes = %{
      recipients: recipients,
      data: Map.merge(activity.data, %{"to" => recipients, "cc" => []})
    }

    # Equal timestamps exercise the id tie-breaker without wall-clock races.
    changes = if timestamp, do: Map.put(changes, :inserted_at, timestamp), else: changes

    activity |> Ecto.Changeset.change(changes) |> Repo.update!()
  end
end

# end of native_cultural_discovery_page_test.exs
