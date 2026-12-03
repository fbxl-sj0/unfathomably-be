# Unfathomably: conversation-container regression tests
#
# File: conversation_container_test.exs
#
# Exercise ownership, origin authentication, and group delivery with isolated
# test records. This file does not contact peers or publish production data.

defmodule Pleroma.Web.ActivityPub.ConversationContainerTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.ConversationContainer
  alias Pleroma.Web.ActivityPub.Transmogrifier

  require Pleroma.Constants

  setup do
    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://group.example/channel/forum",
        follower_address: "https://group.example/followers/forum"
      )

    author = insert(:user, local: false, ap_id: "https://author.example/channel/alice")
    target = "https://group.example/conversation/thread"

    note = %{
      "id" => "https://author.example/item/reply",
      "type" => "Note",
      "actor" => author.ap_id,
      "attributedTo" => author.ap_id,
      "content" => "The authentic content",
      "published" => "2026-09-09T08:52:27Z",
      "context" => target,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.follower_address]
    }

    create = %{
      "id" => "https://author.example/activity/reply",
      "type" => "Create",
      "actor" => author.ap_id,
      "object" => note,
      "to" => note["to"],
      "cc" => note["cc"],
      "published" => note["published"]
    }

    add = %{
      "id" => "https://group.example/activity/add-reply",
      "type" => "Add",
      "actor" => group.ap_id,
      "context" => target,
      "target" => %{"id" => target, "type" => "Collection", "attributedTo" => group.ap_id},
      "object" => create,
      "to" => note["to"],
      "cc" => note["cc"]
    }

    %{add: add, create: create, group: group, author: author}
  end

  test "recognizes owned public containers without treating them as pins", %{add: add} do
    assert {:ok, announce} = ConversationContainer.to_announce(add)
    assert announce["type"] == "Announce"
    assert announce["id"] == add["id"]
    refute Map.has_key?(announce, "target")
  end

  test "recognizes owned public Update containers without accepting other activities", %{add: add} do
    update = put_in(add, ["object", "type"], "Update")

    assert {:ok, announce} = ConversationContainer.to_announce(update)
    assert announce["type"] == "Announce"

    assert {:error, {:reject, :invalid_conversation_container}} =
             update
             |> put_in(["object", "type"], "Like")
             |> ConversationContainer.to_announce()
  end

  test "rejects ownership, origin, context and private-envelope mismatches", %{add: add} do
    invalid = [
      put_in(add, ["target", "attributedTo"], "https://attacker.example/user"),
      put_in(add, ["target", "id"], "https://attacker.example/conversation/thread"),
      Map.put(add, "id", "https://attacker.example/activity/add"),
      Map.put(add, "context", "https://group.example/other"),
      Map.put(add, "to", [])
    ]

    for activity <- invalid do
      assert {:error, {:reject, :invalid_conversation_container}} =
               ConversationContainer.to_announce(activity)
    end
  end

  test "fetches the author's canonical Create and preserves the group association", %{
    add: add,
    create: create,
    group: group
  } do
    forged = put_in(add, ["object", "object", "content"], "Forged by a forwarding server")

    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_object_from_id: fn id ->
        assert id == create["id"]
        {:ok, create}
      end do
      assert {:ok, activity} = Transmogrifier.handle_incoming(forged)
      object = Object.get_by_ap_id(create["object"]["id"])
      assert object.data["content"] == "The authentic content"
      assert activity.data["type"] == "Announce"
      assert activity.data["actor"] == group.ap_id
      assert activity.data["id"] == add["id"]
    end
  end

  test "does not ingest the forwarded payload when the origin cannot verify it", %{add: add} do
    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_object_from_id: fn _id -> {:error, :forbidden} end do
      assert {:error, :forbidden} = Transmogrifier.handle_incoming(add)
      refute Object.get_by_ap_id(add["object"]["object"]["id"])
    end
  end

  test "a Hubzilla-style Update container uses the authenticated inner activity", %{
    add: add,
    create: create,
    author: author
  } do
    # An Update changes a stored object; authenticating its origin must not
    # turn it into permission to create an otherwise unknown object.
    assert {:ok, _activity} = Transmogrifier.handle_incoming(create)

    note =
      create["object"]
      |> Map.put("content", "Updated at origin")
      |> Map.put("updated", "2026-09-24T18:24:07Z")

    update =
      create
      |> Map.put("id", "https://author.example/activity/update-reply")
      |> Map.put("type", "Update")
      |> Map.put("object", note)

    wrapped =
      add
      |> Map.put("id", "https://group.example/activity/add-update")
      |> Map.put("object", update)

    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_object_from_id: fn id ->
        assert id == update["id"]
        {:ok, update}
      end do
      assert {:ok, activity} = Transmogrifier.handle_incoming(wrapped)
      assert activity.data["type"] == "Update"
      assert activity.data["actor"] == update["actor"]
      assert activity.data["id"] == update["id"]
      assert_called(Fetcher.fetch_and_contain_remote_object_from_id(update["id"]))

      object = Object.get_by_ap_id(note["id"])
      assert object.data["content"] == "Updated at origin"
      assert object.data["context"] == add["context"]

      assert MapSet.new(object.data["cc"]) ==
               MapSet.new([author.follower_address | note["cc"]])
    end
  end

  test "a Hubzilla-style Update container accepts an already-delivered inner update", %{
    add: add,
    create: create
  } do
    update =
      create
      |> Map.put("id", "https://author.example/activity/already-updated")
      |> Map.put("type", "Update")

    wrapped =
      add
      |> Map.put("id", "https://group.example/activity/add-already-updated")
      |> Map.put("object", update)

    assert {:ok, _activity} = Transmogrifier.handle_incoming(create)
    assert {:ok, _activity} = Transmogrifier.handle_incoming(update)

    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_object_from_id: fn id ->
        assert id == update["id"]
        {:ok, update}
      end do
      assert {:ok, activity} = Transmogrifier.handle_incoming(wrapped)
      assert activity.data["type"] == "Update"
      assert %Object{} = Object.get_by_ap_id(update["object"]["id"])
    end
  end
end

# end of conversation_container_test.exs
