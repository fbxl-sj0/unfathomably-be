# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: group_moderation_authority_test.exs
# Purpose: Qualify forwarded group Deletes independently of author deletion proof.
# Responsibilities: Moderator, origin, target-context and complete pipeline cases.
# This file does not accept deleted-looking content as an authority signal.

defmodule Pleroma.Web.ActivityPub.GroupModerationAuthorityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.GroupActivityVerifier
  alias Pleroma.Web.ActivityPub.GroupModerationAuthority
  alias Pleroma.Web.ActivityPub.Transmogrifier

  import Pleroma.Factory

  @group "https://group.example/c/testing"
  @actor "https://group.example/u/moderator"
  @moderators @group <> "/moderators"
  @activity "https://group.example/activities/delete/1"
  @announce "https://group.example/activities/announce/1"
  @public "https://www.w3.org/ns/activitystreams#Public"

  setup_all do: clear_config([:instance, :federating], true)

  test "reads exact moderator membership from the advertised group collection" do
    fixture()

    assert GroupModerationAuthority.moderator?(@group, @actor, fn
             @moderators -> {:ok, collection([@actor])}
           end)
  end

  test "rejects missing, malformed, excessive or redirected moderator collections" do
    fixture()

    for response <- [
          {:ok, collection([])},
          {:ok, collection(["https://group.example/u/other"])},
          {:ok, Map.put(collection([@actor]), "id", @moderators <> "/other")},
          {:ok, Map.put(collection([@actor]), "type", "OrderedCollectionPage")},
          {:ok, Map.put(collection([@actor]), "orderedItems", %{})},
          {:ok, collection(List.duplicate(@actor, 201))},
          {:error, :forbidden},
          {:error, :timeout}
        ] do
      refute GroupModerationAuthority.moderator?(@group, @actor, fn @moderators -> response end)
    end
  end

  test "does not follow a moderator collection outside the group's origin" do
    insert(:user, local: false, ap_id: @actor)

    for url <- [
          "https://other.example/moderators",
          "http://group.example/moderators",
          "https://group.example:8443/moderators",
          "https://user@group.example/moderators"
        ] do
      group =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://group.example/c/#{Ecto.UUID.generate()}",
          attributed_to_address: url
        )

      refute GroupModerationAuthority.moderator?(group.ap_id, @actor, fn _ ->
               flunk("an unrelated collection must not be fetched")
             end)
    end
  end

  test "accepts a group-approved moderator Delete even when the canonical Note is still live" do
    data = fixture()
    forwarded = Map.put(data.activity, "to", ["https://untrusted.example/u/recipient"])
    data = %{data | activity: forwarded}

    assert {:ok, canonical} = canonicalize(data, {:ok, collection([@actor])})

    assert canonical["id"] == @announce <> "#unfathomably-forwarded-delete"
    assert canonical["actor"] == @actor
    assert canonical["object"] == data.note.data["id"]
    assert canonical["to"] == [@public]
    assert canonical["cc"] == [@group]
  end

  test "moderation fallback is a separate opt-in and does not infer permission from text" do
    data = fixture()
    live = Map.put(data.live, "content", "<p>Deleted by author</p>")

    assert {:error, :not_found} =
             canonicalize(data, {:ok, collection([@actor])}, live,
               allow_same_origin_delete_object_fallback: true
             )

    assert {:error, :not_found} = canonicalize(data, {:ok, collection([])}, live)
  end

  test "requires exact fresh object identity, attribution and group audience" do
    data = fixture()

    for live <- [
          Map.put(data.live, "id", data.live["id"] <> "/other"),
          Map.put(data.live, "type", "Article"),
          Map.put(data.live, "attributedTo", "https://group.example/u/other"),
          Map.delete(data.live, "audience"),
          Map.put(data.live, "audience", "https://group.example/c/other")
        ] do
      assert {:error, :not_found} = canonicalize(data, {:ok, collection([@actor])}, live)
    end
  end

  test "a cc recipient alone does not establish cached moderation scope" do
    data = fixture()
    changed = Map.put(data.note.data, "audience", ["https://group.example/c/other"])
    data.note |> Ecto.Changeset.change(data: changed) |> Pleroma.Repo.update!()

    assert {:error, :not_found} = canonicalize(data, {:ok, collection([@actor])})
  end

  test "group moderation does not grant authority over catalogue objects" do
    data = fixture()
    changed = Map.put(data.note.data, "type", "Book")
    data.note |> Ecto.Changeset.change(data: changed) |> Pleroma.Repo.update!()

    assert {:error, :not_found} =
             canonicalize(data, {:ok, collection([@actor])}, Map.put(data.live, "type", "Book"))
  end

  test "normal incoming handling deletes a cached group Note with independently verified moderation" do
    data = fixture()
    mock_wire(data)

    assert {:ok, _activity} = Transmogrifier.handle_incoming(data.announce)
    assert Pleroma.Repo.get!(Object, data.note.id).data["type"] == "Tombstone"
  end

  test "a verified group moderator can remove another server's post from the group" do
    data = fixture("https://author.example/u/author")
    mock_wire(data)

    assert {:ok, _activity} = Transmogrifier.handle_incoming(data.announce)
    assert Pleroma.Repo.get!(Object, data.note.id).data["type"] == "Tombstone"
  end

  defp mock_wire(data) do
    object_id = data.note.data["id"]

    Tesla.Mock.mock(fn
      %{method: :get, url: @activity} ->
        %Tesla.Env{status: 404, body: ""}

      %{method: :get, url: @moderators} ->
        json_response(collection([@actor]))

      %{method: :get, url: ^object_id} ->
        json_response(data.live)

      _ ->
        {:error, :not_found}
    end)
  end

  defp fixture(owner_id \\ @actor) do
    author = insert(:user, local: false, ap_id: @actor)
    owner = if owner_id == @actor, do: author, else: insert(:user, local: false, ap_id: owner_id)

    insert(:user,
      local: false,
      actor_type: "Group",
      ap_id: @group,
      attributed_to_address: @moderators
    )

    note =
      insert(:note,
        user: owner,
        data: %{
          "id" => URI.merge(owner_id, "/comment/#{Ecto.UUID.generate()}") |> to_string(),
          "audience" => [@group],
          "cc" => [@group]
        }
      )

    insert(:note_activity,
      user: owner,
      note: note,
      local: false,
      data_attrs: %{"id" => "https://group.example/activities/create/#{Ecto.UUID.generate()}"}
    )

    activity = %{
      "id" => @activity,
      "type" => "Delete",
      "actor" => @actor,
      "object" => note.data["id"],
      "to" => [@public],
      "cc" => [@group],
      "audience" => @group
    }

    announce = %{
      "id" => @announce,
      "type" => "Announce",
      "actor" => @group,
      "object" => activity,
      "to" => [@public],
      "cc" => [@group <> "/followers"]
    }

    live = note.data |> Map.delete("actor") |> Map.put("attributedTo", owner.ap_id)
    %{activity: activity, announce: announce, note: note, live: live}
  end

  defp collection(items) do
    %{"id" => @moderators, "type" => "OrderedCollection", "orderedItems" => items}
  end

  defp canonicalize(data, moderator_response, live \\ nil, options \\ nil) do
    live = live || data.live
    object_id = data.note.data["id"]

    options =
      options ||
        [
          allow_same_origin_delete_object_fallback: true,
          allow_group_moderation_delete_fallback: true
        ]

    GroupActivityVerifier.canonicalize(
      data.announce,
      data.activity,
      fn
        @activity -> {:error, :not_found}
        @moderators -> moderator_response
        ^object_id -> {:ok, live}
      end,
      options
    )
  end

  defp json_response(data) do
    %Tesla.Env{
      status: 200,
      headers: [{"content-type", "application/activity+json"}],
      body: Jason.encode!(data)
    }
  end
end

# end of group_moderation_authority_test.exs
