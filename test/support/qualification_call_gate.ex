# Project: Unfathomably application qualification
# File: qualification_call_gate.ex
# Purpose: Park a real application operation at an owned transaction or lock.
# Responsibilities: Correlated readiness, explicit release and worker completion.
# Does not replace application methods with mocks or infer success from delays.

defmodule Pleroma.QualificationCallGate do
  @moduledoc false
  use GenServer

  alias Pleroma.CacheLock
  alias Pleroma.QualificationSafety
  alias Pleroma.Repo

  @timeout 5_000

  def start({module, function, arguments} = operation, options \\ [])
      when is_atom(module) and is_atom(function) and is_list(arguments) do
    QualificationSafety.assert_private!()

    unless Keyword.keys(options) -- [:transaction, :lock, :park] == [] and
             Keyword.get(options, :transaction, true) in [true, false] and
             Keyword.get(options, :park, :after) in [:before, :after],
           do: raise(ArgumentError, "invalid application gate options")

    GenServer.start(__MODULE__, {operation, options})
  end

  def await(gate, event), do: GenServer.call(gate, {:await, event}, @timeout)
  def release(gate, decision), do: GenServer.call(gate, {:release, decision}, @timeout)
  def worker(gate), do: GenServer.call(gate, :worker, @timeout)

  @impl true
  def init({operation, options}) do
    owner = self()

    {worker, monitor} =
      spawn_monitor(fn ->
        result = run(owner, operation, options)
        send(owner, {:finished, result})
      end)

    {:ok, %{worker: worker, monitor: monitor, barrier: nil, result: nil, waiters: []}}
  end

  defp run(owner, operation, options) do
    callback = fn ->
      work = fn ->
        if Keyword.get(options, :park, :after) == :before, do: barrier(owner, options)
        {module, function, arguments} = operation
        result = apply(module, function, arguments)
        if Keyword.get(options, :park, :after) == :after, do: barrier(owner, options)
        {:ok, result}
      end

      if Keyword.get(options, :transaction, true), do: Repo.transact(work), else: work.()
    end

    case Keyword.fetch(options, :lock) do
      {:ok, key} -> CacheLock.with_key(key, callback)
      :error -> callback.()
    end
  end

  defp barrier(owner, options) do
    case GenServer.call(owner, :barrier, @timeout) do
      :commit ->
        :ok

      :rollback ->
        if Keyword.get(options, :transaction, true),
          do: Repo.rollback(:controlled_rollback),
          else: raise(ArgumentError, "rollback requires an owned transaction")
    end
  end

  @impl true
  def handle_call(:worker, _from, state), do: {:reply, state.worker, state}

  def handle_call(:barrier, from, state) do
    state = %{state | barrier: from}
    {:noreply, notify(state, :parked, :parked)}
  end

  def handle_call({:await, :parked}, _from, %{barrier: from} = state) when not is_nil(from),
    do: {:reply, :parked, state}

  def handle_call({:await, :finished}, _from, %{result: result} = state) when not is_nil(result),
    do: {:reply, result, state}

  def handle_call({:await, event}, from, state) when event in [:parked, :finished],
    do: {:noreply, %{state | waiters: [{event, from} | state.waiters]}}

  def handle_call({:release, decision}, _from, %{barrier: from} = state)
      when not is_nil(from) and decision in [:commit, :rollback] do
    GenServer.reply(from, decision)
    {:reply, :ok, %{state | barrier: nil}}
  end

  @impl true
  def handle_info({:finished, result}, state),
    do: {:noreply, notify(%{state | result: result}, :finished, result)}

  def handle_info({:DOWN, monitor, :process, _worker, reason}, %{monitor: monitor} = state) do
    result = state.result || {:error, {:worker_down, reason}}
    {:noreply, notify(%{state | worker: nil, result: result}, :finished, result)}
  end

  defp notify(state, event, result) do
    {ready, pending} = Enum.split_with(state.waiters, fn {wanted, _} -> wanted == event end)
    Enum.each(ready, fn {_, from} -> GenServer.reply(from, result) end)
    %{state | waiters: pending}
  end

  @impl true
  def terminate(_reason, %{worker: worker}) do
    if is_pid(worker) and Process.alive?(worker), do: Process.exit(worker, :kill)
    :ok
  end
end

# end of qualification_call_gate.ex
