# Unfathomably ActivityPub
# File: outbox_count_boundary_test.exs
# Purpose: Prove count-wait deadlines, task cleanup and safe metadata handling.
# Does not run SQL, contact peers or claim collection-controller integration.

defmodule Pleroma.Web.ActivityPub.OutboxCountBoundaryTest do
  use ExUnit.Case

  import ExUnit.CaptureLog

  alias Pleroma.Web.ActivityPub.OutboxCountBoundary

  test "a completed exact count, including zero, is preserved" do
    for total <- [0, 42] do
      assert OutboxCountBoundary.run(fn -> total end) == total
    end
  end

  test "an unfinished waiter is terminated instead of inventing an empty count" do
    owner = self()

    assert is_nil(
             OutboxCountBoundary.run(
               fn ->
                 send(owner, {:count_waiter, self()})
                 Process.sleep(:infinity)
               end,
               25
             )
           )

    assert_receive {:count_waiter, pid}
    refute Process.alive?(pid)
  end

  test "stopping a waiter does not cancel an independently owned calculation" do
    owner = self()

    calculation =
      spawn(fn ->
        receive do
          :finish -> send(owner, :calculation_finished)
        end
      end)

    try do
      assert is_nil(OutboxCountBoundary.run(fn -> Process.sleep(:infinity) end, 25))
      assert Process.alive?(calculation)
      send(calculation, :finish)
      assert_receive :calculation_finished
    after
      if Process.alive?(calculation), do: Process.exit(calculation, :kill)
    end
  end

  test "exceptions do not crash the caller or disclose loader content" do
    log =
      capture_log(fn ->
        assert is_nil(OutboxCountBoundary.run(fn -> raise "private loader content" end))
      end)

    assert log =~ "RuntimeError"
    refute log =~ "private loader content"
  end

  test "throws and exits are unavailable metadata, not caller failures" do
    capture_log(fn ->
      assert is_nil(OutboxCountBoundary.run(fn -> throw(:private_reason) end))
      assert is_nil(OutboxCountBoundary.run(fn -> exit(:private_reason) end))
    end)
  end

  test "malformed results are not coerced into counts" do
    capture_log(fn ->
      for value <- [-1, "42", 1.5, nil, %{"private" => "content"}] do
        assert is_nil(OutboxCountBoundary.run(fn -> value end))
      end
    end)
  end

  test "invalid internal arguments never spawn an unbounded wait" do
    assert is_nil(OutboxCountBoundary.run(:invalid))
    assert is_nil(OutboxCountBoundary.run(fn -> 42 end, -1))
    assert is_nil(OutboxCountBoundary.run(fn -> 42 end, :infinity))
    assert is_nil(OutboxCountBoundary.run(fn -> 42 end, 1_001))
  end
end

# end of outbox_count_boundary_test.exs
