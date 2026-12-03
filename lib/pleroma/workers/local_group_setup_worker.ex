# Unfathomably post-commit group setup
# File: local_group_setup_worker.ex
# Purpose: Refresh group presentation and attempt protocol metadata after commit.
# Responsibilities: Bounded retries, fresh ownership checks and cache/counter refresh.
# This worker never creates actors or recreates a deliberately removed follow.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.LocalGroupSetupWorker do
  alias Pleroma.GroupMembership
  alias Pleroma.Nostr.Community
  alias Pleroma.Repo
  alias Pleroma.User

  use Pleroma.Workers.WorkerHelper,
    queue: "background",
    max_attempts: 6,
    unique: [
      period: :infinity,
      fields: [:args, :worker],
      keys: [:group_id],
      states: [:available, :scheduled, :executing, :retryable, :suspended]
    ]

  # Group setup is small local work plus the existing metadata publisher.
  @impl Oban.Worker
  def timeout(_job), do: 30_000

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"op" => "setup_group", "group_id" => group_id, "owner_id" => owner_id}
      }) do
    with {:ok, group_id} <- cast_id(group_id),
         {:ok, owner_id} <- cast_id(owner_id),
         {:ok, group, owner} <- current_participants(group_id, owner_id) do
      refresh(group, owner)
    else
      _ -> {:cancel, :group_setup_no_longer_authorized}
    end
  end

  def perform(_job), do: {:cancel, :invalid_group_setup}

  defp cast_id(id) when is_binary(id) and byte_size(id) > 0 and byte_size(id) <= 64 do
    with true <- String.valid?(id),
         {:ok, id} <- Ecto.Type.cast(User.__schema__(:type, :id), id) do
      {:ok, id}
    else
      _ -> :error
    end
  end

  defp cast_id(_id), do: :error

  defp current_participants(group_id, owner_id) do
    with %User{local: true, actor_type: "Group", is_active: true} = group <-
           Repo.get(User, group_id),
         %User{local: true, is_active: true} = owner <- Repo.get(User, owner_id),
         :ok <- GroupMembership.require_owner(owner, group) do
      {:ok, group, owner}
    else
      _ -> :error
    end
  end

  defp refresh(group, owner) do
    User.invalidate_cache(group)
    User.invalidate_cache(owner)
    User.invalidate_following_cache(owner)

    with {:ok, group} <- User.update_follower_count(group),
         {:ok, _owner} <- User.update_following_count(owner),
         :ok <- Community.publish_metadata(group) do
      :ok
    else
      {:error, _reason} = error -> error
    end
  end
end

# end of local_group_setup_worker.ex
