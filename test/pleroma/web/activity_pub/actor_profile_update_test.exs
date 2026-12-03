# Unfathomably BE
#
# File: actor_profile_update_test.exs
# Purpose: Exercise specialized actor ownership and Update dispatch agreement.
# Responsibilities: Cover wire type arrays, mutation guards and owned Worlds content.
# This file intentionally does NOT publish activities or contact remote servers.

defmodule Pleroma.Web.ActivityPub.ActorProfileUpdateTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ActorProfile
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator
  alias Pleroma.Web.ActivityPub.SideEffects

  import Mock
  import Pleroma.Factory

  require Pleroma.Constants

  for type <- Pleroma.Constants.actor_types() do
    test "rejects a different #{type} actor even on the same host" do
      actor = insert(:user, local: false)
      object = profile(actor.ap_id <> "/another", actor.ap_id, unquote(type))

      assert %{valid?: false, errors: errors} =
               UpdateValidator.cast_and_validate(activity_data(object, actor.ap_id))

      assert {:object, {"Actor profile id must match the updating actor", []}} in errors
    end

    test "rejects a different #{type} actor concealed in a type array" do
      actor = insert(:user, local: false)
      object = profile(actor.ap_id <> "/another", actor.ap_id, ["Profile", unquote(type)])

      assert %{valid?: false} =
               UpdateValidator.cast_and_validate(activity_data(object, actor.ap_id))
    end

    test "accepts and persists the owner's #{type} profile in a type array" do
      actor = insert(:user, local: false)
      object = profile(actor.ap_id, actor.ap_id, ["Profile", unquote(type)])
      activity = %Activity{data: activity_data(object, actor.ap_id)}
      changeset = Ecto.Changeset.change(actor, name: "Updated array profile")

      assert %{valid?: true} = UpdateValidator.cast_and_validate(activity.data)

      assert {:ok, ^activity, _meta} =
               SideEffects.handle(activity, user_update_changeset: changeset)

      assert User.get_by_id(actor.id).name == "Updated array profile"
    end

    test "the #{type} persistence boundary rejects a foreign prepared changeset" do
      actor = insert(:user, local: false)
      victim = insert(:user, local: false)
      object = profile(victim.ap_id, actor.ap_id, unquote(type))
      activity = %Activity{data: activity_data(object, actor.ap_id)}
      changeset = Ecto.Changeset.change(victim, name: "Must not be saved")

      assert {:error, :invalid_actor_profile_update} =
               SideEffects.handle(activity, user_update_changeset: changeset)

      assert User.get_by_id(victim.id).name == victim.name
    end
  end

  for type <- ["Library", "Project", "Repository"] do
    test "retains ordinary owned #{type} content without actor transport fields" do
      actor = insert(:user, local: false)
      object = insert(:note, user: actor, data: %{"type" => unquote(type)})

      refute ActorProfile.profile?(object.data)

      assert %{valid?: true} =
               UpdateValidator.cast_and_validate(activity_data(object.data, actor.ap_id))
    end
  end

  test "normalizes a type array only for the user parser, not the stored activity" do
    actor = insert(:user, local: false)
    object = profile(actor.ap_id, actor.ap_id, ["Profile", "Person"])
    activity = %Activity{data: activity_data(object, actor.ap_id)}

    with_mock ActivityPub, [:passthrough],
      user_data_from_user_object: fn data ->
        assert data["type"] == "Person"
        {:ok, %{name: "Parsed array profile"}}
      end do
      assert {:ok, returned, []} = SideEffects.handle(activity, [])
      assert returned.data["object"]["type"] == ["Profile", "Person"]
      assert User.get_by_id(actor.id).name == "Parsed array profile"
    end
  end

  test "partial specialized profiles retain their persisted actor identity" do
    actor = insert(:user, local: false, actor_type: "Library")
    object = %{"id" => actor.ap_id, "type" => "Library", "name" => "Partial update"}
    assert ActorProfile.profile?(object)
    assert ActorProfile.owned_by?(object, actor.ap_id)
  end

  test "malformed identities cannot pass the mutation guard" do
    refute ActorProfile.owned_by?(%{"id" => nil}, nil)
    refute ActorProfile.owned_by?(%{"id" => "https://example.test/actor"}, nil)
  end

  defp profile(id, actor, type) do
    %{
      "id" => id,
      "type" => type,
      "actor" => actor,
      "attributedTo" => actor,
      "inbox" => actor <> "/inbox",
      "updated" => DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp activity_data(object, actor) do
    %{
      "id" => actor <> "/updates/profile",
      "type" => "Update",
      "actor" => actor,
      "object" => object,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }
  end
end

# end of actor_profile_update_test.exs
