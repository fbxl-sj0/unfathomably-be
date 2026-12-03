# Unfathomably durable group setup regressions
# File: local_group_setup_worker_test.exs
# Purpose: Check fresh authorization, retry results and intentional unfollow preservation.
# Publication is mocked; these cases do not prove Nostr relay delivery.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.LocalGroupSetupWorkerTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Ecto.Changeset
  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Nostr.Community
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.LocalGroupSetupWorker

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    owner = insert(:user)
    group = insert(:user, actor_type: "Group")
    assert {:ok, _} = GroupMembership.ensure_owner(group, owner)
    assert {:ok, _owner, _group} = User.follow(owner, group, :follow_accept)
    %{owner: owner, group: group}
  end

  test "refreshes committed counters and attempts metadata outside a transaction", context do
    with_mock Community, [:passthrough],
      publish_metadata: fn _group ->
        refute Repo.in_transaction?()
        :ok
      end do
      assert :ok = perform(context)
      assert Repo.get(User, context.group.id).follower_count == 1
    end
  end

  test "does not recreate an intentionally removed follow", context do
    relationship = FollowingRelationship.get(context.owner, context.group)
    Repo.delete!(relationship)

    with_mock Community, [:passthrough], publish_metadata: fn _group -> :ok end do
      assert :ok = perform(context)
      refute FollowingRelationship.get(context.owner, context.group)
      assert Repo.get(User, context.group.id).follower_count == 0
      assert Repo.get(User, context.owner.id).following_count == 0
    end
  end

  test "returns a publisher error for retry rather than acknowledging it", context do
    with_mock Community, [:passthrough],
      publish_metadata: fn _group -> {:error, :metadata_unavailable} end do
      assert {:error, :metadata_unavailable} = perform(context)
    end
  end

  test "cancels after ownership is revoked", context do
    Repo.delete!(GroupMembership.get(context.group, context.owner))

    with_mock Community, [:passthrough], publish_metadata: fn _group -> :ok end do
      assert {:cancel, :group_setup_no_longer_authorized} = perform(context)
      refute called(Community.publish_metadata(:_))
    end
  end

  test "cancels for a deactivated group", context do
    Repo.update!(Changeset.change(context.group, is_active: false))
    assert {:cancel, :group_setup_no_longer_authorized} = perform(context)
  end

  test "cancels for a deleted owner", context do
    Repo.delete!(context.owner)
    assert {:cancel, :group_setup_no_longer_authorized} = perform(context)
  end

  for args <- [
        %{},
        %{"op" => "wrong"},
        %{
          "op" => "setup_group",
          "group_id" => "",
          "owner_id" => 42
        }
      ] do
    test "malformed job #{inspect(args)} cancels without a lookup" do
      assert {:cancel, _reason} =
               LocalGroupSetupWorker.perform(%Oban.Job{args: unquote(Macro.escape(args))})
    end
  end

  defp perform(context) do
    LocalGroupSetupWorker.perform(%Oban.Job{
      args: %{
        "op" => "setup_group",
        "group_id" => context.group.id,
        "owner_id" => context.owner.id
      }
    })
  end
end

# end of local_group_setup_worker_test.exs
