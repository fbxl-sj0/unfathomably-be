# Project: Unfathomably clustered application caches
# File: cache_replication.ex
# Purpose: Retire committed account and object projections on connected nodes.
# Responsibilities: Typed identity-only messages and bounded peer completion.
# Does not transfer cached bodies or provide a durable disconnected-node outbox.

defmodule Pleroma.CacheReplication do
  @moduledoc """
  Commit-aligned, best-effort cache eviction across the trusted BEAM cluster.

  Callers finish and release their local cache locks before invoking a peer.
  Receivers perform only local eviction, so simultaneous mutations cannot form
  a lock-and-RPC cycle. Completion precedes the owning transaction's stream
  callbacks. SQL remains authoritative when a peer fails or is disconnected.

  A connected VM with no cache supervisor has no projections to retire.
  A restarted supervisor creates fresh stores backed by the committed database.
  A missing recovery worker under a live supervisor is a failure because its
  caches can still contain the old projection.

  Only connected peers are covered. This does not make a callback durable or
  guarantee cache coherence during a partition. Those require separate repair
  qualification; a timeout is a real error, not a successful eviction.
  """

  # One concurrent RPC round, not two seconds multiplied by the peer count.
  @peer_timeout 2_000

  def evict_user(identity) do
    if valid_identity?(identity),
      do: replicate(:evict_user_locally, [Map.take(identity, [:id, :ap_id, :nickname])]),
      else: {:error, :invalid_cache_identity}
  end

  def evict_object(ap_id) do
    if bounded_string?(ap_id, 2_048),
      do: replicate(:evict_object_locally, [ap_id]),
      else: {:error, :invalid_cache_object_id}
  end

  @doc false
  def evict_object_locally(ap_id) do
    if bounded_string?(ap_id, 2_048),
      do: evict_if_loaded(fn -> Pleroma.Object.invalidate_cache_locally(ap_id) end),
      else: {:error, :invalid_cache_object_id}
  end

  def evict_relationship_target(actor_id) do
    if bounded_string?(actor_id, 2_048),
      do: replicate(:evict_relationship_target_locally, [actor_id]),
      else: {:error, :invalid_cache_actor_id}
  end

  @doc false
  def evict_user_locally(identity) do
    if valid_identity?(identity) do
      evict_if_loaded(fn ->
        Pleroma.User.invalidate_cache_locally(Map.take(identity, [:id, :ap_id, :nickname]))
      end)
    else
      {:error, :invalid_cache_identity}
    end
  end

  @doc false
  def evict_relationship_target_locally(actor_id) do
    if bounded_string?(actor_id, 2_048),
      do:
        evict_if_loaded(fn ->
          Pleroma.User.invalidate_relationship_target_cache_locally(actor_id)
        end),
      else: {:error, :invalid_cache_actor_id}
  end

  defp evict_if_loaded(evict) do
    cond do
      Process.whereis(Pleroma.CacheRecovery) ->
        evict.()

      # The registry outlives a one-for-one recovery worker restart. Cache
      # children are registered before the recovery manager during boot and
      # stop after it during supervisor shutdown. Treat either as live state.
      Pleroma.CacheRecovery.projections_present?() ->
        {:error, :cache_recovery_unavailable}

      true ->
        :ok
    end
  end

  defp valid_identity?(%{id: id, ap_id: ap_id, nickname: nickname}) do
    bounded_string?(id, 64) and bounded_string?(ap_id, 2_048) and
      (is_nil(nickname) or bounded_string?(nickname, 1_024))
  end

  defp valid_identity?(_identity), do: false

  defp bounded_string?(value, maximum),
    do: is_binary(value) and byte_size(value) > 0 and byte_size(value) <= maximum

  defp replicate(function, arguments) do
    case Node.list() do
      [] ->
        :ok

      peers ->
        {results, unavailable} =
          :rpc.multicall(peers, __MODULE__, function, arguments, @peer_timeout)

        if unavailable == [] and Enum.all?(results, &successful?/1) do
          :ok
        else
          # Coalesce recovery on the receiving node, never one SQL job per post.
          # A disconnected cast can be lost; the connector also repairs rejoin.
          Pleroma.CacheRecovery.request(peers)
          {:error, :cache_peer_eviction_failed}
        end
    end
  catch
    :exit, _reason -> {:error, :cache_peer_eviction_failed}
  end

  defp successful?(:ok), do: true
  defp successful?({:ok, _result}), do: true
  defp successful?(_result), do: false
end

# end of cache_replication.ex
