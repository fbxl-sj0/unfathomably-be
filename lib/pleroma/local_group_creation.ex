# Unfathomably local group creation
# File: local_group_creation.ex
# Purpose: Admit and atomically persist a local group and its creator relationship.
# Responsibilities: Per-owner quota locking, membership, follow, counters and setup handoff.
# This module does not publish protocols or populate caches before commit.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.LocalGroupCreation do
  import Ecto.Changeset, only: [change: 2]
  import Ecto.Query

  alias Pleroma.Config
  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.LocalGroupSetupWorker

  # An actor owns keys and protocol collections. This allows generous use of
  # the Worlds workflows while bounding allocation by a single local account.
  @default_max_owned_groups 100

  def create(%User{id: owner_id}, creation) when is_function(creation, 0) do
    Repo.transaction(fn -> create_locked(owner_id, creation) end)
  end

  defp create_locked(owner_id, creation) do
    with {:ok, limit} <- configured_limit(),
         {:ok, owner} <- lock_owner(owner_id),
         :ok <- check_capacity(owner, limit),
         {:ok, %User{local: true, actor_type: "Group", is_active: true} = group} <- creation.(),
         {:ok, %GroupMembership{}} <- GroupMembership.ensure_owner(group, owner),
         {:ok, %FollowingRelationship{}} <- persist_follow(owner, group),
         {:ok, group} <- update_group_counter(group),
         {:ok, _owner} <- update_owner_counter(owner),
         {:ok, _job} <- enqueue_setup(group, owner) do
      group
    else
      {:error, reason} -> Repo.rollback(reason)
      _ -> Repo.rollback(:invalid_group_creation)
    end
  end

  defp configured_limit do
    case Config.get([:instance, :max_owned_groups], @default_max_owned_groups) do
      limit when is_integer(limit) and limit >= 0 -> {:ok, limit}
      _ -> {:error, :invalid_group_limit}
    end
  end

  defp lock_owner(owner_id) do
    # Every creation path holds this row until the actor, ownership and setup
    # job commit. A second connection must recheck capacity after waiting.
    case Repo.one(from(owner in User, where: owner.id == ^owner_id, lock: "FOR UPDATE")) do
      %User{local: true, is_active: true} = owner -> {:ok, owner}
      nil -> {:error, :owner_not_found}
      _ -> {:error, :forbidden}
    end
  end

  defp check_capacity(owner, limit) do
    count =
      GroupMembership
      |> join(:inner, [membership], group in User, on: group.id == membership.group_id)
      |> where(
        [membership, group],
        membership.account_id == ^owner.id and membership.role == "owner" and
          membership.state == "active" and group.local == true and
          group.actor_type == "Group" and group.is_active == true
      )
      |> Repo.aggregate(:count, :id)

    if count < limit, do: :ok, else: {:error, {:group_limit_reached, limit}}
  end

  defp persist_follow(owner, group) do
    # FollowingRelationship.follow also changes caches and streams immediately.
    # Only its validated persistence belongs in this transaction. The setup
    # worker refreshes presentation after commit without re-following an account.
    %FollowingRelationship{}
    |> FollowingRelationship.changeset(%{
      follower: owner,
      following: group,
      state: :follow_accept
    })
    |> Repo.insert(
      on_conflict: {:replace, [:state]},
      conflict_target: [:follower_id, :following_id],
      returning: true
    )
  end

  defp update_group_counter(group) do
    group
    |> change(follower_count: FollowingRelationship.follower_count(group))
    |> Repo.update()
  end

  defp update_owner_counter(owner) do
    owner
    |> change(following_count: FollowingRelationship.following_count(owner))
    |> Repo.update()
  end

  defp enqueue_setup(group, owner) do
    # A separate Oban repository would break atomic handoff even if enqueue
    # reports success. Refuse that configuration rather than leaving an actor
    # whose post-commit work was published to another transaction.
    if Oban.config().repo == Repo do
      LocalGroupSetupWorker.enqueue("setup_group", %{
        "group_id" => to_string(group.id),
        "owner_id" => to_string(owner.id)
      })
    else
      {:error, :invalid_group_setup_repository}
    end
  end
end

# end of local_group_creation.ex
