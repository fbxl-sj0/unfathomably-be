# Unfathomably BE: local_mutation_authority_edges_test.exs
# Cover conflicting Update ownership and deactivation at the Lock boundary.
# Does not publish production content or redefine remote-origin compatibility.

defmodule Pleroma.Web.ActivityPub.LocalMutationAuthorityEdgesTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Utils

  import Mock
  import Pleroma.Factory

  @public "https://www.w3.org/ns/activitystreams#Public"

  test "a matching actor cannot mask a foreign attributed owner" do
    owner = insert(:user)
    other = insert(:user)
    refute validate(owner, %{"attributedTo" => other.ap_id}).valid?
  end

  test "a matching attribution cannot mask a foreign actor" do
    owner = insert(:user)
    other = insert(:user)
    refute validate(owner, %{"actor" => other.ap_id}).valid?
  end

  test "a mixed attribution list cannot insert another owner" do
    owner = insert(:user)
    other = insert(:user)
    refute validate(owner, %{"attributedTo" => [owner.ap_id, other.ap_id]}).valid?
  end

  test "malformed attribution cannot hide behind a matching actor" do
    owner = insert(:user)
    refute validate(owner, %{"attributedTo" => %{"id" => 42}}).valid?
  end

  test "an explicit null cannot remove the existing ownership attribution" do
    owner = insert(:user)
    refute validate(owner, %{"attributedTo" => nil}).valid?
  end

  test "multiple references to the same confirmed owner retain alias compatibility" do
    owner = insert(:user)
    alias_id = "https://alias.example/actors/" <> Ecto.UUID.generate()

    with_mock User, [:passthrough],
      get_cached_by_ap_id: fn id ->
        if id in [owner.ap_id, alias_id], do: owner, else: nil
      end do
      assert validate(owner, %{"attributedTo" => [owner.ap_id, %{"id" => alias_id}]}).valid?
    end
  end

  test "attribution-only updates can represent the same owner as a singleton list" do
    owner = insert(:user)
    data = update_message(owner, %{"attributedTo" => [owner.ap_id]})
    data = put_in(data["object"], Map.delete(data["object"], "actor"))
    assert UpdateValidator.cast_and_validate(data, local: true).valid?
  end

  test "a disabled local owner cannot create a new Lock" do
    owner = insert(:user, is_active: false)
    root = stored(owner)
    assert {:error, {:client_mutation_denied, :unauthorized_lock_actor}} = apply_lock(owner, root)
    refute Object.get_by_ap_id(root.data["id"]).data["commentsEnabled"] == false
  end

  test "a stale active owner cache cannot outlive database deactivation for Lock" do
    owner = insert(:user)
    root = stored(owner)
    assert User.get_cached_by_ap_id(owner.ap_id).is_active
    Repo.update!(Ecto.Changeset.change(owner, is_active: false))
    assert {:error, {:client_mutation_denied, :unauthorized_lock_actor}} = apply_lock(owner, root)
    refute Object.get_by_ap_id(root.data["id"]).data["commentsEnabled"] == false
  end

  test "disabled local group actors do not retain owner Lock authority" do
    group = insert(:user, actor_type: "Group", is_active: false)
    root = stored(group)
    assert {:error, {:client_mutation_denied, :unauthorized_lock_actor}} = apply_lock(group, root)
  end

  test "a disabled owner can still withdraw its existing Lock" do
    owner = insert(:user, is_active: false)
    root = stored(owner, %{"commentsEnabled" => false})
    saved = Repo.insert!(activity(owner, root))
    assert :ok = SideEffects.handle_undoing(saved)
    refute Repo.get(Activity, saved.id)
    assert Object.get_by_ap_id(root.data["id"]).data["commentsEnabled"] == true
  end

  test "the remote-only inactive same-origin compatibility path is unchanged" do
    author = insert(:user, local: false, ap_id: "https://origin.example/author")
    editor = insert(:user, local: false, is_active: false, ap_id: "https://origin.example/editor")
    root = stored(author)
    assert {:ok, _, _} = SideEffects.handle(activity(editor, root, false), local: false)
    assert Object.get_by_ap_id(root.data["id"]).data["commentsEnabled"] == false
  end

  defp stored(owner, changes \\ %{}) do
    data = %{
      "id" => Utils.generate_object_id(),
      "type" => "Note",
      "actor" => owner.ap_id,
      "attributedTo" => owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "content" => "Authority edge fixture"
    }

    Repo.insert!(%Object{data: Map.merge(data, changes)})
  end

  defp update_message(owner, changes) do
    object = stored(owner)

    %{
      "id" => Utils.generate_activity_id(),
      "type" => "Update",
      "actor" => owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => Map.merge(object.data, changes)
    }
  end

  defp validate(owner, changes),
    do: UpdateValidator.cast_and_validate(update_message(owner, changes), local: true)

  defp apply_lock(owner, root), do: SideEffects.handle(activity(owner, root), local: true)

  defp activity(owner, root, local \\ true) do
    %Activity{
      actor: owner.ap_id,
      local: local,
      recipients: [@public],
      data: %{
        "id" => Utils.generate_activity_id(),
        "type" => "Lock",
        "actor" => owner.ap_id,
        "object" => root.data["id"],
        "to" => [@public],
        "cc" => []
      }
    }
  end
end

# end of local_mutation_authority_edges_test.exs
