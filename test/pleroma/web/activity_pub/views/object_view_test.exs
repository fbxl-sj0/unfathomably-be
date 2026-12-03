# Project: Unfathomably ActivityPub representation tests
# File: object_view_test.exs
# Purpose: Verify object and collection wire representations.
# Owns rendering assertions, not collection authorization or transport.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectViewTest do
  use Pleroma.DataCase
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ObjectView
  alias Pleroma.Web.CommonAPI

  defp context_conn(path) do
    conn =
      Plug.Test.conn(:get, path)
      |> Plug.Conn.fetch_query_params()
      |> Plug.Conn.put_private(:phoenix_endpoint, Pleroma.Web.Endpoint)

    %{conn | params: conn.query_params}
  end

  describe "ordered thread contexts" do
    test "renders context roots with an ordered first page" do
      activity = insert(:note_activity)
      object = Object.normalize(activity, fetch: false)
      context = Pleroma.Web.Endpoint.url() <> "/contexts/thread"
      conn = context_conn("/contexts/thread")

      result =
        ObjectView.render("context.json", %{
          conn: conn,
          context: context,
          activities: [activity]
        })

      assert result["id"] == context
      assert result["type"] == "OrderedCollection"
      assert result["first"]["type"] == "OrderedCollectionPage"
      assert result["first"]["orderedItems"] == [object.data["id"]]
      assert result["first"]["items"] == result["first"]["orderedItems"]
    end

    test "preserves supplied keyset order and the legacy page items alias" do
      first = insert(:note_activity)
      second = insert(:note_activity)
      context = Pleroma.Web.Endpoint.url() <> "/contexts/thread"
      conn = context_conn("/contexts/thread/items?page=true")
      ids = Enum.map([second, first], &Object.normalize(&1, fetch: false).data["id"])

      result =
        ObjectView.render("context_items.json", %{
          conn: conn,
          context: context,
          activities: [second, first],
          page: true
        })

      assert result["type"] == "OrderedCollectionPage"
      assert result["partOf"] == context <> "/items"
      assert result["orderedItems"] == ids
      assert result["items"] == ids
    end

    test "renders the context items root as an ordered collection" do
      result =
        ObjectView.render("context_items.json", %{
          conn: context_conn("/contexts/thread/items"),
          context: Pleroma.Web.Endpoint.url() <> "/contexts/thread",
          activities: []
        })

      assert result["type"] == "OrderedCollection"
      assert result["first"]["orderedItems"] == []
      refute Map.has_key?(result["first"], "next")
    end
  end

  test "renders a note object" do
    note = insert(:note)

    result = ObjectView.render("object.json", %{object: note})

    assert result["id"] == note.data["id"]
    assert result["to"] == note.data["to"]
    assert result["content"] == note.data["content"]
    assert result["type"] == "Note"
    assert result["@context"]
  end

  test "renders refetched objects with actor and attributedTo for threadiverse compatibility" do
    note = insert(:note)

    object = %{
      note
      | data: note.data |> Map.delete("actor") |> Map.put("attributedTo", note.data["actor"])
    }

    result = ObjectView.render("object.json", %{object: object})

    assert result["actor"] == note.data["actor"]
    assert result["attributedTo"] == note.data["actor"]
  end

  test "renders a note activity" do
    note = insert(:note_activity)
    object = Object.normalize(note, fetch: false)

    result = ObjectView.render("object.json", %{object: note})

    assert result["id"] == note.data["id"]
    assert result["to"] == note.data["to"]
    assert result["object"]["type"] == "Note"
    assert result["object"]["content"] == object.data["content"]
    assert result["type"] == "Create"
    assert result["@context"]
  end

  describe "note activity's `replies` collection rendering" do
    setup do: clear_config([:activitypub, :note_replies_output_limit], 5)

    test "renders `replies` collection for a note activity" do
      user = insert(:user)
      activity = insert(:note_activity, user: user)

      {:ok, self_reply1} =
        CommonAPI.post(user, %{status: "self-reply 1", in_reply_to_status_id: activity.id})

      replies_uris = [self_reply1.object.data["id"]]
      result = ObjectView.render("object.json", %{object: refresh_record(activity)})

      assert %{
               "type" => "OrderedCollection",
               "totalItems" => 1,
               "first" => %{"type" => "OrderedCollectionPage", "orderedItems" => ^replies_uris}
             } = get_in(result, ["object", "replies"])
    end
  end

  test "renders a like activity" do
    note = insert(:note_activity)
    object = Object.normalize(note, fetch: false)
    user = insert(:user)

    {:ok, like_activity} = CommonAPI.favorite(user, note.id)

    result = ObjectView.render("object.json", %{object: like_activity})

    assert result["id"] == like_activity.data["id"]
    assert result["object"] == object.data["id"]
    assert result["type"] == "Like"
  end

  test "renders an announce activity" do
    note = insert(:note_activity)
    object = Object.normalize(note, fetch: false)
    user = insert(:user)

    {:ok, announce_activity} = CommonAPI.repeat(note.id, user)

    result = ObjectView.render("object.json", %{object: announce_activity})

    assert result["id"] == announce_activity.data["id"]
    assert result["object"] == object.data["id"]
    assert result["type"] == "Announce"
  end

  test "renders an undo announce activity" do
    note = insert(:note_activity)
    user = insert(:user)

    {:ok, announce} = CommonAPI.repeat(note.id, user)
    {:ok, undo} = CommonAPI.unrepeat(note.id, user)

    result = ObjectView.render("object.json", %{object: undo})

    assert result["id"] == undo.data["id"]
    assert result["object"] == announce.data["id"]
    assert result["type"] == "Undo"
  end
end

# end of object_view_test.exs
