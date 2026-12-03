# Project: Unfathomably federation
# File: object_addressing_delivery_test.exs
# Purpose: Preserve object privacy while preparing addressed inbox delivery.
# Responsibilities: Legacy audience inheritance, collection ownership and Updates.
# Excludes: Live peer traffic and production content mutation.

defmodule Pleroma.Web.ActivityPub.ObjectAddressingDeliveryTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ObjectValidators.CreateGenericValidator
  alias Pleroma.Web.ActivityPub.RouteObjectDiscovery
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    actor =
      insert(:user,
        local: false,
        ap_id: "https://routes.example/users/author",
        follower_address: "https://routes.example/users/author/followers"
      )

    %{actor: actor, recipient: insert(:user)}
  end

  # Each recipient field can carry an explicit private audience. An addressed
  # local inbox or public transport envelope must not erase that decision.
  for field <- ~w[to cc bto bcc audience], type <- ~w[Create Update] do
    test "preserves explicit #{field} on #{type}", %{actor: actor, recipient: recipient} do
      object = Map.put(trail(actor), unquote(field), [recipient.ap_id])
      envelope = activity(unquote(type), actor, object)

      assert CreateGenericValidator.inherit_public_object_addressing(object, envelope) == object
    end
  end

  for type <- ~w[Create Update] do
    test "inherits an absent audience before #{type} delivery hints", %{
      actor: actor,
      recipient: recipient
    } do
      envelope = activity(unquote(type), actor, trail(actor))
      prepared = Utils.maybe_splice_recipient(recipient.ap_id, envelope)

      assert prepared["object"]["to"] == [@public]
      assert prepared["object"]["cc"] == [actor.follower_address]
      assert recipient.ap_id in prepared["cc"]
      refute recipient.ap_id in prepared["object"]["cc"]
    end
  end

  test "uses the signed Create audience before adding a delivery hint to a custom object", %{
    actor: actor,
    recipient: recipient
  } do
    object = %{
      "id" => "https://routes.example/objects/economic-event",
      "type" => "ValueFlows:EconomicEvent",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "summary" => "A native economic event"
    }

    envelope = activity("Create", actor, object, %{"to" => [@public, actor.ap_id]})
    prepared = Utils.maybe_splice_recipient(recipient.ap_id, envelope)

    assert prepared["object"]["to"] == envelope["to"]
    assert prepared["object"]["cc"] == envelope["cc"]
    assert recipient.ap_id in prepared["cc"]
    refute recipient.ap_id in prepared["object"]["cc"]

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(prepared)
    assert %Object{data: %{"to" => [@public, _actor]}} = Object.get_by_ap_id(object["id"])
  end

  test "does not inherit the public envelope for a custom object with explicit private recipients",
       %{
         actor: actor,
         recipient: recipient
       } do
    object = %{
      "id" => "https://routes.example/objects/private-economic-event",
      "type" => "ValueFlows:EconomicEvent",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "to" => [recipient.ap_id]
    }

    prepared =
      "Create"
      |> activity(actor, object)
      |> then(&Utils.maybe_splice_recipient(recipient.ap_id, &1))

    assert prepared["object"]["to"] == [recipient.ap_id]

    assert {:error, {:validate, {:error, {:custom_object, :addressing_mismatch}}}} =
             Transmogrifier.handle_incoming(prepared)

    refute Object.get_by_ap_id(object["id"])
  end

  test "inherits a producer audience from explicitly empty recipient lists", %{actor: actor} do
    object = Map.merge(trail(actor), %{"to" => [], "cc" => []})

    addressed =
      CreateGenericValidator.inherit_public_object_addressing(
        object,
        activity("Create", actor, object)
      )

    assert addressed["to"] == [@public]
    assert addressed["cc"] == [actor.follower_address]
  end

  test "inherits a Friendica-style group audience from the outer Create", %{recipient: recipient} do
    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://routes.example/groups/hiking",
        follower_address: "https://routes.example/groups/hiking/followers"
      )

    object =
      group
      |> trail()
      |> Map.drop(~w[to cc bto bcc audience])

    envelope =
      activity("Create", group, object, %{
        "to" => [@public],
        "audience" => [group.ap_id]
      })

    prepared = Utils.maybe_splice_recipient(recipient.ap_id, envelope)

    assert prepared["object"]["to"] == [@public]
    assert prepared["object"]["audience"] == [group.ap_id]
    refute recipient.ap_id in List.wrap(prepared["object"]["audience"])
  end

  test "does not make an audience-less private envelope public", %{
    actor: actor,
    recipient: recipient
  } do
    object = trail(actor)
    envelope = activity("Create", actor, object, %{"to" => [recipient.ap_id], "cc" => []})

    assert CreateGenericValidator.inherit_public_object_addressing(object, envelope) == object

    refute @public in List.wrap(
             Utils.maybe_splice_recipient(recipient.ap_id, envelope)["object"]["to"]
           )
  end

  test "does not promote an explicitly followers-only object", %{actor: actor} do
    object = Map.put(trail(actor), "cc", [actor.follower_address])

    assert CreateGenericValidator.inherit_public_object_addressing(
             object,
             activity("Create", actor, object)
           ) == object
  end

  for suffix <- ["followers", "members"] do
    test "rejects unrelated same-host #{suffix} as inherited recipients", %{actor: actor} do
      object = trail(actor)
      recipient = "https://routes.example/users/unrelated/" <> unquote(suffix)
      envelope = activity("Create", actor, object, %{"cc" => [recipient]})

      addressed = CreateGenericValidator.inherit_public_object_addressing(object, envelope)
      assert addressed["to"] == [@public]
      assert addressed["cc"] == []
    end

    test "accepts the producer's canonical #{suffix} collection", %{actor: actor} do
      object = trail(actor)
      collection = actor.ap_id <> "/" <> unquote(suffix)
      envelope = activity("Create", actor, object, %{"cc" => [collection]})

      assert CreateGenericValidator.inherit_public_object_addressing(object, envelope)["cc"] == [
               collection
             ]
    end
  end

  for collection <- [
        "https://routes.example/collections/opaque-token",
        "https://collections.example/author-followers"
      ] do
    test "accepts the actor-advertised #{collection}", %{actor: actor} do
      {:ok, actor} =
        actor
        |> Ecto.Changeset.change(follower_address: unquote(collection))
        |> Pleroma.User.update_and_set_cache()

      object = trail(actor)
      envelope = activity("Create", actor, object)

      assert CreateGenericValidator.inherit_public_object_addressing(object, envelope)["cc"] == [
               actor.follower_address
             ]
    end
  end

  test "recognizes embedded actor references for owned delivery collections", %{actor: actor} do
    object =
      trail(actor)
      |> Map.put("actor", %{"id" => actor.ap_id})
      |> Map.put("attributedTo", [%{"href" => actor.ap_id}])

    assert CreateGenericValidator.inherit_public_object_addressing(
             object,
             activity("Create", actor, object)
           )["cc"] == [actor.follower_address]
  end

  test "accepts an exact same-origin context collection", %{actor: actor} do
    context = "https://routes.example/groups/hiking"
    object = Map.put(trail(actor), "context", context)
    envelope = activity("Create", actor, object, %{"cc" => [context <> "/members"]})

    assert CreateGenericValidator.inherit_public_object_addressing(object, envelope)["cc"] == [
             context <> "/members"
           ]
  end

  test "does not trust a foreign context collection", %{actor: actor} do
    context = "https://foreign.example/groups/hiking"
    object = Map.put(trail(actor), "context", context)
    envelope = activity("Create", actor, object, %{"cc" => [context <> "/members"]})
    assert CreateGenericValidator.inherit_public_object_addressing(object, envelope)["cc"] == []
  end

  for public <- [@public, "Public", "as:Public"] do
    test "keeps public object #{public} recipients separate from inbox hints", %{
      actor: actor,
      recipient: recipient
    } do
      object =
        Map.merge(trail(actor), %{"to" => [unquote(public)], "cc" => [actor.follower_address]})

      envelope = activity("Create", actor, object)
      prepared = Utils.maybe_splice_recipient(recipient.ap_id, envelope)

      assert prepared["object"] == object
      assert recipient.ap_id in prepared["cc"]
    end
  end

  for cc <- ["https://private.example/users/reader", ["https://private.example/users/reader"]] do
    test "retains private object cc #{inspect(cc)} without copying public envelope cc", %{
      actor: actor,
      recipient: recipient
    } do
      object =
        Map.merge(trail(actor), %{
          "to" => [actor.follower_address],
          "cc" => unquote(Macro.escape(cc))
        })

      envelope = activity("Create", actor, object, %{"cc" => [@public]})
      prepared = Utils.maybe_splice_recipient(recipient.ap_id, envelope)

      assert prepared["object"]["to"] == object["to"]
      assert prepared["object"]["cc"] == [recipient.ap_id | List.wrap(object["cc"])]
      refute @public in prepared["object"]["cc"]
    end
  end

  test "prepares legacy audience even when the inbox is already addressed", %{
    actor: actor,
    recipient: recipient
  } do
    envelope =
      activity("Create", actor, trail(actor), %{"cc" => [actor.follower_address, recipient.ap_id]})

    prepared = Utils.maybe_splice_recipient(recipient.ap_id, envelope)
    assert prepared["cc"] == envelope["cc"]
    assert prepared["object"]["cc"] == [actor.follower_address]
    assert prepared["object"]["to"] == [@public]
  end

  test "does not interpret an actor profile Update as a status audience", %{
    actor: actor,
    recipient: recipient
  } do
    object = %{"id" => actor.ap_id, "type" => "Person", "name" => "Author"}
    prepared = Utils.maybe_splice_recipient(recipient.ap_id, activity("Update", actor, object))
    refute Map.has_key?(prepared["object"], "to")
    assert prepared["object"]["cc"] == [recipient.ap_id]
  end

  test "keeps an object URI intact while adding an inbox hint", %{
    actor: actor,
    recipient: recipient
  } do
    object_id = actor.ap_id <> "/posts/reference"
    prepared = Utils.maybe_splice_recipient(recipient.ap_id, activity("Like", actor, object_id))
    assert prepared["object"] == object_id
    assert recipient.ap_id in prepared["cc"]
  end

  test "discovers a public Trail received through real inbox preparation", %{
    actor: actor,
    recipient: recipient
  } do
    object = trail(actor)

    assert {:ok, %Activity{id: activity_id}} =
             activity("Create", actor, object)
             |> then(&Utils.maybe_splice_recipient(recipient.ap_id, &1))
             |> Transmogrifier.handle_incoming()

    assert [%{"id" => id}] = RouteObjectDiscovery.search(%{})["items"]
    assert id == activity_id
  end

  test "rejects a public envelope that contradicts a private Trail", %{
    actor: actor,
    recipient: recipient
  } do
    object = Map.merge(trail(actor), %{"to" => [recipient.ap_id], "cc" => []})

    assert {:error, _} =
             activity("Create", actor, object)
             |> then(&Utils.maybe_splice_recipient(recipient.ap_id, &1))
             |> Transmogrifier.handle_incoming()

    assert Object.get_by_ap_id(object["id"]) == nil
    assert RouteObjectDiscovery.search(%{})["items"] == []
  end

  test "stores a valid private Trail without exposing it in discovery", %{
    actor: actor,
    recipient: recipient
  } do
    object = Map.merge(trail(actor), %{"to" => [recipient.ap_id], "cc" => []})

    assert {:ok, %Activity{}} =
             activity("Create", actor, object, Map.take(object, ["to", "cc"]))
             |> then(&Utils.maybe_splice_recipient(recipient.ap_id, &1))
             |> Transmogrifier.handle_incoming()

    assert Object.get_by_ap_id(object["id"]).data["to"] == [recipient.ap_id]
    assert RouteObjectDiscovery.search(%{})["items"] == []
  end

  test "applies a standard Image Update through the incoming pipeline", %{actor: actor} do
    object = image(actor)
    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(activity("Create", actor, object))

    updated =
      object
      |> Map.put("content", "An updated photograph")
      |> Map.put("name", "Updated photograph")
      |> Map.put("updated", "2026-10-06T12:00:01Z")
      |> Map.put("url", [
        %{
          "type" => "Link",
          "href" => "https://routes.example/media/updated.jpg",
          "mediaType" => "image/jpeg"
        }
      ])

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(activity("Update", actor, updated))
    stored = Object.get_by_ap_id(object["id"])
    assert stored.data["content"] == updated["content"]
    assert stored.data["name"] == updated["name"]

    assert [%{"url" => [%{"href" => "https://routes.example/media/updated.jpg"}]}] =
             stored.data["attachment"]
  end

  test "rejects an Image Update signed by a different same-host actor", %{actor: actor} do
    object = image(actor)
    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(activity("Create", actor, object))

    stranger = insert(:user, local: false, ap_id: "https://routes.example/users/stranger")
    updated = Map.put(object, "content", "An unauthorized replacement")
    assert {:error, _} = Transmogrifier.handle_incoming(activity("Update", stranger, updated))
    assert Object.get_by_ap_id(object["id"]).data["content"] == object["content"]
  end

  defp trail(actor) do
    %{
      "id" => "https://routes.example/api/v1/trail/" <> Ecto.UUID.generate(),
      "type" => "Note",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "content" => "A hiking route",
      "name" => "A hiking route",
      "published" => "2026-10-06T12:00:00Z",
      "tag" => [%{"type" => "Note", "name" => "distance", "content" => "1250 m"}]
    }
  end

  defp image(actor) do
    %{
      "id" => "https://routes.example/images/" <> Ecto.UUID.generate(),
      "type" => "Image",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "content" => "A photograph",
      "name" => "A photograph",
      "published" => "2026-10-06T12:00:00Z",
      "to" => [@public],
      "cc" => [actor.follower_address],
      "url" => [
        %{
          "type" => "Link",
          "href" => "https://routes.example/media/original.jpg",
          "mediaType" => "image/jpeg"
        }
      ]
    }
  end

  defp activity(type, actor, object, recipients \\ %{"to" => [@public]}) do
    %{
      "id" => "https://routes.example/activities/" <> Ecto.UUID.generate(),
      "actor" => actor.ap_id,
      "type" => type,
      "object" => object,
      "to" => [@public],
      "cc" => [actor.follower_address]
    }
    |> Map.merge(recipients)
  end
end

# end of object_addressing_delivery_test.exs
