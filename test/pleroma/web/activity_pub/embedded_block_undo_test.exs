# Project: Unfathomably ActivityPub regression coverage
# File: embedded_block_undo_test.exs
# Purpose: Preserve native Undo after state repair without manufacturing Block activities.
# Covers binding and personal-block scope, not HTTP authentication or transport.

defmodule Pleroma.Web.ActivityPub.EmbeddedBlockUndoTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.Transmogrifier

  defp undo(source, target) do
    id = "#{source.ap_id}#blocks/#{Ecto.UUID.generate()}"

    %{
      "id" => id <> "/undo",
      "type" => "Undo",
      "actor" => source.ap_id,
      "to" => [target.ap_id],
      "cc" => [],
      "object" => %{
        "id" => id,
        "type" => "Block",
        "actor" => source.ap_id,
        "object" => target.ap_id,
        "to" => [],
        "cc" => [target.ap_id]
      }
    }
  end

  setup do
    source = insert(:user, local: false, ap_id: "https://peer.example/users/blocker")
    target = insert(:user, local: true)
    {:ok, _} = User.block(source, target)
    {:ok, source: source, target: target, data: undo(source, target)}
  end

  test "native Undo clears a repaired block without creating its missing envelope", context do
    %{source: source, target: target, data: data} = context
    refute Activity.get_by_ap_id(data["object"]["id"])
    notifications = Repo.aggregate(Notification, :count)

    assert {:ok, %Activity{data: stored}} = Transmogrifier.handle_incoming(data)
    assert stored["type"] == "Undo"
    assert stored["object"] == data["object"]["id"]
    refute User.blocks?(source, target)
    refute Activity.get_by_ap_id(data["object"]["id"])
    refute Pleroma.Object.get_by_ap_id(data["object"]["id"])
    assert Repo.aggregate(Notification, :count) == notifications
  end

  test "embedded actor and target references retain their bound identities", context do
    %{source: source, target: target, data: data} = context

    data =
      data
      |> Map.put("actor", %{"id" => source.ap_id})
      |> put_in(["object", "actor"], %{"id" => source.ap_id})
      |> put_in(["object", "object"], %{"id" => target.ap_id})

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(data)
    refute User.blocks?(source, target)
  end

  test "an absent relationship can still receive an authoritative Undo", context do
    %{source: source, target: target, data: data} = context
    {:ok, _} = User.unblock(source, target)

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(data)
    refute User.blocks?(source, target)
    refute Activity.get_by_ap_id(data["object"]["id"])
  end

  for change <- [:outer_actor, :inner_actor, :block_origin, :undo_origin, :scoped, :missing_id] do
    test "rejects an uncached block Undo with #{change}", context do
      %{source: source, target: target, data: data} = context
      other = insert(:user, local: false, ap_id: "https://peer.example/users/other")

      invalid =
        case unquote(change) do
          :outer_actor -> Map.put(data, "actor", other.ap_id)
          :inner_actor -> put_in(data, ["object", "actor"], other.ap_id)
          :block_origin -> put_in(data, ["object", "id"], "https://foreign.example/blocks/1")
          :undo_origin -> Map.put(data, "id", "https://foreign.example/undos/1")
          :scoped -> put_in(data, ["object", "target"], target.ap_id)
          :missing_id -> update_in(data, ["object"], &Map.delete(&1, "id"))
        end

      Transmogrifier.handle_incoming(invalid)
      assert User.blocks?(source, target)
      refute Activity.get_by_ap_id(invalid["id"])
    end
  end

  test "a missing bare activity ID never authorizes an unblock", context do
    %{source: source, target: target, data: data} = context
    data = Map.put(data, "object", data["object"]["id"])
    assert {:ok, :ignored} = Transmogrifier.handle_incoming(data)
    assert User.blocks?(source, target)
  end

  test "local client metadata cannot grant remote missing-envelope authority", context do
    %{source: source, target: target, data: data} = context
    assert {:error, :invalid_embedded_block_undo} = ObjectValidator.validate(data, local: true)
    assert User.blocks?(source, target)
    refute Activity.get_by_ap_id(data["id"])
  end

  test "incoming local identities cannot use the missing-envelope fallback", %{target: target} do
    source = insert(:user, local: true)
    {:ok, _} = User.block(source, target)
    data = undo(source, target)
    Transmogrifier.handle_incoming(data)
    assert User.blocks?(source, target)
    refute Activity.get_by_ap_id(data["id"])
  end

  test "remote targets do not acquire local relationship authority", %{source: source} do
    target = insert(:user, local: false)
    {:ok, _} = User.block(source, target)
    data = undo(source, target)
    Transmogrifier.handle_incoming(data)
    assert User.blocks?(source, target)
    refute Activity.get_by_ap_id(data["id"])
  end

  test "inactive remote actors cannot use the missing-envelope fallback", %{target: target} do
    source = insert(:user, local: false, is_active: false)
    {:ok, _} = User.block(source, target)
    data = undo(source, target)
    Transmogrifier.handle_incoming(data)
    assert User.blocks?(source, target)
    refute Activity.get_by_ap_id(data["id"])
  end

  test "cached Block content remains authoritative over the inline target", context do
    %{source: source, target: target, data: data} = context
    other = insert(:user, local: true)
    {:ok, _} = User.block(source, other)
    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(data["object"])
    altered = put_in(data, ["object", "object"], other.ap_id)

    assert {:ok, %Activity{}} = Transmogrifier.handle_incoming(altered)
    refute User.blocks?(source, target)
    assert User.blocks?(source, other)
  end
end

# end of embedded_block_undo_test.exs
