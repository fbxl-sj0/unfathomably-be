# Project: Unfathomably media retention
# File: media_reference_storage_policy_test.exs
# Purpose: Prove SQL references are independent of represented account locality.
# Responsibilities: Actual profile/resource rows and current dependency policy.
# This file does not authorize resource reads or make public URLs revocable.

defmodule Pleroma.MediaReferenceStoragePolicyTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.MediaReference
  alias Pleroma.Repo

  test "a local profile retains media through its actual avatar reference" do
    uri = media_uri()
    user = insert(:user, avatar: image(uri))
    assert MediaReference.referenced?([uri], [])
    Repo.delete!(user)
    refute MediaReference.referenced?([uri], [])
  end

  test "a represented remote profile retains locally owned media even with a local AP hostname" do
    uri = media_uri()

    user =
      insert(:user,
        local: false,
        ap_id: Pleroma.Web.Endpoint.url() <> "/users/bridge-#{Ecto.UUID.generate()}",
        avatar: image(uri)
      )

    assert user.local == false
    assert URI.parse(user.ap_id).host == URI.parse(Pleroma.Web.Endpoint.url()).host
    assert MediaReference.referenced?([uri], [])
    Repo.delete!(user)
    refute MediaReference.referenced?([uri], [])
  end

  test "current SQL avatar replacement releases the old reference from current rows" do
    old_uri = media_uri()
    new_uri = media_uri()
    user = insert(:user, local: false, avatar: image(old_uri))
    user |> Ecto.Changeset.change(avatar: image(new_uri)) |> Repo.update!()
    refute MediaReference.referenced?([old_uri], [])
    assert MediaReference.referenced?([new_uri], [])
  end

  test "making a referenced resource private does not destroy its media dependency" do
    uri = media_uri()
    actor = insert(:user)

    object =
      insert(:note,
        data: %{
          "id" => Pleroma.Web.ActivityPub.Utils.generate_object_id(),
          "type" => "Page",
          "actor" => actor.ap_id,
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "attachment" => [image(uri)]
        }
      )

    assert MediaReference.referenced?([uri], [])

    object
    |> Ecto.Changeset.change(data: Map.put(object.data, "to", [actor.ap_id]))
    |> Repo.update!()

    assert MediaReference.referenced?([uri], [])
    # This checks retention, not authorization or retroactive media URL revocation.
  end

  test "a tombstone alone does not retain an otherwise unused media reference" do
    uri = media_uri()
    object = insert(:note, data: %{"type" => "Page", "attachment" => [image(uri)]})
    assert MediaReference.referenced?([uri], [])
    object |> Ecto.Changeset.change(data: %{"type" => "Tombstone"}) |> Repo.update!()
    refute MediaReference.referenced?([uri], [])
  end

  defp media_uri, do: Pleroma.Web.Endpoint.url() <> "/media/fixture-#{Ecto.UUID.generate()}.jpg"
  defp image(uri), do: %{"type" => "Image", "url" => [%{"type" => "Link", "href" => uri}]}
end

# end of media_reference_storage_policy_test.exs
