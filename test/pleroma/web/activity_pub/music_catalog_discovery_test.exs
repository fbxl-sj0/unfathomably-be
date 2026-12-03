# Project: Unfathomably
# File: music_catalog_discovery_test.exs
# Purpose: Keep received music-catalog discovery public.
# Responsibilities: Check both browse and search against delivery visibility.
# This file does not fetch remote music or publish ActivityPub objects.

defmodule Pleroma.Web.ActivityPub.MusicCatalogDiscoveryTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.MusicCatalogDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"

  test "a private Create does not expose a public-looking album" do
    user = insert(:user, local: false)

    object =
      insert(:note,
        user: user,
        data: %{
          "type" => "Album",
          "name" => "Hidden Melody",
          "musicbrainzId" => "fb4a7d29-48b5-4928-a8ff-e2af2eec1c6b",
          "to" => [@public],
          "cc" => []
        }
      )

    activity = insert(:note_activity, user: user, note: object, local: false)

    activity =
      activity
      |> Ecto.Changeset.change(
        recipients: [@public],
        data: Map.merge(activity.data, %{"to" => [@public], "cc" => []})
      )
      |> Repo.update!()

    assert [%{"activitypub_url" => id}] = MusicCatalogDiscovery.search(%{})["items"]
    assert id == object.data["id"]
    assert [_album] = MusicCatalogDiscovery.search(%{"q" => "Hidden"})["items"]

    activity
    |> Ecto.Changeset.change(
      recipients: [user.ap_id],
      data: Map.merge(activity.data, %{"to" => [user.ap_id], "cc" => []})
    )
    |> Repo.update!()

    assert MusicCatalogDiscovery.search(%{})["items"] == []
    assert MusicCatalogDiscovery.search(%{"q" => "Hidden"})["items"] == []
  end
end

# end of music_catalog_discovery_test.exs
