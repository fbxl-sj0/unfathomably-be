# Project: Unfathomably embedded featured collections
# File: embedded_featured_snapshot_test.exs
# Purpose: Exercise actor-document projection without synchronous page fetching.
# Responsibilities: Preserve partial metadata and accept complete inline graphs.
# Does not import embedded post bodies, contact peers or change production.

defmodule Pleroma.Web.ActivityPub.EmbeddedFeaturedSnapshotTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub

  setup do
    clear_config([:instance, :federating], true)
    :ok
  end

  defp actor_data(featured) do
    id = "https://embedded-featured.example/users/alice"

    user =
      insert(:user,
        local: false,
        ap_id: id,
        nickname: "alice@embedded-featured.example",
        pinned_objects: %{
          "https://embedded-featured.example/objects/old" => "2026-01-01T00:00:00"
        }
      )

    {:ok, _user} = User.set_cache(user)

    actor = %{
      "id" => id,
      "type" => "Person",
      "preferredUsername" => "alice",
      "inbox" => id <> "/inbox",
      "featured" => featured
    }

    Tesla.Mock.mock(fn
      %{url: ^id} ->
        %Tesla.Env{
          status: 200,
          headers: [{"content-type", "application/activity+json"}],
          body: Jason.encode!(actor)
        }

      %{url: url} ->
        refute String.contains?(url, "/featured"), "Actor parsing must not fetch collection pages"
        {:error, :not_found}
    end)

    assert {:ok, data} = ActivityPub.make_user_from_ap_id(id)
    data
  end

  test "inline partial pages defer pin replacement instead of dropping unseen pins" do
    collection = "https://embedded-featured.example/users/alice/featured"

    data =
      actor_data(%{
        "id" => collection,
        "type" => "OrderedCollectionPage",
        "orderedItems" => [collection <> "/post"],
        "next" => collection <> "?page=2"
      })

    assert data.featured_address == collection
    assert Map.keys(data.pinned_objects) == ["https://embedded-featured.example/objects/old"]
  end

  test "complete inline first pages preserve idless Create post references" do
    id = "https://embedded-featured.example/objects/post"

    data =
      actor_data(%{
        "type" => "OrderedCollection",
        "first" => %{
          "type" => "OrderedCollectionPage",
          "orderedItems" => [%{"type" => "Create", "object" => %{"id" => id}}]
        }
      })

    assert Map.keys(data.pinned_objects) == [id]
  end

  test "complete empty embedded collections explicitly clear pins" do
    assert %{pinned_objects: %{}} =
             actor_data(%{"type" => "OrderedCollection", "orderedItems" => []})
  end

  test "malformed embedded members do not authorize empty replacement" do
    data = actor_data(%{"type" => "OrderedCollection", "orderedItems" => [%{}]})
    assert Map.keys(data.pinned_objects) == ["https://embedded-featured.example/objects/old"]
  end
end

# end of embedded_featured_snapshot_test.exs
