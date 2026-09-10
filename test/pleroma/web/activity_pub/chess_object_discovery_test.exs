# Unfathomably received chess discovery tests
# --------------------------------------------
#
# File: chess_object_discovery_test.exs
#
# Purpose:
#   Protect the visibility boundary between public chess positions and direct
#   games that are only useful to their ActivityPub participants.
#
# Responsibilities:
#   - prove a directly addressed player can discover a received game
#   - prove unrelated and anonymous viewers cannot discover that game
#   - prove public games remain available without authentication
#
# This file intentionally does not test move submission, browser interaction,
# Castling's remote state, or WebSocket delivery. Those belong to the stock
# Castling workflow harness.

defmodule Pleroma.Web.ActivityPub.ChessObjectDiscoveryTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ChessObjectDiscovery
  alias Pleroma.Web.ActivityPub.NativeDiscovery

  @public "https://www.w3.org/ns/activitystreams#Public"
  @initial_fen "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

  test "direct games are visible only to addressed players" do
    player = insert(:user)
    opponent = insert(:user, local: false)
    outsider = insert(:user)

    insert_game(opponent, [player.ap_id, opponent.ap_id], "direct-game")

    result = ChessObjectDiscovery.search("", 10, 0, player)

    assert [%{object_url: object_url}] = result.items
    assert String.starts_with?(object_url, "https://castling.example/objects/")

    assert %{items: native_items} =
             NativeDiscovery.search(%{"family" => "game", "limit" => "10"}, player)

    assert Enum.any?(native_items, &(&1[:object_url] == object_url))

    assert %{items: [%{status_id: status_id}]} =
             NativeDiscovery.attach_local_status_ids(result, player)

    assert is_binary(status_id)
    assert [] = ChessObjectDiscovery.search("", 10, 0, outsider).items
    assert [] = ChessObjectDiscovery.search("", 10, 0).items
  end

  test "public games remain visible without a viewer" do
    opponent = insert(:user, local: false)

    insert_game(opponent, [@public, opponent.ap_id], "public-game")

    assert [_game] = ChessObjectDiscovery.search("", 10, 0).items
  end

  defp insert_game(author, recipients, suffix) do
    object_id = "https://castling.example/objects/#{suffix}"

    note =
      insert(:note,
        user: author,
        data: %{
          "id" => object_id,
          "type" => "Note",
          "actor" => author.ap_id,
          "attributedTo" => author.ap_id,
          "content" => "Game ready",
          "game" => "https://castling.example/games/#{suffix}",
          "fen" => @initial_fen,
          "to" => recipients,
          "cc" => []
        }
      )

    insert(:note_activity,
      user: author,
      note: note,
      local: false,
      recipients: recipients
    )
  end
end

# end of chess_object_discovery_test.exs
