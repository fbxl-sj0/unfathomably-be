# Unfathomably BE
# ----------------
#
# File: audio_library_test.exs
#
# Purpose:
#   Cover local Funkwhale-compatible library ownership and actor rendering.
#
# Responsibilities:
#   - prove ordinary users can create and list named music libraries
#   - prove another user cannot select an owner's library for publication
#   - prove the ActivityPub actor advertises its owner and audio collection
#
# This file intentionally does not contact a stock Funkwhale server.

defmodule Pleroma.AudioLibraryTest do
  use Pleroma.DataCase, async: false

  require Pleroma.Constants

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.AudioLibrary
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.UserView

  test "creates an owned Library actor without exposing protocol input" do
    owner = insert(:user)

    assert {:ok, library} =
             AudioLibrary.create(owner, %{
               "name" => "Field Recordings",
               "description" => "Audio gathered outdoors."
             })

    assert library.actor_type == "Library"
    assert library.attributed_to_address == owner.ap_id
    refute String.contains?(library.nickname, ".")
    assert {:ok, _uuid} = Ecto.UUID.cast(library.nickname)
    assert library.outbox_address == library.ap_id <> "/library"
    assert [listed] = AudioLibrary.list_owned(owner)
    assert listed.id == library.id

    actor = UserView.render("user.json", %{user: library})
    assert actor["type"] == "Library"
    assert actor["audience"] == Pleroma.Constants.as_public()
    assert actor["attributedTo"] == owner.ap_id
    assert actor["first"] == library.ap_id <> "/library?page=true"
    assert actor["last"] == library.ap_id <> "/library?page=true"
    assert actor["totalItems"] == 0
    assert "https://funkwhale.audio/ns" in actor["@context"]

    page =
      UserView.render("audio_library_page.json", %{
        activities: [],
        iri: library.ap_id <> "/library",
        library: library,
        page_iri: library.ap_id <> "/library?page=true",
        pagination: %{},
        total_items: 0
      })

    assert page["type"] == "CollectionPage"
    assert page["id"] == library.ap_id <> "/library?page=true"
    assert page["attributedTo"] == owner.ap_id
    assert page["items"] == []
    refute Map.has_key?(page, "orderedItems")
    assert page["totalItems"] == 0
  end

  test "does not let another user publish into an owned library" do
    owner = insert(:user)
    other_user = insert(:user)
    assert {:ok, library} = AudioLibrary.create(owner, %{"name" => "Private Studio"})

    assert {:error, :forbidden} = AudioLibrary.get_owned(other_user, library.id)
    assert {:ok, selected} = AudioLibrary.get_owned(owner, library.id)
    assert selected.id == library.id
  end

  test "renders native audio as a complete stock Funkwhale upload" do
    owner = insert(:user)
    assert {:ok, library} = AudioLibrary.create(owner, %{"name" => "Published Studio"})

    attachment =
      insert(:attachment,
        user: owner,
        data: %{
          "bitrate" => 63_999,
          "duration" => "PT8S",
          "mediaType" => "audio/mpeg",
          "size" => 64_717,
          "type" => "Document",
          "url" => [
            %{
              "href" => Pleroma.Web.Endpoint.url() <> "/media/recording.mp3",
              "mediaType" => "audio/mpeg",
              "type" => "Link"
            }
          ]
        }
      )

    assert {:ok, activity} =
             NativeObject.create(owner, %{
               "content" => "A complete native recording.",
               "fields" => %{
                 "album" => "Smoke Album",
                 "artist" => "Smoke Artist",
                 "track_number" => "1"
               },
               "library_id" => library.id,
               "media_ids" => [to_string(attachment.id)],
               "template" => "audio",
               "title" => "Smoke Track",
               "visibility" => "public"
             })

    object = Object.normalize(activity, fetch: false)
    assert CustomObject.native_object?(object.data)
    assert object.data["bitrate"] == 63_999
    assert object.data["duration"] == "PT8S"
    assert object.data["size"] == 64_717
    assert object.data["track"]["type"] == "Track"
    assert object.data["track"]["album"]["type"] == "Album"
    assert [credit] = object.data["track"]["artist_credit"]
    assert credit["artist"]["type"] == "Artist"
    assert object.data["track"]["id"] == object.data["id"] <> "/music/track"
    assert object.data["track"]["album"]["id"] == object.data["id"] <> "/music/album"
    assert credit["id"] == object.data["id"] <> "/music/artist-credit"
    assert credit["artist"]["id"] == object.data["id"] <> "/music/artist"

    assert {:ok, %{"object" => outgoing}} = Transmogrifier.prepare_outgoing(activity.data)
    assert [%{"mediaType" => "audio/mpeg", "type" => "Link"}] = outgoing["url"]
    assert "https://funkwhale.audio/ns" in outgoing["@context"]

    page =
      UserView.render("audio_library_page.json", %{
        activities: [activity],
        iri: library.ap_id <> "/library",
        library: library,
        page_iri: library.ap_id <> "/library?page=true",
        pagination: %{},
        total_items: 0
      })

    assert page["totalItems"] == 1
    assert [item] = page["items"]
    assert "https://funkwhale.audio/ns" in item["@context"]
    assert item["library"] == library.ap_id
    assert item["track"]["album"]["artist_credit"] == [credit]
    refute Map.has_key?(page, "orderedItems")

    original_attachment = object.data["attachment"]

    assert {:ok, updated_activity} =
             NativeObject.update(owner, activity.id, %{
               "content" => "A revised native recording.",
               "fields" => %{
                 "album" => "Revised Album",
                 "artist" => "Revised Artist",
                 "track_number" => "2"
               },
               "template" => "audio",
               "title" => "Revised Track",
               "visibility" => "public"
             })

    updated_object = Object.normalize(updated_activity, fetch: false)
    assert updated_object.data["attachment"] == original_attachment
    assert updated_object.data["bitrate"] == 63_999
    assert updated_object.data["duration"] == "PT8S"
    assert updated_object.data["size"] == 64_717
    assert updated_object.data["library"] == library.ap_id
    assert updated_object.data["name"] == "Revised Track"
    assert updated_object.data["artist"] == "Revised Artist"
    assert updated_object.data["album"] == "Revised Album"
    assert updated_object.data["track"]["name"] == "Revised Track"
    assert updated_object.data["track"]["position"] == 2
    assert updated_object.data["track"]["id"] == object.data["id"] <> "/music/track"
    assert updated_object.data["track"]["album"]["id"] == object.data["id"] <> "/music/album"

    [updated_credit] = updated_object.data["track"]["artist_credit"]
    assert updated_credit["id"] == object.data["id"] <> "/music/artist-credit"
    assert updated_credit["artist"]["id"] == object.data["id"] <> "/music/artist"
    assert updated_credit["artist"]["name"] == "Revised Artist"
  end

  test "the owner authors an automatic response to a Library follow" do
    owner = insert(:user)
    follower = insert(:user, local: false)
    assert {:ok, library} = AudioLibrary.create(owner, %{"name" => "Followed Studio"})

    assert {:ok, follow_data, []} = Builder.follow(follower, library)
    assert {:ok, follow, _meta} = ActivityPub.persist(follow_data, local: false)
    assert {:ok, _follow, _meta} = SideEffects.handle(follow)

    assert {:ok, accept_data, []} = Builder.accept(owner, follow)
    assert %Activity{data: stored_accept} = Activity.get_by_ap_id(accept_data["id"])
    assert stored_accept["actor"] == owner.ap_id
    assert stored_accept["object"] == follow.data["id"]
  end
end

# end of audio_library_test.exs
