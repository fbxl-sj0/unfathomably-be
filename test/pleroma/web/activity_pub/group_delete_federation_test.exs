# Unfathomably group federation
# ----------------------------
#
# File: group_delete_federation_test.exs
#
# Purpose:
#
#   Prove that deletes for local group-addressed content are forwarded by
#   the group actor for Threadiverse receivers.
#
# Responsibilities:
#
#   * build a public Delete activity with local group context
#   * run the group delete forwarding helper
#   * assert that the group actor creates the expected Announce
#   * exercise authorized and rejected deletes through the real object lifecycle
#
# This file intentionally does NOT contain:
#
#   * end-to-end remote Lemmy assertions
#   * browser or frontend smoke coverage
#

defmodule Pleroma.Web.ActivityPub.GroupDeleteFederationTest do
  use Pleroma.DataCase, async: true

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.CommonAPI

  require Pleroma.Constants

  test "announces local group-addressed deletes from the group actor" do
    actor = insert(:user)
    group = insert(:user, actor_type: "Group", local: true)

    {:ok, delete} =
      ActivityPub.insert(
        %{
          "id" => "https://local.example/activities/delete-group-comment",
          "type" => "Delete",
          "actor" => actor.ap_id,
          "object" => "https://local.example/objects/group-comment",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => [group.ap_id],
          "audience" => group.ap_id
        },
        true
      )

    assert :ok = Utils.maybe_handle_group_deletes(delete)

    assert %Activity{} = announce = announced_activity(delete)
    assert announce.data["type"] == "Announce"
    assert announce.data["actor"] == group.ap_id
    assert announce.data["object"] == delete.data["id"]
    assert announce.data["audience"] == [group.ap_id]
    assert announce.data["to"] == [Pleroma.Constants.as_public()]
    assert group.follower_address in announce.data["cc"]
  end

  test "object deletion undoes group relays before removing their announcements" do
    {actor, group, create, object, announce} = local_group_relay()

    assert {:ok, delete} = CommonAPI.delete(create.id, actor)
    assert %Activity{} = undo = group_undo_for(announce, group)
    assert undo.local
    assert undo.data["object"] == announce.data["id"]
    assert is_nil(Activity.get_by_ap_id(announce.data["id"]))
    assert %Object{data: %{"type" => "Tombstone"}} = Object.get_by_ap_id(object.data["id"])

    # A retry must not recreate the already retracted group relay.
    assert :ok = Utils.maybe_handle_group_deletes(delete)
    assert group_undo_for(announce, group).id == undo.id
  end

  test "an unauthorized delete does not undo a group relay" do
    {_actor, group, create, object, announce} = local_group_relay()
    outsider = insert(:user)

    assert {:error, _reason} = CommonAPI.delete(create.id, outsider)
    assert %Activity{} = Activity.get_by_ap_id(announce.data["id"])
    assert %Object{data: %{"type" => "Note"}} = Object.get_by_ap_id(object.data["id"])
    refute group_undo_for(announce, group)
  end

  defp local_group_relay do
    actor = insert(:user)
    group = insert(:user, actor_type: "Group", local: true)
    {:ok, create} = CommonAPI.post(actor, %{status: "A public post relayed by a local group"})
    object = Object.normalize(create, fetch: false)
    {:ok, data, _meta} = Builder.announce(group, object, public: true)
    {:ok, announce, _meta} = Pipeline.common_pipeline(data, local: true)

    {actor, group, create, object, announce}
  end

  defp group_undo_for(announce, group) do
    Repo.one(
      from(a in Activity,
        where:
          a.actor == ^group.ap_id and
            fragment("?->>'type' = 'Undo'", a.data) and
            fragment("?->>'object' = ?", a.data, ^announce.data["id"])
      )
    )
  end

  defp announced_activity(activity) do
    Repo.one(
      from(a in Activity,
        where:
          fragment("?->>'type' = 'Announce'", a.data) and
            fragment("?->>'object' = ?", a.data, ^activity.data["id"])
      )
    )
  end
end

# end of group_delete_federation_test.exs
