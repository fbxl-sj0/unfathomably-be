# Unfathomably BE - bounded_lookup.ex
# Purpose: Own one blocking lookup and bound its caller's waiting time.
# Responsibilities: deadline, caller monitor, worker cleanup and failure isolation.
# Does not cancel an operating-system resolver or interpret lookup results.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.BoundedLookup do
  @moduledoc """
  Runs blocking lookup work under one absolute deadline.

  A small guardian monitors the caller and owns the linked lookup worker. A
  caller that disappears must not leave its worker running until the network
  resolver eventually answers. Exceptions and exits belong to the lookup, not
  to the HTTP caller.

  Task caller ancestry and Logger metadata are copied per invocation. They
  carry client and diagnostic context, not document-budget or actor authority.

  Killing an Erlang lookup worker does not promise cancellation of an external
  resolver's native work. This boundary limits owned BEAM processes and caller
  wait time; it is not a replacement for resolver or HTTP adapter limits.
  """

  @maximum_timeout 30_000
  # An owned BEAM worker should acknowledge exit immediately. Keep cleanup
  # finite even if a callback is stuck in native code which cannot be killed.
  @shutdown_grace 100

  @type failure :: :lookup_timeout | :lookup_failed | :invalid_lookup

  @spec run((-> term()), pos_integer()) :: {:ok, term()} | {:error, failure()}
  def run(function, timeout)
      when is_function(function, 0) and is_integer(timeout) and
             timeout in 1..@maximum_timeout do
    owner = self()
    token = make_ref()
    deadline = System.monotonic_time(:millisecond) + timeout
    context = {[owner | inherited_callers()], Logger.metadata()}

    {guardian, monitor} =
      spawn_monitor(fn -> supervise(owner, token, function, deadline, context) end)

    receive do
      {^token, result} ->
        Process.demonitor(monitor, [:flush])
        result

      {:DOWN, ^monitor, :process, ^guardian, _reason} ->
        {:error, :lookup_failed}
    end
  end

  def run(_function, _timeout), do: {:error, :invalid_lookup}

  # Elixir Tasks carry this chain for process-local clients and instrumentation.
  # Copy only process identities, never arbitrary dictionary state or an
  # authentication result. The guardian link, monitor and deadline stay owned.
  defp inherited_callers do
    case Process.get(:"$callers", []) do
      callers when is_list(callers) -> Enum.filter(callers, &is_pid/1)
      _ -> []
    end
  end

  defp supervise(owner, token, function, deadline, context) do
    Process.flag(:trap_exit, true)
    owner_monitor = Process.monitor(owner)
    guardian = self()

    {worker, worker_monitor} =
      :erlang.spawn_opt(
        fn -> send(guardian, {token, lookup(function, context)}) end,
        [:link, :monitor]
      )

    remaining = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^token, result} ->
        stop_worker(worker, worker_monitor)
        send(owner, {token, result})

      {:DOWN, ^owner_monitor, :process, ^owner, _reason} ->
        stop_worker(worker, worker_monitor)

      {:DOWN, ^worker_monitor, :process, ^worker, _reason} ->
        send(owner, {token, {:error, :lookup_failed}})
    after
      remaining ->
        stop_worker(worker, worker_monitor)
        send(owner, {token, {:error, :lookup_timeout}})
    end
  end

  defp lookup(function, {callers, metadata}) do
    Process.put(:"$callers", callers)
    Logger.metadata(metadata)
    {:ok, function.()}
  rescue
    _ -> {:error, :lookup_failed}
  catch
    _, _ -> {:error, :lookup_failed}
  end

  defp stop_worker(worker, monitor) do
    Process.exit(worker, :kill)

    receive do
      {:DOWN, ^monitor, :process, ^worker, _reason} -> :ok
    after
      @shutdown_grace ->
        # A non-normal guardian exit also propagates through the worker link.
        # Do not unlink an unresponsive worker and silently orphan it.
        exit({:shutdown, :lookup_worker_unresponsive})
    end
  end
end

# end of bounded_lookup.ex
