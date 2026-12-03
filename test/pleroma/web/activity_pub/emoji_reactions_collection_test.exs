# Unfathomably ActivityPub
# ------------------------
#
# File: emoji_reactions_collection_test.exs
#
# Purpose:
#
#   Verify local FEP-c0e0 emoji reaction discovery.
#
# Responsibilities:
#
#   * advertise the collection from eligible local objects
#   * expose bounded EmojiReact collection pages
#   * retain the target object and reacting actor on each item
#   * enforce the target object's visibility before exposing reactions
#
# This file intentionally does not test the Mastodon reaction API.

defmodule Pleroma.Web.ActivityPub.EmojiReactionsCollectionTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils

  @fep_c0e0_emoji_reactions "https://w3id.org/fep/c0e0#emojiReactions"

  test "advertises and serves local emoji reactions", %{conn: conn} do
    clear_config([:instance, :federating], true)

    emoji = <<0x1F44D::utf8>>
    reaction_actor = insert(:user)

    activity =
      :note_activity
      |> insert()
      |> then(&Activity.get_by_id_with_object(&1.id))

    object = Object.normalize(activity, fetch: false)

    assert {:ok, object} =
             Utils.add_emoji_reaction_to_object(
               %Activity{data: %{"actor" => reaction_actor.ap_id, "content" => emoji}},
               object
             )

    prepared = Transmogrifier.prepare_object(object.data)
    collection_id = object.data["id"] <> "/emojiReactions"

    assert prepared["emojiReactions"] == collection_id

    assert Enum.any?(List.wrap(prepared["@context"]), fn context ->
             context == %{"emojiReactions" => @fep_c0e0_emoji_reactions}
           end)

    uuid = object.data["id"] |> URI.parse() |> Map.fetch!(:path) |> Path.basename()

    root =
      conn
      |> put_req_header("accept", "application/activity+json")
      |> get("/objects/#{uuid}/emojiReactions")
      |> json_response(200)

    assert root["type"] == "OrderedCollection"
    assert root["totalItems"] == 1

    page =
      conn
      |> put_req_header("accept", "application/activity+json")
      |> get(root["first"])
      |> json_response(200)

    assert %{
             "actor" => reaction_actor.ap_id,
             "content" => emoji,
             "object" => object.data["id"],
             "type" => "EmojiReact"
           } in page["orderedItems"]
  end

  test "does not expose follower-only emoji reactions to anonymous requests", %{conn: conn} do
    author = insert(:user)
    reaction_actor = insert(:user)
    emoji = <<0x1F44D::utf8>>

    note =
      insert(:note,
        user: author,
        data_attrs: %{"to" => [author.follower_address], "cc" => []}
      )

    activity = insert(:note_activity, user: author, note: note)
    object = Object.normalize(activity, fetch: false)

    assert {:ok, _object} =
             Utils.add_emoji_reaction_to_object(
               %Activity{data: %{"actor" => reaction_actor.ap_id, "content" => emoji}},
               object
             )

    uuid = object.data["id"] |> URI.parse() |> Map.fetch!(:path) |> Path.basename()

    conn =
      conn
      |> put_req_header("accept", "application/activity+json")
      |> get("/objects/#{uuid}/emojiReactions")

    assert conn.status == 404
  end
end

# end of emoji_reactions_collection_test.exs
