# Unfathomably BE
# File: native_model_actor_delete_test.exs
# Purpose: Verify federated deletion of local native Group actors.
# Responsibilities: Check actor Delete persistence and reject non-Group actors.
# This file intentionally does not test owner authorization or HTTP routing.

defmodule Pleroma.Web.ActivityPub.NativeModelActorDeleteTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NativeModelActor

  describe "delete_local_group_actor/1" do
    test "publishes a Delete activity for the Group actor" do
      group = insert(:user, actor_type: "Group")

      assert :ok = NativeModelActor.delete_local_group_actor(group)

      assert %Activity{data: data} =
               Repo.all(Activity)
               |> Enum.find(fn activity ->
                 activity.data["type"] == "Delete" and
                   activity.data["object"] == group.ap_id
               end)

      assert data["actor"] == group.ap_id
    end

    test "preserves the Group when its Delete cannot be queued" do
      group = insert(:user, actor_type: "Group")
      clear_config([:instance, :federating], true)

      with_mock Pleroma.Web.Federator, [:passthrough],
        publish: fn _activity -> {:error, :queue_unavailable} end do
        assert {:error, _reason} = NativeModelActor.delete_local_group_actor(group)
      end

      assert Repo.get!(Pleroma.User, group.id).is_active
      assert Pleroma.User.get_cached_by_ap_id(group.ap_id).is_active

      refute Enum.any?(Repo.all(Activity), fn activity ->
               activity.data["type"] == "Delete" and activity.data["object"] == group.ap_id
             end)
    end

    test "does not publish Deletes for non-Group actors" do
      person = insert(:user)

      assert {:error, :not_a_local_group} =
               NativeModelActor.delete_local_group_actor(person)

      refute Enum.any?(Repo.all(Activity), &(&1.data["type"] == "Delete"))
    end
  end
end

# end of native_model_actor_delete_test.exs
