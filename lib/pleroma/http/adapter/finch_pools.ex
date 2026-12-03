# Project: Unfathomably public HTTP transport
# File: finch_pools.ex
# Purpose: Bound origin/trust-specific Finch pools without interrupting streams.
# Responsibilities: Leases, owner monitoring, idle eviction and crash cleanup.
# Does not resolve actors, authorize federation or implement network protocols.
defmodule Pleroma.HTTP.Adapter.FinchPools do
  use GenServer

  @maximum_pools 512
  @maximum_leases 2_048
  @idle_timeout 60_000
  @sweep_interval 15_000

  def start_link(options \\ []) do
    name = Keyword.get(options, :name, __MODULE__)
    GenServer.start_link(__MODULE__, options, if(name, do: [name: name], else: []))
  end

  def acquire(name, pool, options, server \\ __MODULE__) do
    GenServer.call(server, {:acquire, name, pool, options}, 15_000)
  end

  def release(lease, server \\ __MODULE__), do: GenServer.cast(server, {:release, lease})
  def stats(server \\ __MODULE__), do: GenServer.call(server, :stats)

  @impl true
  def init(options) do
    state = %{
      entries: %{},
      leases: %{},
      monitors: %{},
      boot: make_ref(),
      maximum_pools: Keyword.get(options, :maximum_pools, @maximum_pools),
      maximum_leases: Keyword.get(options, :maximum_leases, @maximum_leases),
      idle_timeout: Keyword.get(options, :idle_timeout, @idle_timeout),
      sweep_interval: Keyword.get(options, :sweep_interval, @sweep_interval)
    }

    true = state.maximum_pools in 1..4_096
    true = state.maximum_leases in 1..16_384
    true = is_integer(state.idle_timeout) and state.idle_timeout > 0
    true = is_integer(state.sweep_interval) and state.sweep_interval > 0
    {:ok, schedule(state)}
  end

  @impl true
  def handle_call(:stats, _from, state) do
    {:reply, %{pools: map_size(state.entries), leases: map_size(state.leases)}, state}
  end

  def handle_call({:acquire, name, pool, options}, {owner, _}, state) do
    key = {name, pool}
    state = make_room(state, key)

    cond do
      map_size(state.leases) >= state.maximum_leases ->
        {:reply, {:error, :public_finch_lease_limit}, state}

      not Map.has_key?(state.entries, key) and map_size(state.entries) >= state.maximum_pools ->
        {:reply, {:error, :public_finch_pool_limit}, state}

      true ->
        admit(state, key, owner, options)
    end
  end

  @impl true
  def handle_cast({:release, lease}, state), do: {:noreply, release_lease(state, lease)}

  @impl true
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Map.fetch(state.monitors, monitor) do
      {:ok, lease} -> {:noreply, release_lease(state, lease)}
      :error -> {:noreply, state}
    end
  end

  def handle_info({:sweep, token}, %{sweep_token: token} = state) do
    cutoff = now() - state.idle_timeout
    keys = for {key, entry} <- state.entries, entry.active == 0 and entry.used <= cutoff, do: key
    state = Enum.reduce(keys, state, &remove_pool(&2, &1))
    {:noreply, schedule(state)}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, state) do
    Enum.each(state.entries, fn {_key, entry} -> retire(entry) end)
  end

  defp admit(state, {name, pool} = key, owner, options) do
    entry = Map.get_lazy(state.entries, key, fn -> new_entry(name, pool, state.boot) end)

    case ensure_pool(entry, options) do
      :ok ->
        lease = make_ref()
        monitor = Process.monitor(owner)
        entry = %{entry | active: entry.active + 1, used: now()}

        state = %{
          state
          | entries: Map.put(state.entries, key, entry),
            leases: Map.put(state.leases, lease, {key, monitor}),
            monitors: Map.put(state.monitors, monitor, lease)
        }

        {:reply, {:ok, lease, entry.pool.tag}, state}

      {:error, reason} ->
        state =
          if not Map.has_key?(state.entries, key) and retire(entry) != :ok,
            do: %{state | entries: Map.put(state.entries, key, entry)},
            else: state

        {:reply, {:error, {:public_finch_pool, reason}}, state}
    end
  end

  defp new_entry(name, pool, boot) do
    pool = %{pool | tag: {pool.tag, boot}}
    owner = self()

    # A separate monitor survives even an untrappable manager kill. Its pool
    # tag includes this boot reference, so it cannot reap a replacement pool.
    watcher =
      spawn(fn ->
        monitor = Process.monitor(owner)

        receive do
          {:DOWN, ^monitor, :process, ^owner, _reason} -> reap_orphan(name, pool)
          :retire -> Process.demonitor(monitor, [:flush])
        end
      end)

    %{name: name, pool: pool, watcher: watcher, active: 0, used: now()}
  end

  defp ensure_pool(entry, options) do
    case Finch.get_pool_count(entry.name, entry.pool) do
      {:ok, _count} -> :ok
      {:error, :not_found} -> Finch.start_pool(entry.name, entry.pool, options)
    end
  rescue
    error -> {:error, error}
  catch
    :exit, reason -> {:error, reason}
  end

  defp release_lease(state, lease) do
    case Map.pop(state.leases, lease) do
      {nil, _leases} ->
        state

      {{key, monitor}, leases} ->
        Process.demonitor(monitor, [:flush])
        entries = Map.update!(state.entries, key, &%{&1 | active: &1.active - 1, used: now()})
        %{state | entries: entries, leases: leases, monitors: Map.delete(state.monitors, monitor)}
    end
  end

  defp make_room(state, key) do
    if not Map.has_key?(state.entries, key) and map_size(state.entries) >= state.maximum_pools do
      case Enum.filter(state.entries, fn {_key, entry} -> entry.active == 0 end) do
        [] ->
          state

        idle ->
          idle
          |> Enum.min_by(fn {_key, entry} -> entry.used end)
          |> elem(0)
          |> then(&remove_pool(state, &1))
      end
    else
      state
    end
  end

  defp remove_pool(state, key) do
    case retire(Map.fetch!(state.entries, key)) do
      :ok -> %{state | entries: Map.delete(state.entries, key)}
      {:error, _reason} -> state
    end
  end

  defp retire(entry) do
    case stop_pool(entry.name, entry.pool) do
      result when result in [:ok, {:error, :not_found}] ->
        send(entry.watcher, :retire)
        :ok

      {:error, _reason} = error ->
        error
    end
  end

  defp stop_pool(name, pool) do
    if Process.whereis(name), do: Finch.stop_pool(name, pool), else: {:error, :not_found}
  rescue
    error -> {:error, error}
  catch
    :exit, reason -> {:error, reason}
  end

  defp reap_orphan(name, pool) do
    case stop_pool(name, pool) do
      result when result in [:ok, {:error, :not_found}] ->
        :ok

      {:error, _reason} ->
        # A failed termination is not free capacity. Retain this owner until
        # the backend can reap the exact old boot tag, with a bounded retry rate.
        receive do
        after
          1_000 -> reap_orphan(name, pool)
        end
    end
  end

  defp schedule(state) do
    token = make_ref()
    Process.send_after(self(), {:sweep, token}, state.sweep_interval)
    Map.put(state, :sweep_token, token)
  end

  defp now, do: System.monotonic_time(:millisecond)
end

# end of finch_pools.ex
