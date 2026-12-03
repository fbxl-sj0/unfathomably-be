# Project: Unfathomably block synchronization
# File: reconciler.ex
# Purpose: Apply validated peer state without resurrecting concurrently undone blocks.
# Responsibilities: Pre-fetch capture, complete resolution and conditional native mutations.
# This file does not fetch collections, resolve unknown actors over HTTP or notify users.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Reconciler do
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Scope
  alias Pleroma.Web.ActivityPub.BlockSynchronization.State
  alias Pleroma.Web.Endpoint

  import Ecto.Query

  @maximum_markers 50_000
  @maximum_mutations 100
  @resolution_chunk 500
  @grace_seconds 600

  def capture(peer) do
    with true <- Policy.receiving_from?(peer),
         {:ok, maximum} <- Policy.max_items(),
         {:ok, revisions} <- Scope.query(revisions_query(), peer),
         {:ok, blocks} <- Scope.query(blocks_query(), peer) do
      started_at = NaiveDateTime.utc_now()
      revisions = Repo.all(limit(revisions, @maximum_markers + 1), timeout: 15_000)
      blocks = Repo.all(limit(blocks, ^(maximum + 1)), timeout: 15_000)

      if length(revisions) <= @maximum_markers and length(blocks) <= maximum do
        markers = Map.new(revisions, fn row -> {{row.source_id, row.target_id}, row.revision} end)
        {:ok, %{peer: peer, markers: markers, blocks: blocks, started_at: started_at}}
      else
        {:error, :capture_limit}
      end
    else
      false -> {:error, :receiving_disabled}
      {:error, _reason} = error -> error
    end
  end

  def reconcile(capture, snapshot, options \\ [])

  def reconcile(%{peer: peer} = capture, %{pairs: pairs} = snapshot, options) do
    with true <- Policy.receiving_from?(peer),
         {:ok, maximum} <- Policy.max_items(),
         true <- length(pairs) <= maximum,
         {:ok, _digest} <- Protocol.digest(pairs),
         true <-
           Enum.all?(pairs, fn {actor, object} ->
             Protocol.same_origin?(actor, peer) and Protocol.same_origin?(object, Endpoint.url())
           end) do
      users = resolve_cached(pairs)
      {resolved, unresolved} = resolve_pairs(pairs, users, peer)
      removals_allowed = Protocol.removals_allowed?(snapshot, unresolved == 0)
      desired = MapSet.new(pairs)
      present = Map.new(capture.blocks, &{{&1.source_ap_id, &1.target_ap_id}, &1})

      additions =
        for {source, target} <- resolved,
            not active?(get_in(present, [{source.ap_id, target.ap_id}, :relationship])),
            do: %{action: :add, source: source, target: target}

      removals =
        if removals_allowed do
          for row <- capture.blocks,
              not MapSet.member?(desired, {row.source_ap_id, row.target_ap_id}),
              do: %{
                action: :remove,
                source: %{id: row.source_id, ap_id: row.source_ap_id},
                target: %{id: row.target_id, ap_id: row.target_ap_id},
                relationship: row.relationship
              }
        else
          []
        end

      candidates = Enum.sort_by(additions ++ removals, &candidate_key/1)
      batch = candidates |> rotate(Keyword.get(options, :cursor)) |> Enum.take(@maximum_mutations)

      cursor =
        case List.last(batch) do
          nil -> nil
          candidate -> Tuple.to_list(candidate_key(candidate))
        end

      initial = %{
        added: 0,
        removed: 0,
        deferred: max(length(candidates) - @maximum_mutations, 0),
        unresolved: unresolved,
        removals_allowed: removals_allowed
      }

      batch
      |> Enum.reduce_while({:ok, Map.put(initial, :next_cursor, cursor)}, fn candidate,
                                                                             {:ok, result} ->
        case mutate(capture, candidate) do
          {:ok, :added} -> {:cont, {:ok, Map.update!(result, :added, &(&1 + 1))}}
          {:ok, :removed} -> {:cont, {:ok, Map.update!(result, :removed, &(&1 + 1))}}
          {:ok, :deferred} -> {:cont, {:ok, Map.update!(result, :deferred, &(&1 + 1))}}
          {:ok, :unchanged} -> {:cont, {:ok, result}}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    else
      false -> {:error, :invalid_or_disabled_snapshot}
      {:error, _reason} = error -> error
    end
  end

  # A quiet pair must not starve behind a constantly changing prefix of recent
  # pairs. The worker persists this bounded cursor between snoozed passes.
  defp candidate_key(candidate), do: {candidate.source.ap_id, candidate.target.ap_id}

  defp rotate(candidates, [source, target]) when is_binary(source) and is_binary(target) do
    {before, after_cursor} =
      Enum.split_while(candidates, &(candidate_key(&1) <= {source, target}))

    after_cursor ++ before
  end

  defp rotate(candidates, _cursor), do: candidates

  defp revisions_query do
    from(state in State,
      join: source in User,
      as: :source,
      on: source.id == state.source_id,
      join: target in User,
      as: :target,
      on: target.id == state.target_id,
      select: %{source_id: state.source_id, target_id: state.target_id, revision: state.revision}
    )
  end

  defp blocks_query do
    from(relationship in UserRelationship,
      join: source in User,
      as: :source,
      on: source.id == relationship.source_id,
      join: target in User,
      as: :target,
      on: target.id == relationship.target_id,
      where: relationship.relationship_type == ^:block,
      select: %{
        relationship: relationship,
        source_id: source.id,
        target_id: target.id,
        source_ap_id: source.ap_id,
        target_ap_id: target.ap_id
      }
    )
  end

  defp resolve_cached(pairs) do
    pairs
    |> Enum.flat_map(fn {source, target} -> [source, target] end)
    |> Enum.uniq()
    |> Enum.chunk_every(@resolution_chunk)
    |> Enum.flat_map(fn ids ->
      from(user in User,
        where: user.ap_id in ^ids,
        select: map(user, [:id, :ap_id, :local, :is_active])
      )
      |> Repo.all(timeout: 15_000)
    end)
    |> Map.new(&{&1.ap_id, &1})
  end

  defp resolve_pairs(pairs, users, peer) do
    Enum.reduce(pairs, {[], 0}, fn {actor, object}, {resolved, unresolved} ->
      source = users[actor]
      target = users[object]

      if valid_users?(source, target, peer) do
        {[{source, target} | resolved], unresolved}
      else
        {resolved, unresolved + 1}
      end
    end)
  end

  defp mutate(capture, candidate) do
    UserRelationship.block_transaction(
      %User{id: candidate.source.id},
      %User{id: candidate.target.id},
      fn ->
        source = Repo.get(User, candidate.source.id)
        target = Repo.get(User, candidate.target.id)

        if Policy.receiving_from?(capture.peer) and valid_users?(source, target, capture.peer) and
             source.ap_id == candidate.source.ap_id and target.ap_id == candidate.target.ap_id do
          mutate_current(capture, candidate, source, target)
        else
          :deferred
        end
      end
    )
  end

  defp mutate_current(capture, candidate, source, target) do
    current =
      Repo.get_by(UserRelationship,
        source_id: source.id,
        target_id: target.id,
        relationship_type: :block
      )

    cond do
      candidate.action == :add and active?(current) ->
        :unchanged

      candidate.action == :remove and is_nil(current) ->
        :unchanged

      safe_to_mutate?(capture, candidate, source, target, current) ->
        result =
          if candidate.action == :add,
            do: User.block(source, target),
            else: User.unblock(source, target)

        case result do
          {:ok, _relationship} -> if candidate.action == :add, do: :added, else: :removed
          {:error, reason} -> Repo.rollback(reason)
        end

      true ->
        :deferred
    end
  end

  defp safe_to_mutate?(capture, candidate, source, target, current) do
    marker = State.current(source, target)
    revision = if marker, do: marker.revision
    cutoff = NaiveDateTime.add(capture.started_at, -@grace_seconds, :second)
    expected = capture.markers[{source.id, target.id}]
    expected_row = Map.get(candidate, :relationship)

    revision == expected and not recent?(marker && marker.changed_at, cutoff) and
      not recent?(current && current.inserted_at, cutoff) and
      (candidate.action == :add or same_row?(current, expected_row))
  end

  defp same_row?(%{} = current, %{} = expected),
    do:
      current.id == expected.id and current.inserted_at == expected.inserted_at and
        current.expires_at == expected.expires_at

  defp same_row?(_current, _expected), do: false
  defp recent?(nil, _cutoff), do: false
  defp recent?(timestamp, cutoff), do: NaiveDateTime.compare(timestamp, cutoff) != :lt
  defp active?(nil), do: false
  defp active?(%{expires_at: nil}), do: true
  defp active?(%{expires_at: expires}), do: DateTime.compare(expires, DateTime.utc_now()) == :gt

  defp valid_users?(
         %{local: false, is_active: true, ap_id: actor},
         %{local: true, is_active: true, ap_id: object},
         peer
       ),
       do: Protocol.same_origin?(actor, peer) and Protocol.same_origin?(object, Endpoint.url())

  defp valid_users?(_source, _target, _peer), do: false
end

# end of reconciler.ex
