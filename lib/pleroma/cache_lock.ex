# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: cache_lock.ex
# Purpose: Serialize a cache refill against invalidation on this backend node.
# Responsibilities: Per-key mutual exclusion, reentrancy and automatic cleanup.
# This file does not lock database rows, fetch peers or coordinate HA nodes.

defmodule Pleroma.CacheLock do
  @moduledoc """
  Local coordination for short cache read/publish and invalidation sections.

  PostgreSQL remains authoritative. Only a cache miss and its eventual publish
  need this lock, so unrelated keys and ordinary cache hits remain independent.
  The global lock server monitors its owner; a dead loader cannot retain a lock.
  Database work within the section keeps its normal repository query timeout.
  """

  @spec with_key(term(), (-> term())) :: term()
  def with_key(key, callback) when is_function(callback, 0) do
    Pleroma.CacheRecovery.with_loader(fn -> with_local_key(key, callback) end)
  end

  defp with_local_key(key, callback) do
    marker = {__MODULE__, :held, key}

    if Process.get(marker) do
      callback.()
    else
      # Explicitly limit the Erlang lock to this node. Using a distributed lock
      # here would not make separate Cachex stores coherent and would introduce
      # a network dependency on every cold status read. Nested use in one
      # process must not release the outer lock early.
      try do
        :global.trans(
          {{__MODULE__, key}, self()},
          fn ->
            Process.put(marker, true)
            callback.()
          end,
          [node()]
        )
      after
        Process.delete(marker)
      end
    end
  end
end

# end of cache_lock.ex
