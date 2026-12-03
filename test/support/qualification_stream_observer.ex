# Project: Unfathomably application qualification
# File: qualification_stream_observer.ex
# Purpose: Retain real stream-worker completion and errors on a private peer.
# Responsibilities: Owned monitors, bounded failures and strict idle evidence.
# Does not swallow rendering failures or manufacture successful socket messages.

defmodule Pleroma.QualificationStreamObserver do
  @moduledoc false
  use GenServer

  def start_link(_options), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def await, do: GenServer.call(__MODULE__, :await, 5_000)

  @impl true
  def init(_options), do: {:ok, %{workers: %{}, errors: [], waiters: []}}

  @impl true
  def handle_call({:track, worker}, _from, state) when map_size(state.workers) < 128 do
    monitor = Process.monitor(worker)
    {:reply, :ok, %{state | workers: Map.put(state.workers, worker, monitor)}}
  end

  def handle_call(:await, _from, %{workers: workers} = state) when map_size(workers) == 0,
    do: {:reply, result(state), state}

  def handle_call(:await, from, state), do: {:noreply, %{state | waiters: [from | state.waiters]}}

  @impl true
  def handle_cast({:finished, worker, outcome}, state) do
    {monitor, workers} = Map.pop(state.workers, worker)
    if monitor, do: Process.demonitor(monitor, [:flush])
    errors = if outcome == :ok, do: state.errors, else: [outcome | state.errors]
    {:noreply, finish(%{state | workers: workers, errors: errors})}
  end

  @impl true
  def handle_info({:DOWN, _monitor, :process, worker, reason}, state) do
    {_monitor, workers} = Map.pop(state.workers, worker)

    {:noreply,
     finish(%{state | workers: workers, errors: [{:worker_down, reason} | state.errors]})}
  end

  defp finish(%{workers: workers} = state) when map_size(workers) == 0 do
    Enum.each(state.waiters, &GenServer.reply(&1, result(state)))
    %{state | waiters: []}
  end

  defp finish(state), do: state
  defp result(%{errors: []}), do: :ok
  defp result(%{errors: errors}), do: {:error, Enum.reverse(errors)}
end

defmodule Pleroma.QualificationSocketProbe do
  @moduledoc false
  use GenServer

  def start(topic), do: GenServer.start(__MODULE__, topic)
  def await(probe), do: GenServer.call(probe, :await, 5_000)
  def pending(probe), do: GenServer.call(probe, :pending, 5_000)

  @impl true
  def init(topic) do
    {:ok, _} = Registry.register(Pleroma.Web.Streamer.registry(), topic, :qualification)
    {:ok, %{messages: :queue.new(), waiters: []}}
  end

  @impl true
  def handle_call(:pending, _from, state), do: {:reply, :queue.to_list(state.messages), state}

  def handle_call(:await, from, state) do
    case :queue.out(state.messages) do
      {{:value, event}, messages} -> {:reply, event, %{state | messages: messages}}
      {:empty, _} -> {:noreply, %{state | waiters: state.waiters ++ [from]}}
    end
  end

  @impl true
  def handle_info({:text, event}, %{waiters: [from | pending]} = state) do
    GenServer.reply(from, event)
    {:noreply, %{state | waiters: pending}}
  end

  def handle_info({:text, event}, state) do
    if :queue.len(state.messages) >= 128 do
      {:stop, :qualification_socket_overflow, state}
    else
      {:noreply, %{state | messages: :queue.in(event, state.messages)}}
    end
  end
end

# end of qualification_stream_observer.ex
