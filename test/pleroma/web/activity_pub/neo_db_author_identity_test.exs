# Project: Unfathomably
# File: neo_db_author_identity_test.exs
# Purpose: Identify cached cultural activity authors without remote fetching.
# Responsibilities: Reviews, collection owners, alias ambiguity and unknown actors.
# This file does not contact external actors or publish federation traffic.

defmodule Pleroma.Web.ActivityPub.NeoDBAuthorIdentityTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NeoDBActivityDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  defp cultural_activity(user, extra \\ %{}) do
    catalog = "https://catalog.test/movie/arrival"

    object =
      insert(:note,
        user: user,
        data:
          Map.merge(
            %{
              "name" => "Arrival review",
              "attributedTo" => user.ap_id,
              "to" => [@public],
              "cc" => [],
              "tag" => [%{"type" => "Movie", "id" => catalog, "name" => "Arrival"}],
              "relatedWith" => [
                %{"type" => "Review", "withRegardTo" => catalog, "content" => "Worth watching"}
              ]
            },
            extra
          )
      )

    activity = insert(:note_activity, user: user, note: object, local: false)

    activity
    |> Ecto.Changeset.change(
      recipients: [@public],
      data: Map.merge(activity.data, %{"to" => [@public], "cc" => []})
    )
    |> Repo.update!()

    object
  end

  test "a cached reviewer exposes its handle separately from its display name" do
    user = insert(:user, local: false, name: "Reader", nickname: "reader@one.test")
    object = cultural_activity(user)

    assert [%{"actor_label" => "Reader", "actor_acct" => "reader@one.test", "actor_url" => url}] =
             NeoDBActivityDiscovery.search(%{})["items"]

    assert url == object.data["attributedTo"]
  end

  test "identical display names retain distinct cached actor identities" do
    for host <- ["one.test", "two.test"] do
      user = insert(:user, local: false, name: "Reader", nickname: "reader@#{host}")
      cultural_activity(user)
    end

    items = NeoDBActivityDiscovery.search(%{})["items"]
    assert Enum.map(items, & &1["actor_label"]) == ["Reader", "Reader"]

    assert Enum.sort(Enum.map(items, & &1["actor_acct"])) == [
             "reader@one.test",
             "reader@two.test"
           ]
  end

  test "a blank cached display name falls back to the account instead of the host" do
    user = insert(:user, local: false, name: "  ", nickname: "reader@one.test")
    cultural_activity(user)

    assert [%{"actor_label" => "reader@one.test", "actor_acct" => "reader@one.test"}] =
             NeoDBActivityDiscovery.search(%{})["items"]
  end

  test "collection ownership uses the collection actor rather than the delivering actor" do
    relay = insert(:user, local: false, nickname: "relay@one.test")
    owner = insert(:user, local: false, name: "Reader", nickname: "reader@two.test")

    cultural_activity(relay, %{
      "relatedWith" => [
        %{
          "type" => "Collection",
          "id" => "https://two.test/collection",
          "name" => "Films",
          "attributedTo" => owner.ap_id,
          "totalItems" => 3
        }
      ]
    })

    assert [%{"kind" => "neodb_collection", "actor_acct" => "reader@two.test"}] =
             NeoDBActivityDiscovery.search(%{})["items"]
  end

  test "an unknown embedded author does not acquire a guessed handle" do
    relay = insert(:user, local: false, nickname: "relay@one.test")

    cultural_activity(relay, %{
      "attributedTo" => %{
        "id" => "https://unknown.test/opaque",
        "name" => "Reader",
        "preferredUsername" => "misleading"
      }
    })

    assert [%{"actor_label" => "Reader", "actor_acct" => nil}] =
             NeoDBActivityDiscovery.search(%{})["items"]
  end
end

# end of neo_db_author_identity_test.exs
