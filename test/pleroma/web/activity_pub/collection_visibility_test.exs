# Project: Unfathomably ActivityPub collections
# File: collection_visibility_test.exs
# Purpose: Keep missing actors and restricted pins inside collection boundaries.
# Responsibilities: Cover root/page misses and public featured-object eligibility.
# Does not send federation activities or change production accounts.

defmodule Pleroma.Web.ActivityPub.CollectionVisibilityTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.UserView
  alias Pleroma.Web.ActivityPub.Utils

  import Pleroma.Factory

  require Pleroma.Constants

  setup do: clear_config([:instance, :federating], true)

  test "unknown actor collection roots return not found", %{conn: conn} do
    for collection <- [
          "following",
          "followers",
          "outbox",
          "collections/featured",
          "collections/moderators"
        ] do
      response =
        conn
        |> recycle()
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/missing_collection_actor/#{collection}")

      assert response.status == 404
    end
  end

  test "unknown actor collection pages return not found", %{conn: conn} do
    for collection <- ["following?page=1", "followers?page=1", "outbox?page=true"] do
      response =
        conn
        |> recycle()
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/missing_collection_actor/#{collection}")

      assert response.status == 404
    end
  end

  test "unknown audio library roots and pages return the normal miss", %{conn: conn} do
    conn = assign(conn, :user, nil)

    for params <- [
          %{"nickname" => "missing_collection_actor"},
          %{"nickname" => "missing_collection_actor", "page" => "true"}
        ] do
      assert {:error, :not_found} = ActivityPubController.audio_library(conn, params)
    end
  end

  test "featured keeps public and unlisted pins but excludes restricted pins" do
    user = insert(:user)
    public = pinned_object(user, %{"to" => [Pleroma.Constants.as_public()], "cc" => []})

    unlisted =
      pinned_object(user, %{
        "to" => [user.follower_address],
        "cc" => [Pleroma.Constants.as_public()]
      })

    local = pinned_object(user, %{"to" => [Utils.as_local_public()], "cc" => []})
    private = pinned_object(user, %{"to" => [user.follower_address], "cc" => []})
    collection = featured(user, [public, unlisted, local, private])

    assert Enum.sort(Enum.map(collection["orderedItems"], & &1["id"])) ==
             Enum.sort([public.data["id"], unlisted.data["id"]])

    assert collection["totalItems"] == 2
  end

  test "group featured collections omit private pinned objects and their media" do
    group =
      insert(:user,
        actor_type: "Group",
        local: false,
        ap_id: "https://groups.example/c/readers"
      )

    public =
      pinned_object(group, %{
        "to" => [Pleroma.Constants.as_public()],
        "cc" => []
      })

    private =
      pinned_object(group, %{
        "to" => [group.follower_address],
        "cc" => [],
        "attachment" => [
          %{
            "type" => "Document",
            "mediaType" => "image/jpeg",
            "name" => "Private featured media marker",
            "url" => [
              %{
                "type" => "Link",
                "mediaType" => "image/jpeg",
                "href" => "https://media.example/private-featured-group-pin.jpg"
              }
            ]
          }
        ]
      })

    collection = featured(group, [public, private])
    serialized_collection = Jason.encode!(collection)

    assert [public_item] = collection["orderedItems"]
    assert public_item["id"] == public.data["id"]
    assert collection["totalItems"] == 1
    refute String.contains?(serialized_collection, private.data["id"])
    refute String.contains?(serialized_collection, "Private featured media marker")
    refute String.contains?(serialized_collection, "private-featured-group-pin.jpg")
  end

  test "a legacy direct-message flag cannot be overridden by a public recipient" do
    user = insert(:user)

    object =
      pinned_object(user, %{
        "to" => [Pleroma.Constants.as_public()],
        "cc" => [],
        "directMessage" => true
      })

    assert %{"orderedItems" => [], "totalItems" => 0} = featured(user, [object])
  end

  test "deleted and missing pinned objects do not enter the featured collection" do
    user = insert(:user)

    deleted =
      pinned_object(user, %{
        "type" => "Tombstone",
        "to" => [Pleroma.Constants.as_public()],
        "cc" => []
      })

    user = %{
      user
      | pinned_objects: %{
          deleted.data["id"] => NaiveDateTime.utc_now(),
          "https://missing.example/objects/never-stored" => NaiveDateTime.utc_now()
        }
    }

    assert %{"orderedItems" => [], "totalItems" => 0} =
             UserView.render("featured.json", %{user: user})
  end

  # A stale pin can survive later object edits. Build that stored state directly
  # rather than depending on the API's admission checks to reproduce it.
  defp pinned_object(user, fields) do
    object = build(:note, user: user)

    object
    |> Ecto.Changeset.change(data: Map.merge(object.data, fields))
    |> Repo.insert!()
  end

  defp featured(user, objects) do
    pins = Map.new(objects, fn %Object{data: data} -> {data["id"], NaiveDateTime.utc_now()} end)
    UserView.render("featured.json", %{user: %{user | pinned_objects: pins}})
  end
end

# end of collection_visibility_test.exs
