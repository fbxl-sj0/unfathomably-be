# Unfathomably object moderation: local_sensitive_test.exs
# Verify exact-object overrides, stale writers and historical decision recovery.
# Does not modify live moderation or test remote actor authentication.
defmodule Pleroma.Object.LocalSensitiveTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.ModerationLog
  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.Repo
  alias Pleroma.Repo.Migrations.AddLocalSensitiveToObjects
  alias Pleroma.Web.ActivityPub.Transmogrifier

  unless Code.ensure_loaded?(AddLocalSensitiveToObjects) do
    Code.require_file(
      Path.expand(
        "../../../priv/repo/migrations/20261005080000_add_local_sensitive_to_objects.exs",
        __DIR__
      )
    )
  end

  test "local warning authority cannot be cast from remote parameters" do
    object = insert(:note)
    changeset = Object.change(object, %{data: object.data, local_sensitive: true})
    refute Map.has_key?(changeset.changes, :local_sensitive)
  end

  test "a stale prepared data update cannot clear a subsequently applied warning" do
    object = insert(:note)

    data =
      object.data |> Map.put("sensitive", false) |> Map.put("content", "stale prepared content")

    changeset = Object.change(object, %{data: data})
    assert {:ok, locked} = Object.set_sensitive_override(object, true)
    assert locked.local_sensitive
    assert {:ok, updated} = Object.update_and_set_cache(changeset)
    assert updated.local_sensitive
    assert updated.data["sensitive"]
  end

  test "release does not force future author warnings off" do
    object = insert(:note)
    assert {:ok, locked} = Object.set_sensitive_override(object, true)
    assert {:ok, released} = Object.set_sensitive_override(locked, false)
    assert is_nil(released.local_sensitive)
    refute released.data["sensitive"]

    assert {:ok, updated} =
             released
             |> Object.change(%{data: Map.put(released.data, "sensitive", true)})
             |> Object.update_and_set_cache()

    assert updated.data["sensitive"]
    assert is_nil(updated.local_sensitive)
  end

  test "an already deleted row returns an ordinary moderation error" do
    object = insert(:note)
    Repo.delete!(object)
    assert {:error, :object_not_found} = Object.set_sensitive_override(object, true)
  end

  test "the override does not leak into federated object data" do
    object = insert(:note)
    assert {:ok, locked} = Object.set_sensitive_override(object, true)
    outgoing = Transmogrifier.prepare_object(locked.data)
    assert outgoing["sensitive"]
    refute Map.has_key?(outgoing, "local_sensitive")
  end

  test "custom object edits retain the warning and their accepted content" do
    object = insert(:note)
    assert {:ok, locked} = Object.set_sensitive_override(object, true)

    incoming =
      locked.data
      |> Map.put("content", "updated custom content")
      |> Map.put("sensitive", false)
      |> Map.put(
        "updated",
        DateTime.utc_now() |> DateTime.add(1, :second) |> DateTime.to_iso8601()
      )

    assert {:ok, updated, true} = Updater.do_custom_update_and_invalidate_cache(locked, incoming)
    assert updated.data["content"] == "updated custom content"
    assert updated.data["sensitive"]
    assert updated.local_sensitive
  end

  test "historical exact-status warning is recovered without changing visibility" do
    activity = insert(:note_activity)
    object = Object.normalize(activity)
    before = Map.take(object.data, ["to", "cc"])
    historical_log(activity.id, "status", "true")
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    recovered = Repo.get!(Object, object.id)
    assert recovered.local_sensitive
    assert recovered.data["sensitive"]
    assert Map.take(recovered.data, ["to", "cc"]) == before
  end

  test "a latest clear prevents an old warning from being resurrected" do
    activity = insert(:note_activity)
    historical_log(activity.id, "status", true)
    historical_log(activity.id, "status", false)
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    assert is_nil(Repo.get!(Object, Object.normalize(activity).id).local_sensitive)
  end

  test "a user-shaped subject cannot warn a coincidentally matching status" do
    activity = insert(:note_activity)
    historical_log(activity.id, "user", true)
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    assert is_nil(Repo.get!(Object, Object.normalize(activity).id).local_sensitive)
  end

  test "a later clear through another Create envelope wins for the same object" do
    activity = insert(:note_activity)

    alias_activity =
      Repo.insert!(%Activity{
        data: Map.put(activity.data, "id", activity.data["id"] <> "/alias"),
        actor: activity.actor,
        recipients: activity.recipients,
        local: activity.local
      })

    historical_log(activity.id, "status", true)
    historical_log(alias_activity.id, "status", false)
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    assert is_nil(Repo.get!(Object, Object.normalize(activity).id).local_sensitive)
  end

  test "a visibility-only log does not discard an earlier explicit warning" do
    activity = insert(:note_activity)
    historical_log(activity.id, "status", true)
    historical_log(activity.id, "status", nil)
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    assert Repo.get!(Object, Object.normalize(activity).id).local_sensitive
  end

  test "historical decimal Activity IDs join their actual UUID storage" do
    original = insert(:note_activity)

    legacy =
      Repo.insert!(%Activity{
        id: "12345",
        data: Map.put(original.data, "id", original.data["id"] <> "/legacy"),
        actor: original.actor,
        recipients: original.recipients,
        local: original.local
      })

    historical_log(legacy.id, "status", true)
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    assert Repo.get!(Object, Object.normalize(original).id).local_sensitive
  end

  test "overflowing or malformed log IDs do not block a valid warning" do
    activity = insert(:note_activity)
    historical_log(activity.id, "status", true)
    historical_log("zzzzzzzzzzzzzzzzzzzzzz", "status", true)
    historical_log("invalid-ID-cannot-dump", "status", true)
    assert {:ok, _} = AddLocalSensitiveToObjects.backfill(Repo)
    assert Repo.get!(Object, Object.normalize(activity).id).local_sensitive
  end

  test "repeated recovery leaves no temporary mapping or duplicated decision" do
    activity = insert(:note_activity)
    historical_log(activity.id, "status", true)
    assert {:ok, %{num_rows: 1}} = AddLocalSensitiveToObjects.backfill(Repo)
    assert {:ok, %{num_rows: 0}} = AddLocalSensitiveToObjects.backfill(Repo)
    assert Repo.get!(Object, Object.normalize(activity).id).local_sensitive
  end

  defp historical_log(id, type, sensitive) do
    Repo.insert!(%ModerationLog{
      data: %{
        "action" => "status_update",
        "subject" => %{"type" => type, "id" => id},
        "sensitive" => sensitive,
        "visibility" => nil
      }
    })
  end
end

# end of local_sensitive_test.exs
