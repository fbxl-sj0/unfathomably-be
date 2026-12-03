# Project: Unfathomably backend
# File: test/pleroma/web/activity_pub/object_validators/delete_privilege_test.exs
# Purpose: Verify distinct account and message deletion capabilities.
# Responsibilities: Exercise owner, moderator and remote-actor boundaries.
# This file does not perform production moderation or contact remote peers.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.DeletePrivilegeTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.ObjectValidators.DeleteValidator
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  test "account deletion privilege authorizes removing another account" do
    clear_config([:instance, :admin_privileges], [:users_delete])
    admin = insert(:user, is_admin: true)
    target = insert(:user)

    assert validate_delete(admin, target.ap_id).valid?
  end

  test "message deletion privilege does not authorize removing another account" do
    clear_config([:instance, :admin_privileges], [:messages_delete])
    admin = insert(:user, is_admin: true)
    target = insert(:user)

    refute validate_delete(admin, target.ap_id).valid?
  end

  test "account deletion privilege does not authorize removing another author's post" do
    clear_config([:instance, :admin_privileges], [:users_delete])
    admin = insert(:user, is_admin: true)
    author = insert(:user)
    {:ok, activity} = CommonAPI.post(author, %{status: "separate message authority"})

    refute validate_delete(admin, activity.data["object"]).valid?
  end

  test "message deletion privilege still authorizes removing another author's post" do
    clear_config([:instance, :admin_privileges], [:messages_delete])
    admin = insert(:user, is_admin: true)
    author = insert(:user)
    {:ok, activity} = CommonAPI.post(author, %{status: "message moderation"})

    assert validate_delete(admin, activity.data["object"]).valid?
  end

  test "an account owner can delete itself without moderator privileges" do
    clear_config([:instance, :admin_privileges], [])
    user = insert(:user)

    assert validate_delete(user, user.ap_id).valid?
  end

  test "remote admin flags do not grant authority over another account" do
    clear_config([:instance, :admin_privileges], [:users_delete, :messages_delete])

    actor =
      insert(:user,
        local: false,
        is_admin: true,
        ap_id: "https://remote-authority.example/users/admin"
      )

    target =
      insert(:user,
        local: false,
        ap_id: "https://remote-authority.example/users/target"
      )

    refute validate_delete(actor, target.ap_id).valid?
  end

  defp validate_delete(actor, object_id) do
    {:ok, data, _} = Builder.delete(actor, object_id)

    data
    |> Map.put_new("cc", [])
    |> DeleteValidator.cast_and_validate()
  end
end

# end of test/pleroma/web/activity_pub/object_validators/delete_privilege_test.exs
