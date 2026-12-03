# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: relationship_cleanup.ex
# Purpose: Remove a purged account's follows in bounded, retryable steps.
# Responsibilities: Authoritative relationship reads, local Undo ownership,
# atomic follow/counter cleanup, and propagation of incomplete work.
# This file does not authorize account deletion or remove moderation policy.

defmodule Pleroma.User.RelationshipCleanup do
  @moduledoc false

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub

  # Keep actor payloads and SQL work bounded for accounts with many followers.
  # Keyset iteration survives deleting earlier rows; offset pagination does not.
  @batch_size 50

  def run(%User{id: user_id}) do
    FollowingRelationship
    |> where(
      [relationship],
      relationship.follower_id == ^user_id or relationship.following_id == ^user_id
    )
    |> Repo.chunk_stream(@batch_size)
    |> Enum.reduce_while(:ok, fn relationship, :ok ->
      case remove(relationship) do
        :ok -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp remove(%FollowingRelationship{id: id}) do
    # Lock the exact stored edge, not just the actor pair. A concurrent remover
    # may have finished this edge, or replaced it with another follow request.
    # Both the Undo envelope and local state must roll back on counter failure,
    # otherwise a retry could no longer find the failed edge.
    result =
      Repo.transaction(fn ->
        FollowingRelationship
        |> where(id: ^id)
        |> lock("FOR UPDATE")
        |> Repo.one()
        |> remove_locked()
      end)

    case result do
      {:ok, :ok} -> :ok
      {:error, _reason} = error -> error
    end
  end

  defp remove_locked(nil), do: :ok

  defp remove_locked(%FollowingRelationship{} = relationship) do
    # Display queries intentionally omit inactive or dormant accounts. Cleanup
    # must instead read every stored edge and resolve its actors directly in SQL.
    with %User{} = follower <- Repo.get(User, relationship.follower_id),
         %User{} = following <- Repo.get(User, relationship.following_id),
         :ok <- cancel_local_follow(follower, following),
         :ok <- remove_local_follow(follower, following) do
      :ok
    else
      nil -> Repo.rollback({:user_relationship_delete, relationship.id, :actor_not_found})
      {:error, reason} -> Repo.rollback({:user_relationship_delete, relationship.id, reason})
    end
  end

  defp cancel_local_follow(%User{local: false}, _following), do: :ok

  defp cancel_local_follow(%User{local: true} = follower, following) do
    # Only the local follower can author its Undo. Imported compatibility edges
    # may lack a Follow envelope; nil is the existing successful no-envelope
    # contract, not an unavailable actor or an ignored delivery failure.
    case ActivityPub.unfollow(follower, following) do
      nil -> :ok
      {:ok, %Activity{}} -> :ok
      {:error, _reason} = error -> error
      other -> {:error, {:unexpected_unfollow_result, other}}
    end
  end

  defp remove_local_follow(follower, following) do
    case FollowingRelationship.unfollow(follower, following) do
      {:ok, %User{}, %User{}} -> :ok
      {:ok, nil} -> :ok
      {:error, _reason} = error -> error
      other -> {:error, {:unexpected_relationship_result, other}}
    end
  end
end

# end of relationship_cleanup.ex
