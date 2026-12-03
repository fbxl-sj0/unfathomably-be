# Project: Unfathomably clustered cache recovery
# File: cache_recovery.ex
# Purpose: Drain local cache loaders before retiring projections missed by a peer.
# Responsibilities: Concurrent loader leases, bounded waiters and coalesced repair.
# Does not provide a durable SQL outbox or fence a whole application restart.

defmodule Pleroma.CacheRecovery do
  @moduledoc """
  A node-local recovery barrier around cache refill and invalidation sections.

  Ordinary loaders remain concurrent. Recovery waits for existing owners, then
  clears only rebuildable account/object projections before admitting new ones.
  Owner monitors release abandoned leases; no job is created per changed object.
  Cache hits may remain stale during a partition, but rejoin repair establishes
  a new local boundary. Post-commit publisher death still needs durable repair.
  """

  use GenServer

  require Logger

  @marker {__MODULE__, :loader}
  @registry :pleroma_cache_recovery_leases
  @max_waiters 4_096
  @caches [:user_cache, :object_cache, :following_cache, :web_resp_cache]
  # Repair cache-process startup/restart failures without depending on a peer
  # reconnect. One token and timer coalesce all concurrent recovery requests.
  @retry_interval 1_000
  # A fixed first-request window batches bursts without extending the deadline.
  # New loaders stay fenced until the batch has actually cleared the caches.
  @coalesce_interval 50

  def start_link(options \\ []) do
    # A supervisor invokes its child's start function in the supervisor process.
    # Owning the small lease registry there preserves active readers across this
    # worker's one-for-one restart, without copying cached values or writing SQL.
    fresh = :ets.whereis(@registry) == :undefined

    if fresh do
      :ets.new(@registry, [:named_table, :public, :set])
    end

    if :ets.info(@registry, :owner) == self() do
      result =
        GenServer.start_link(__MODULE__, Keyword.put(options, :recover_on_start, not fresh),
          name: __MODULE__
        )

      if fresh and match?({:error, _}, result), do: :ets.delete(@registry)
      result
    else
      {:error, :cache_recovery_registry_owner}
    end
  end

  def with_loader(callback) when is_function(callback, 0) do
    if Process.get(@marker) do
      callback.()
    else
      server = Process.whereis(__MODULE__) || raise("Cache recovery barrier is unavailable")
      {:ok, lease} = GenServer.call(server, :acquire, :infinity)

      try do
        Process.put(@marker, lease)
        callback.()
      after
        Process.delete(@marker)
        # The supervisor may have replaced the manager while this loader ran.
        # Its successor reconstructs the same lease from the shared registry.
        GenServer.call(__MODULE__, {:release, lease}, :infinity)
      end
    end
  end

  def recover do
    if Process.get(@marker),
      do: {:error, :cache_recovery_lock_upgrade},
      else: GenServer.call(__MODULE__, :recover, :infinity)
  end

  def request(peers) do
    Enum.each(peers, &GenServer.cast({__MODULE__, &1}, :recover))
    :ok
  end

  @doc false
  def projections_present? do
    :ets.whereis(@registry) != :undefined or Enum.any?(@caches, &Process.whereis/1)
  end

  def ready?(timeout \\ 2_000) do
    GenServer.call(__MODULE__, :ready, timeout)
  catch
    :exit, _reason -> false
  end

  @impl true
  def init(options) do
    readers =
      Map.new(:ets.tab2list(@registry), fn {lease, owner} ->
        {lease, {owner, Process.monitor(owner)}}
      end)

    state = %{
      readers: readers,
      waiting: [],
      repairs: [],
      recovery: false,
      failed: false,
      retry: nil
    }

    if options[:recover_on_start],
      do: {:ok, %{state | recovery: true}, {:continue, :recover}},
      else: {:ok, state}
  end

  @impl true
  def handle_continue(:recover, state), do: {:noreply, finish_recovery(state)}

  @impl true
  def handle_call(:ready, _from, state),
    do: {:reply, not state.recovery and not state.failed, state}

  def handle_call(:acquire, from, %{recovery: false} = state) do
    if map_size(state.readers) >= @max_waiters do
      {:reply, {:error, :cache_recovery_loaders_full}, state}
    else
      {lease, state} = grant(from, state)
      {:reply, {:ok, lease}, state}
    end
  end

  def handle_call(:acquire, {owner, _} = from, state) do
    if length(state.waiting) + length(state.repairs) >= @max_waiters do
      {:reply, {:error, :cache_recovery_waiters_full}, state}
    else
      entry = {from, Process.monitor(owner)}
      {:noreply, %{state | waiting: [entry | state.waiting]}}
    end
  end

  def handle_call({:release, lease}, {owner, _}, state) do
    case Map.get(state.readers, lease) do
      {^owner, monitor} ->
        :ets.delete(@registry, lease)
        Process.demonitor(monitor, [:flush])
        state = %{state | readers: Map.delete(state.readers, lease)}
        {:reply, :ok, finish_recovery(state)}

      _ ->
        {:reply, {:error, :invalid_cache_lease}, state}
    end
  end

  def handle_call(:recover, {owner, _} = from, state) do
    if length(state.waiting) + length(state.repairs) >= @max_waiters do
      {:reply, {:error, :cache_recovery_waiters_full}, state}
    else
      entry = {from, Process.monitor(owner)}
      state = %{state | repairs: [entry | state.repairs], recovery: true}
      {:noreply, finish_recovery(state)}
    end
  end

  @impl true
  def handle_cast(:recover, %{recovery: false, retry: nil} = state) do
    token = make_ref()
    timer = Process.send_after(self(), {:retry_recovery, token}, @coalesce_interval)
    {:noreply, %{state | recovery: true, retry: {token, timer}}}
  end

  def handle_cast(:recover, state),
    do: {:noreply, finish_recovery(%{state | recovery: true})}

  @impl true
  def handle_info({:retry_recovery, token}, %{retry: {token, timer}} = state) do
    Process.cancel_timer(timer)
    {:noreply, finish_recovery(%{state | retry: nil})}
  end

  def handle_info({:retry_recovery, _old_token}, state), do: {:noreply, state}

  def handle_info({:DOWN, monitor, :process, _owner, _reason}, state) do
    Enum.each(state.readers, fn {lease, {_owner, ref}} ->
      if ref == monitor, do: :ets.delete(@registry, lease)
    end)

    readers = Map.reject(state.readers, fn {_lease, {_owner, ref}} -> ref == monitor end)
    waiting = Enum.reject(state.waiting, fn {_from, ref} -> ref == monitor end)
    repairs = Enum.reject(state.repairs, fn {_from, ref} -> ref == monitor end)
    {:noreply, finish_recovery(%{state | readers: readers, waiting: waiting, repairs: repairs})}
  end

  defp grant({owner, _}, state) do
    lease = make_ref()
    :ets.insert(@registry, {lease, owner})
    {lease, %{state | readers: Map.put(state.readers, lease, {owner, Process.monitor(owner)})}}
  end

  defp finish_recovery(%{recovery: true, readers: readers, retry: nil} = state)
       when map_size(readers) == 0 do
    result = clear_caches()

    Enum.each(state.repairs, fn {from, monitor} ->
      Process.demonitor(monitor, [:flush])
      GenServer.reply(from, result)
    end)

    finish_clear(result, %{state | repairs: []})
  end

  defp finish_recovery(state), do: state

  defp finish_clear(:ok, state) do
    if state.failed, do: Logger.info("Cache recovery resumed after a cache-clear failure")

    Enum.reduce(
      Enum.reverse(state.waiting),
      %{state | waiting: [], recovery: false, failed: false},
      fn {from, monitor}, acc ->
        Process.demonitor(monitor, [:flush])
        {lease, acc} = grant(from, acc)
        GenServer.reply(from, {:ok, lease})
        acc
      end
    )
  end

  defp finish_clear(error, state) do
    # Preserve the failed barrier: admitting loaders here could republish an
    # old projection before the caches were actually retired. Keep one retry,
    # report the failure transition, and log recovery when a later clear works.
    unless state.failed, do: Logger.warning("Cache recovery failed; retrying: #{inspect(error)}")
    token = make_ref()
    timer = Process.send_after(self(), {:retry_recovery, token}, @retry_interval)
    %{state | recovery: true, failed: true, retry: {token, timer}}
  end

  defp clear_caches do
    Enum.reduce_while(@caches, :ok, fn cache, :ok ->
      case Cachex.clear(cache) do
        {:ok, _count} -> {:cont, :ok}
        error -> {:halt, {:error, {:cache_clear_failed, cache, error}}}
      end
    end)
  catch
    :exit, _reason ->
      {:error, :cache_recovery_unavailable}
  end
end

# end of cache_recovery.ex
