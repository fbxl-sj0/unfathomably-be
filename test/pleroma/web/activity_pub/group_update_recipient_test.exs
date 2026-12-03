# Pleroma: A lightweight social networking server
# Copyright (C) 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
# File: group_update_recipient_test.exs
# Purpose: Keep direct author edits routable to followers of a saved group.
# Responsibilities: Cached identity, public visibility and accepted following.
# Does not authenticate signatures, fetch remote objects or change production.

defmodule Pleroma.Web.ActivityPub.GroupUpdateRecipientTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.Constants
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  setup do
    recipient = insert(:user)
    sender = insert(:user, local: false)
    group = insert(:user, local: false, actor_type: "Group")
    assert {:ok, _, _} = FollowingRelationship.follow(recipient, group, :follow_accept)
    object = cached_object(sender, group)

    {:ok,
     recipient: recipient,
     sender: sender,
     group: group,
     object: object,
     params: update_document(sender, group, object)}
  end

  test "routes a public author Update through the saved followed group", context do
    refute User.following?(context.recipient, context.sender)
    assert Utils.recipient_in_message(context.recipient, context.sender, context.params)
  end

  test "accepts scalar and embedded saved group identifiers", context do
    for audience <- [context.group.ap_id, %{"id" => context.group.ap_id}] do
      object = cached_object(context.sender, context.group, %{"audience" => audience})

      assert Utils.recipient_in_message(
               context.recipient,
               context.sender,
               update_document(context.sender, context.group, object)
             )
    end
  end

  test "accepts a compact reference only when its object is cached", context do
    params = Map.put(context.params, "object", context.object.data["id"])
    assert Utils.recipient_in_message(context.recipient, context.sender, params)

    params = Map.put(params, "object", context.sender.ap_id <> "/objects/missing")
    refute Utils.recipient_in_message(context.recipient, context.sender, params)
  end

  test "does not route another actor's Update through the followed group", context do
    other = insert(:user, local: false)
    params = Map.put(context.params, "actor", other.ap_id)
    refute Utils.recipient_in_message(context.recipient, other, params)
  end

  test "does not use an incoming audience to invent a saved group relationship", context do
    object = cached_object(context.sender, context.group, %{"audience" => nil})
    params = update_document(context.sender, context.group, object)
    refute Utils.recipient_in_message(context.recipient, context.sender, params)
  end

  test "does not route an Update of a private cached object", context do
    object = cached_object(context.sender, context.group, %{"to" => [context.group.ap_id]})
    params = update_document(context.sender, context.group, object)
    refute Utils.recipient_in_message(context.recipient, context.sender, params)
  end

  test "does not route a private Update using the old public audience", context do
    params = Map.put(context.params, "to", [context.group.ap_id])
    refute Utils.recipient_in_message(context.recipient, context.sender, params)
  end

  test "requires an accepted rather than pending group subscription", context do
    pending = insert(:user)
    assert {:ok, _, _} = FollowingRelationship.follow(pending, context.group, :follow_pending)
    refute Utils.recipient_in_message(pending, context.sender, context.params)
  end

  test "does not treat a followed Person audience as a group", context do
    person = insert(:user, local: false)
    assert {:ok, _, _} = FollowingRelationship.follow(context.recipient, person, :follow_accept)
    object = cached_object(context.sender, context.group, %{"audience" => person.ap_id})
    params = update_document(context.sender, context.group, object)
    refute Utils.recipient_in_message(context.recipient, context.sender, params)
  end

  test "stops routing group Updates after the recipient unfollows", context do
    assert {:ok, _, _} =
             FollowingRelationship.update(context.recipient, context.group, :follow_reject)

    refute Utils.recipient_in_message(context.recipient, context.sender, context.params)
  end

  test "does not extend the cached Update rule to new Creates", context do
    params = Map.put(context.params, "type", "Create")
    refute Utils.recipient_in_message(context.recipient, context.sender, params)
  end

  defp cached_object(sender, group, fields \\ %{}) do
    data = %{
      "id" => sender.ap_id <> "/objects/" <> Ecto.UUID.generate(),
      "type" => "Note",
      "actor" => sender.ap_id,
      "attributedTo" => sender.ap_id,
      "audience" => [group.ap_id],
      "to" => [Constants.as_public(), group.ap_id],
      "cc" => [],
      "content" => "A cached public group post"
    }

    Repo.insert!(%Object{data: Map.merge(data, fields)})
  end

  defp update_document(sender, group, object) do
    %{
      "type" => "Update",
      "actor" => sender.ap_id,
      "audience" => group.ap_id,
      "to" => [Constants.as_public(), group.ap_id],
      "cc" => [],
      "object" => object.data
    }
  end
end

# end of group_update_recipient_test.exs
