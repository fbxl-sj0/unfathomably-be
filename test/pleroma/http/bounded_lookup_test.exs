# Unfathomably BE - bounded_lookup_test.exs
# Purpose: Prove owned lookup deadlines, isolation and process cleanup.
# Responsibilities: real worker failures, cancellation and concurrent callers.
# Does not substitute verifier success or contact external services.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.BoundedLookupTest do
  use ExUnit.Case, async: false

  alias Pleroma.HTTP.BoundedLookup

  test "completed lookups retire their worker before returning" do
    assert {:ok, {worker, :answer}} = BoundedLookup.run(fn -> {self(), :answer} end, 500)
    refute Process.alive?(worker)
  end

  test "raising lookup callbacks do not crash the caller" do
    assert {:error, :lookup_failed} = BoundedLookup.run(fn -> raise "owned failure" end, 500)
    assert {:ok, :next} = BoundedLookup.run(fn -> :next end, 500)
  end

  test "throwing lookup callbacks remain ordinary lookup failures" do
    assert {:error, :lookup_failed} = BoundedLookup.run(fn -> throw(:owned_failure) end, 500)
  end

  test "exiting lookup callbacks remain ordinary lookup failures" do
    assert {:error, :lookup_failed} = BoundedLookup.run(fn -> exit(:owned_failure) end, 500)
  end

  test "an uncatchable worker exit does not kill its caller" do
    assert {:error, :lookup_failed} =
             BoundedLookup.run(fn -> Process.exit(self(), :kill) end, 500)
  end

  test "timed out lookups retire the actual blocking worker" do
    owner = self()
    started = System.monotonic_time(:millisecond)

    assert {:error, :lookup_timeout} =
             BoundedLookup.run(
               fn ->
                 send(owner, {:owned_worker, self()})

                 receive do
                   :never_sent -> :unreachable
                 end
               end,
               40
             )

    assert_receive {:owned_worker, worker}
    refute Process.alive?(worker)
    assert System.monotonic_time(:millisecond) - started < 500
    refute_receive {:DOWN, _, _, _, _}, 20
  end

  test "a disappeared caller cannot orphan its lookup worker" do
    test_process = self()

    {caller, caller_monitor} =
      spawn_monitor(fn ->
        BoundedLookup.run(
          fn ->
            send(test_process, {:owned_worker, self()})

            receive do
              :never_sent -> :unreachable
            end
          end,
          2_000
        )
      end)

    assert_receive {:owned_worker, worker}
    worker_monitor = Process.monitor(worker)
    Process.exit(caller, :kill)
    assert_receive {:DOWN, ^caller_monitor, :process, ^caller, :killed}
    assert_receive {:DOWN, ^worker_monitor, :process, ^worker, _reason}, 500
    refute Process.alive?(worker)
  end

  test "invalid deadlines never execute lookup callbacks" do
    owner = self()

    for timeout <- [0, -1, :infinity, "100", 30_001] do
      assert {:error, :invalid_lookup} =
               BoundedLookup.run(fn -> send(owner, :unexpected_lookup) end, timeout)
    end

    refute_receive :unexpected_lookup, 20
  end

  test "invalid callback values are rejected without spawning work" do
    assert {:error, :invalid_lookup} = BoundedLookup.run(:not_a_function, 100)
  end

  test "concurrent lookup calls retain independent results" do
    callers =
      for value <- 1..8 do
        Task.async(fn -> BoundedLookup.run(fn -> value end, 500) end)
      end

    assert Enum.map(callers, &Task.await(&1, 1_000)) == Enum.map(1..8, &{:ok, &1})
  end
end

# end of bounded_lookup_test.exs
