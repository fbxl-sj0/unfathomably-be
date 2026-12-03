# Unfathomably BE
#
# File: update_actor_identity_test.exs
# Purpose: Exercise exact actor-profile identity for incoming Updates.
# Responsibilities: Cover unknown same-host identities without breaking owned content.
# This file intentionally does NOT contain Update persistence or production federation.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.UpdateActorIdentityTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator

  import Pleroma.Factory

  require Pleroma.Constants

  for type <- ["Application", "Group", "Organization", "Person", "Service"] do
    test "rejects a same-host #{type} profile with a different identity" do
      actor = insert(:user, local: false)
      object = profile(actor.ap_id <> "/another-actor", actor.ap_id, unquote(type))

      assert %{valid?: false, errors: errors} =
               UpdateValidator.cast_and_validate(update_activity(object, actor.ap_id))

      assert {:object, {"Actor profile id must match the updating actor", []}} in errors
    end

    test "accepts the actor's own #{type} profile" do
      actor = insert(:user, local: false)
      object = profile(actor.ap_id, actor.ap_id, unquote(type))

      assert %{valid?: true} =
               UpdateValidator.cast_and_validate(update_activity(object, actor.ap_id))
    end
  end

  test "a type array cannot conceal another actor's profile identity" do
    actor = insert(:user, local: false)
    object = profile(actor.ap_id <> "/another-actor", actor.ap_id, ["Profile", "Person"])

    assert %{valid?: false, errors: errors} =
             UpdateValidator.cast_and_validate(update_activity(object, actor.ap_id))

    assert {:object, {"Actor profile id must match the updating actor", []}} in errors
  end

  test "a type array still permits the actor's own identity" do
    actor = insert(:user, local: false)
    object = profile(actor.ap_id, actor.ap_id, ["Profile", "Person"])

    assert %{valid?: true} =
             UpdateValidator.cast_and_validate(update_activity(object, actor.ap_id))
  end

  test "a remote actor update rejects an inbox hosted by another domain" do
    actor = insert(:user, local: false)

    object =
      profile(actor.ap_id, actor.ap_id, "Person")
      |> Map.put("inbox", "https://attacker.example/inbox")

    assert {:error, {:actor_endpoint_host_mismatch, "inbox"}} =
             ObjectValidator.validate(update_activity(object, actor.ap_id), local: false)

    assert {:error, {:actor_endpoint_host_mismatch, "inbox"}} =
             ActivityPub.user_data_from_user_object(object)
  end

  for type <- ["Note", "Article", "Event"] do
    test "retains stored ownership for #{type} content" do
      actor = insert(:user, local: false)
      object = insert(:note, user: actor, data: %{"type" => unquote(type)})

      assert %{valid?: true} =
               UpdateValidator.cast_and_validate(update_activity(object.data, actor.ap_id))
    end
  end

  test "a standard profile requires an identifiable object" do
    actor = insert(:user, local: false)
    object = profile(actor.ap_id, actor.ap_id, "Person") |> Map.delete("id")

    assert %{valid?: false, errors: errors} =
             UpdateValidator.cast_and_validate(update_activity(object, actor.ap_id))

    assert {:object, {"Actor profile id must match the updating actor", []}} in errors
  end

  test "a missing object remains an ordinary validation failure" do
    actor = insert(:user, local: false)
    assert %{valid?: false} = UpdateValidator.cast_and_validate(update_activity(nil, actor.ap_id))
  end

  defp profile(id, actor, type) do
    %{
      "id" => id,
      "type" => type,
      "actor" => actor,
      "attributedTo" => actor,
      "updated" => DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp update_activity(object, actor) do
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

# end of update_actor_identity_test.exs
