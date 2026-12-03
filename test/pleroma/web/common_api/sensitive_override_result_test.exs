# Unfathomably moderation: sensitive_override_result_test.exs
# Keep storage/deletion failures ordinary at the authenticated service boundary.
# Does not authenticate administrators, alter visibility on failure or use live data.
defmodule Pleroma.Web.CommonAPI.SensitiveOverrideResultTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI

  for reason <- [:object_deleted, :object_not_found] do
    test "a #{reason} moderation race does not raise or broaden visibility" do
      user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "private", visibility: "private"})
      before = Object.normalize(activity).data

      with_mock Object, [:passthrough],
        set_sensitive_override: fn _object, true -> {:error, unquote(reason)} end do
        assert {:error, unquote(reason)} =
                 CommonAPI.update_activity_scope(activity.id, %{
                   sensitive: true,
                   visibility: "public"
                 })
      end

      assert Map.take(Object.normalize(activity).data, ["to", "cc"]) ==
               Map.take(before, ["to", "cc"])
    end
  end

  test "storage changeset errors are returned unchanged" do
    activity = insert(:note_activity)

    error =
      activity
      |> Object.normalize()
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.add_error(:data, "rejected")

    with_mock Object, [:passthrough],
      set_sensitive_override: fn _object, true -> {:error, error} end do
      assert {:error, ^error} = CommonAPI.update_activity_scope(activity.id, %{sensitive: true})
    end
  end
end

# end of sensitive_override_result_test.exs
