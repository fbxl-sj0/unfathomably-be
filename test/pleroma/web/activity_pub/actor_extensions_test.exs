# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ActorExtensionsTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ActorExtensions

  setup do
    actor =
      "test/fixtures/manyfold-model-actor.json"
      |> File.read!()
      |> Jason.decode!()

    %{actor: actor}
  end

  test "preserves Manyfold vocabulary without retaining normalized identity fields", %{
    actor: actor
  } do
    extensions = ActorExtensions.extract(actor)

    assert extensions["f3di:concreteType"] == "3DModel"
    assert extensions["content"] == "Print at 0.2 mm layer height."
    assert extensions["spdx:license"]["spdx:licenseId"] == "MIT"
    assert [%{"type" => "Link"}] = extensions["attachment"]
    refute Map.has_key?(extensions, "id")
    assert extensions["publicKey"] == actor["publicKey"]
    normalized_key = %{"id" => actor["id"] <> "#normalized-key"}

    assert ActorExtensions.merge_into_actor(%{"publicKey" => normalized_key}, extensions)[
             "publicKey"
           ] == normalized_key

    refute Map.has_key?(extensions, "inbox")
  end

  test "preserves unrecognized ActivityPub actor references such as Mobilizon todos_url", %{
    actor: actor
  } do
    todos_url = "https://events.example/actors/example/todos"
    extensions = ActorExtensions.extract(Map.put(actor, "todos_url", todos_url))

    assert extensions["todos_url"] == todos_url

    assert ActorExtensions.merge_into_actor(%{"id" => actor["id"]}, extensions)["todos_url"] ==
             todos_url
  end

  test "does not retain identity statements outside the verified proof pipeline", %{
    actor: actor
  } do
    unverified_statement = %{
      "type" => "VerifiableIdentityStatement",
      "subject" => "did:key:z6Mkinvalid",
      "alsoKnownAs" => actor["id"]
    }

    actor =
      Map.update(
        actor,
        "attachment",
        [unverified_statement],
        &[unverified_statement | List.wrap(&1)]
      )

    extensions = ActorExtensions.extract(actor)

    refute Enum.any?(
             List.wrap(extensions["attachment"]),
             &(&1["type"] == "VerifiableIdentityStatement")
           )

    assert Enum.any?(List.wrap(extensions["attachment"]), &(&1["type"] == "Link"))
  end

  test "merges extension collections while normalized actor fields remain authoritative", %{
    actor: source_actor
  } do
    extensions = ActorExtensions.extract(source_actor)

    normalized = %{
      "@context" => "https://www.w3.org/ns/activitystreams",
      "id" => source_actor["id"],
      "type" => "Service",
      "name" => "Normalized name",
      "attachment" => [%{"type" => "PropertyValue", "name" => "Site", "value" => "Local"}]
    }

    merged = ActorExtensions.merge_into_actor(normalized, extensions)

    assert merged["name"] == "Normalized name"
    assert merged["f3di:concreteType"] == "3DModel"
    assert Enum.any?(merged["attachment"], &(&1["type"] == "PropertyValue"))
    assert Enum.any?(merged["attachment"], &(&1["type"] == "Link"))
    assert "https://www.w3.org/ns/activitystreams" in List.wrap(merged["@context"])
  end

  test "builds a bounded native presentation for the frontend", %{actor: actor} do
    presentation =
      actor
      |> ActorExtensions.extract()
      |> ActorExtensions.presentation(actor["id"])

    assert presentation.type == "3DModel"
    assert presentation.class == "resource"
    assert presentation.controls == ["open"]
    assert presentation.fields.license == "MIT"

    assert presentation.fields.attributed_to == [
             "https://manyfold.example/creators/example-maker"
           ]

    assert presentation.fields.collections == [
             "https://manyfold.example/collections/calibration"
           ]
  end

  test "preserves and presents Smithereen actor collections and query endpoint" do
    actor =
      "test/fixtures/tesla_mock/smithereen_user.json"
      |> File.read!()
      |> Jason.decode!()
      |> Map.put("wallComments", "https://friends.grishka.me/users/1/wallComments")
      |> Map.put("photoAlbums", "https://friends.grishka.me/users/1/albums")
      |> Map.put("privacySettings", %{
        "wallPosting" => %{"allowedTo" => ["https://www.w3.org/ns/activitystreams#Public"]},
        "commenting" => %{"allowedTo" => ["https://friends.grishka.me/users/1/friends"]}
      })

    extensions = ActorExtensions.extract(actor)
    presentation = ActorExtensions.presentation(extensions, actor["id"])

    assert get_in(extensions, ["endpoints", "collectionSimpleQuery"]) ==
             "https://friends.grishka.me/users/1/collectionQuery"

    assert presentation.type == "SmithereenActor"
    assert presentation.class == "actor"
    assert presentation.fields.platform == "smithereen"
    assert presentation.fields.family == "groups"
    assert presentation.fields.wall == ["https://friends.grishka.me/users/1/wall"]
    assert presentation.fields.photo_albums == ["https://friends.grishka.me/users/1/albums"]
    assert presentation.fields.wall_posting == "public"
    assert presentation.fields.commenting == "restricted"

    merged =
      ActorExtensions.merge_into_actor(%{"endpoints" => %{"sharedInbox" => "local"}}, extensions)

    assert merged["endpoints"]["sharedInbox"] == "local"

    assert merged["endpoints"]["collectionSimpleQuery"] ==
             "https://friends.grishka.me/users/1/collectionQuery"
  end

  test "rejects extension maps outside the configured JSON safety boundary" do
    clear_config([:activitypub, :custom_object_max_bytes], 64)

    refute ActorExtensions.valid?(%{"f3di:concreteType" => String.duplicate("x", 128)})
  end

  test "normalizes explicit unauthenticated web visibility preferences" do
    assert ActorExtensions.unauthenticated_web_visibility(%{}) == nil

    assert ActorExtensions.unauthenticated_web_visibility(%{
             "hidesToPublicFromUnauthedWeb" => true,
             "hidesCcPublicFromUnauthedWeb" => false
           }) == %{public: false, unlisted: true}

    assert ActorExtensions.unauthenticated_web_visibility(%{
             "hidesCcPublicFromUnauthedWeb" => true
           }) == %{public: true, unlisted: false}
  end
end

# end of test/pleroma/web/activity_pub/actor_extensions_test.exs
