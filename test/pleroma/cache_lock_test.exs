# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: cache_lock_test.exs
# Purpose: Prove cache locks serialize refills without stranding dead owners.
# Responsibilities: Independent keys, reentrancy and exception/exit cleanup.
# This file does not acquire database locks or contact production nodes.

defmodule Pleroma.CacheLockTest do
  use ExUnit.Case, async: false

  alias Pleroma.CacheLock

  setup do
    %{key: {:native146, Ecto.UUID.generate()}}
  end

  test "the same key serializes two live callers", %{key: key} do
    parent = self()

    first =
      Task.async(fn ->
        CacheLock.with_key(key, fn ->
          send(parent, :first_entered)

          receive do
            :release -> :first
          end
        end)
      end)

    assert_receive :first_entered
    second = Task.async(fn -> CacheLock.with_key(key, fn -> :second end) end)

    try do
      assert wait_for_lock(second.pid)
      send(first.pid, :release)
      assert Task.await(first) == :first
      assert Task.await(second) == :second
    after
      send(first.pid, :release)
      Task.shutdown(first, :brutal_kill)
      Task.shutdown(second, :brutal_kill)
    end
  end

  test "independent keys remain usable while another key is held", %{key: key} do
    parent = self()

    first =
      Task.async(fn ->
        CacheLock.with_key(key, fn ->
          send(parent, :first_entered)

          receive do
            :release -> :first
          end
        end)
      end)

    assert_receive :first_entered
    second = Task.async(fn -> CacheLock.with_key({key, :different}, fn -> :independent end) end)

    try do
      assert Task.await(second) == :independent
    after
      send(first.pid, :release)
      Task.shutdown(first, :brutal_kill)
    end
  end

  test "nested use does not release an outer lock", %{key: key} do
    parent = self()

    first =
      Task.async(fn ->
        CacheLock.with_key(key, fn ->
          assert CacheLock.with_key(key, fn -> :nested end) == :nested
          send(parent, :nested_returned)

          receive do
            :release -> :outer
          end
        end)
      end)

    assert_receive :nested_returned
    second = Task.async(fn -> CacheLock.with_key(key, fn -> :second end) end)

    try do
      assert wait_for_lock(second.pid)
      send(first.pid, :release)
      assert Task.await(first) == :outer
      assert Task.await(second) == :second
    after
      send(first.pid, :release)
      Task.shutdown(first, :brutal_kill)
      Task.shutdown(second, :brutal_kill)
    end
  end

  test "an exception releases the lock and its reentrancy marker", %{key: key} do
    assert_raise ArgumentError, "fixture lock error", fn ->
      CacheLock.with_key(key, fn -> raise ArgumentError, "fixture lock error" end)
    end

    next = Task.async(fn -> CacheLock.with_key(key, fn -> :released end) end)
    assert Task.await(next) == :released
  end

  test "a killed owner does not strand a waiting caller", %{key: key} do
    parent = self()

    {owner, monitor} =
      spawn_monitor(fn ->
        CacheLock.with_key(key, fn ->
          send(parent, :owner_entered)

          receive do
            :never -> :unreachable
          end
        end)
      end)

    assert_receive :owner_entered
    waiter = Task.async(fn -> CacheLock.with_key(key, fn -> :recovered end) end)

    try do
      assert wait_for_lock(waiter.pid)
      Process.exit(owner, :kill)
      assert_receive {:DOWN, ^monitor, :process, ^owner, :killed}
      assert Task.await(waiter) == :recovered
    after
      Process.exit(owner, :kill)
      Task.shutdown(waiter, :brutal_kill)
    end
  end

  test "a throw releases the lock for another caller", %{key: key} do
    assert catch_throw(CacheLock.with_key(key, fn -> throw(:fixture) end)) == :fixture
    next = Task.async(fn -> CacheLock.with_key(key, fn -> :released end) end)
    assert Task.await(next) == :released
  end

  defp wait_for_lock(pid), do: wait_for_lock(pid, System.monotonic_time(:millisecond) + 2_000)

  defp wait_for_lock(pid, deadline) do
    waiting =
      case Process.info(pid, :current_stacktrace) do
        {:current_stacktrace, stack} ->
          Enum.any?(stack, fn {module, _, _, _} -> module == CacheLock end)

        nil ->
          false
      end

    cond do
      waiting ->
        true

      System.monotonic_time(:millisecond) >= deadline ->
        false

      true ->
        Process.sleep(5)
        wait_for_lock(pid, deadline)
    end
  end
end

# end of cache_lock_test.exs
