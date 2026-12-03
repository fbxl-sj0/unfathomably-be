# Unfathomably local group admission regressions
# File: local_group_creation_test.exs
# Purpose: Exercise the real constructor's limits, rollback and durable setup.
# This suite does not prove protocol wire publication or competing connections.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.LocalGroupCreationTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Ecto.Changeset
  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Keys
  alias Pleroma.Nostr.Community
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Workers.LocalGroupSetupWorker

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :max_owned_groups], 1)
    %{owner: insert(:user), title: "Quota #{Ecto.UUID.generate()}"}
  end

  test "capacity is checked before key allocation", %{owner: owner, title: title} do
    owned_group(owner)

    with_mock Keys, [:passthrough], generate_rsa_pem: fn -> {:ok, owner.keys} end do
      assert {:error, {:group_limit_reached, 1}} = create_group(owner, title)
      refute called(Keys.generate_rsa_pem())
    end

    refute group_named(title)
  end

  test "zero disables new creation without disabling existing ownership", context do
    group = owned_group(context.owner)
    clear_config([:instance, :max_owned_groups], 0)

    assert {:error, {:group_limit_reached, 0}} = create_group(context.owner, context.title)
    assert GroupMembership.owner?(group, context.owner)
    assert {:ok, _} = Repo.update(Changeset.change(group, is_active: false))
  end

  for value <- [-1, nil, "10", true] do
    test "invalid quota #{inspect(value)} does not allocate an actor", context do
      clear_config([:instance, :max_owned_groups], unquote(Macro.escape(value)))
      assert {:error, :invalid_group_limit} = create_group(context.owner, context.title)
      refute group_named(context.title)
    end
  end

  test "ownership belonging to another account does not consume capacity", context do
    owned_group(insert(:user))
    assert {:ok, group} = create_group(context.owner, context.title)
    assert GroupMembership.owner?(group, context.owner)
  end

  test "inactive owned groups do not consume capacity", context do
    group = owned_group(context.owner)
    Repo.update!(Changeset.change(group, is_active: false))
    assert {:ok, _group} = create_group(context.owner, context.title)
  end

  test "moderator membership does not consume ownership capacity", context do
    group = insert(:user, actor_type: "Group")

    membership =
      GroupMembership.changeset(%GroupMembership{}, %{
        group_id: group.id,
        account_id: context.owner.id,
        role: "moderator",
        state: "active"
      })

    Repo.insert!(membership)
    assert {:ok, _group} = create_group(context.owner, context.title)
  end

  test "ownership of a remote group does not consume local capacity", context do
    owned_group(context.owner, local: false)
    assert {:ok, _group} = create_group(context.owner, context.title)
  end

  test "successful creation stores an accepted follow and accurate initial counters", context do
    assert {:ok, group} = create_group(context.owner, context.title)

    assert %GroupMembership{role: "owner", state: "active"} =
             GroupMembership.get(group, context.owner)

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(context.owner, group)

    assert group.follower_count == 1
    assert Repo.get(User, context.owner.id).following_count == 1

    assert_enqueued(
      worker: LocalGroupSetupWorker,
      args: %{"op" => "setup_group", "group_id" => group.id, "owner_id" => context.owner.id}
    )
  end

  test "ownership failure rolls back the actor without caching it", context do
    test_pid = self()

    with_mock GroupMembership, [:passthrough],
      ensure_owner: fn group, _owner ->
        send(test_pid, {:attempted_group, group.id})
        {:error, :ownership_unavailable}
      end do
      assert {:error, :ownership_unavailable} = create_group(context.owner, context.title)
      assert_receive {:attempted_group, group_id}
      refute Repo.get(User, group_id)
      assert {:ok, nil} = Cachex.get(:user_cache, "id:#{group_id}")
      refute_enqueued(worker: LocalGroupSetupWorker, args: %{"group_id" => group_id})
    end
  end

  test "follow persistence failure rolls back actor and ownership", context do
    invalid =
      %FollowingRelationship{} |> Changeset.change() |> Changeset.add_error(:state, "unavailable")

    with_mock FollowingRelationship, [:passthrough], changeset: fn _row, _attrs -> invalid end do
      assert {:error, %Changeset{valid?: false}} = create_group(context.owner, context.title)
      refute group_named(context.title)
      assert Repo.aggregate(GroupMembership, :count, :id) == 0
      assert Repo.get(User, context.owner.id).following_count == 0
    end
  end

  test "setup enqueue failure rolls back actor, ownership, follow and counters", context do
    with_mock LocalGroupSetupWorker, [:passthrough],
      enqueue: fn "setup_group", _args -> {:error, :setup_queue_unavailable} end do
      assert {:error, :setup_queue_unavailable} = create_group(context.owner, context.title)
      refute group_named(context.title)
      assert Repo.aggregate(GroupMembership, :count, :id) == 0
      assert Repo.aggregate(FollowingRelationship, :count, :id) == 0
      assert Repo.get(User, context.owner.id).following_count == 0
    end
  end

  test "key construction executes while the admission transaction is held", context do
    test_pid = self()

    with_mock Keys, [:passthrough],
      generate_rsa_pem: fn ->
        send(test_pid, {:key_transaction, Repo.in_transaction?()})
        {:ok, context.owner.keys}
      end do
      assert {:ok, _group} = create_group(context.owner, context.title)
      assert_receive {:key_transaction, true}
    end
  end

  test "metadata is not attempted before the durable setup worker", context do
    with_mock Community, [:passthrough], publish_metadata: fn _group -> :ok end do
      assert {:ok, group} = create_group(context.owner, context.title)
      refute called(Community.publish_metadata(:_))

      assert :ok =
               perform_job(LocalGroupSetupWorker, %{
                 "op" => "setup_group",
                 "group_id" => group.id,
                 "owner_id" => context.owner.id
               })

      assert called(Community.publish_metadata(:_))
    end
  end

  test "a stale inactive owner is rejected before construction", context do
    Repo.update!(Changeset.change(context.owner, is_active: false))
    assert {:error, :forbidden} = create_group(context.owner, context.title)
    refute group_named(context.title)
  end

  test "remote accounts cannot allocate local groups", %{title: title} do
    owner = insert(:user, local: false)
    assert {:error, :forbidden} = create_group(owner, title)
    refute group_named(title)
  end

  test "a missing creator returns an ordinary error", context do
    Repo.delete!(context.owner)
    assert {:error, :owner_not_found} = create_group(context.owner, context.title)
    refute group_named(context.title)
  end

  defp create_group(owner, title) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      FederatedTarget.create_local_group(owner, %{"display_name" => title})
    end)
  end

  defp owned_group(owner, attrs \\ []) do
    group = insert(:user, Keyword.merge([actor_type: "Group"], attrs))
    assert {:ok, _} = GroupMembership.ensure_owner(group, owner)
    group
  end

  defp group_named(title) do
    Repo.one(from(group in User, where: group.actor_type == "Group" and group.name == ^title))
  end
end

# end of local_group_creation_test.exs
