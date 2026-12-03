# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably BE: account-move relationship preferences.
# File: user_relationship_move.ex
# Copies local reblog mutes before follower migration. It does not move follows
# or publish federation activities.

defmodule Pleroma.UserRelationshipMove do
  import Ecto.Query

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship

  # Keep each query bounded; an account move can affect viewers who do not follow it.
  @batch_size 100

  def copy_reblog_mutes(%User{} = origin, %User{} = target) do
    copy_reblog_mutes(origin.id, target, nil, DateTime.utc_now())
  end

  defp copy_reblog_mutes(origin_id, target, last_id, now) do
    query =
      from(relationship in UserRelationship,
        join: source in User,
        on: source.id == relationship.source_id,
        where:
          relationship.target_id == ^origin_id and
            relationship.relationship_type == :reblog_mute and source.local == true and
            relationship.source_id != ^target.id,
        where: is_nil(relationship.expires_at) or relationship.expires_at > ^now,
        order_by: [asc: relationship.id],
        limit: ^@batch_size,
        select: {relationship, source}
      )

    query =
      if last_id do
        where(query, [relationship, _source], relationship.id > ^last_id)
      else
        query
      end

    rows = Repo.all(query)

    result =
      Enum.reduce_while(rows, :ok, fn {relationship, source}, :ok ->
        case copy_reblog_mute(relationship, source, target, now) do
          {:ok, _} -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)

    case result do
      :ok when length(rows) == @batch_size ->
        {relationship, _source} = List.last(rows)
        copy_reblog_mutes(origin_id, target, relationship.id, now)

      other ->
        other
    end
  end

  defp copy_reblog_mute(relationship, source, target, now) do
    # A viewer may change their destination preference during migration. The
    # conflict predicate is evaluated by PostgreSQL, not by a stale preflight
    # lookup. Only an expired destination mute may inherit the origin deadline.
    conflict_query =
      from(existing in UserRelationship,
        where: not is_nil(existing.expires_at) and existing.expires_at <= ^now,
        update: [set: [expires_at: fragment("EXCLUDED.expires_at")]]
      )

    %UserRelationship{}
    |> UserRelationship.changeset(%{
      relationship_type: :reblog_mute,
      source_id: source.id,
      target_id: target.id,
      expires_at: relationship.expires_at
    })
    |> Repo.insert(
      on_conflict: conflict_query,
      conflict_target: [:source_id, :relationship_type, :target_id],
      # No update is intentional when the destination already has an active
      # preference. We do not use the returned struct as a fresh database row.
      allow_stale: true
    )
  end
end

# end of user_relationship_move.ex
