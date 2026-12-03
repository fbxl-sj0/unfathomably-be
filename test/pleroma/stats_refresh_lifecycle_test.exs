# Project: Unfathomably statistics refresh lifecycle
# File: stats_refresh_lifecycle_test.exs
# Purpose: Keep cold and expired statistics reads off the HTTP request path.
# Responsibilities: Cache preservation, coalescing, failure cooldown and task cleanup.
# Does not benchmark SQL or publish production activities.

defmodule Pleroma.StatsRefreshLifecycleTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Stats
  alias Pleroma.Stats.NativeProjection

  @cache {Stats, :compatibility_site_stats}
  @owner {Stats, :compatibility_site_stats_owner}
  @weekly {Stats, :weekly_activity}

  setup do
    previous = Enum.map([@cache, @owner, @weekly], &{&1, :persistent_term.get(&1, :absent)})
    Enum.each([@cache, @owner, @weekly], &:persistent_term.erase/1)

    on_exit(fn ->
      Enum.each(previous, fn
        {key, :absent} -> :persistent_term.erase(key)
        {key, value} -> :persistent_term.put(key, value)
      end)
    end)

    :ok
  end

  test "expired reads return immediately and coalesce behind one complete refresh" do
    owner = self()
    old = %{posts: 7, comments: 2}
    fresh = %{posts: 11, comments: 3}
    :persistent_term.put(@cache, {System.monotonic_time(:millisecond) - 1, old})

    with_mock NativeProjection,
      calculate: fn ->
        send(owner, {:calculating, self()})

        receive do
          :release -> {:ok, fresh}
        after
          2_000 -> {:error, :fixture_deadline}
        end
      end do
      assert Stats.get_compatibility_site_stats() == old
      assert_receive {:calculating, worker}, 2_000
      monitor = Process.monitor(worker)

      try do
        for _ <- 1..20, do: assert(Stats.get_compatibility_site_stats() == old)
        refute_receive {:calculating, _}, 30
        send(worker, :release)
        assert_receive {:DOWN, ^monitor, :process, ^worker, :normal}, 2_000
        assert Stats.get_compatibility_site_stats() == fresh
      after
        retire(worker, monitor)
      end
    end
  end

  test "cold reads do not wait for a blocked projection" do
    owner = self()

    with_mock NativeProjection,
      calculate: fn ->
        send(owner, {:calculating, self()})

        receive do
          :release -> {:ok, %{posts: 9}}
        after
          2_000 -> {:error, :fixture_deadline}
        end
      end do
      assert is_map(Stats.get_compatibility_site_stats())
      assert_receive {:calculating, worker}, 2_000
      monitor = Process.monitor(worker)

      try do
        send(worker, :release)
        assert_receive {:DOWN, ^monitor, :process, ^worker, :normal}, 2_000
        assert Stats.get_compatibility_site_stats() == %{posts: 9}
      after
        retire(worker, monitor)
      end
    end
  end

  test "failed refresh preserves the last good counts and applies a retry cooldown" do
    old = %{posts: 17, comments: 4}
    :persistent_term.put(@cache, {System.monotonic_time(:millisecond) - 1, old})

    with_mock NativeProjection, calculate: fn -> {:error, :controlled_projection_failure} end do
      assert capture_log(fn -> assert Stats.refresh_compatibility_site_stats() == old end) =~
               "controlled_projection_failure"

      assert Stats.get_compatibility_site_stats() == old
      assert Stats.refresh_compatibility_site_stats() == old
      assert :meck.num_calls(NativeProjection, :calculate, []) == 1
      assert :persistent_term.get(@owner, nil) == nil
    end
  end

  test "weekly reads remain nonblocking and publish with the completed projection" do
    owner = self()
    old = [%{week: "0", statuses: "7", registrations: "1", logins: "0"}]
    fresh = [%{week: "1", statuses: "9", registrations: "1", logins: "0"}]
    :persistent_term.put(@weekly, {System.monotonic_time(:millisecond) - 1, old})

    with_mock NativeProjection,
      calculate: fn ->
        send(owner, {:calculating, self()})

        receive do
          :release -> {:ok, %{posts: 9, weekly_activity: fresh}}
        after
          2_000 -> {:error, :fixture_deadline}
        end
      end do
      assert Stats.get_weekly_activity() == old
      assert_receive {:calculating, worker}, 2_000
      monitor = Process.monitor(worker)

      try do
        for _ <- 1..20, do: assert(Stats.get_weekly_activity() == old)
        refute_receive {:calculating, _}, 30
        send(worker, :release)
        assert_receive {:DOWN, ^monitor, :process, ^worker, :normal}, 2_000
        assert Stats.get_weekly_activity() == fresh
        assert Stats.get_compatibility_site_stats() == %{posts: 9}
      after
        retire(worker, monitor)
      end
    end
  end

  defp retire(worker, monitor) do
    if Process.alive?(worker), do: Process.exit(worker, :kill)
    Process.demonitor(monitor, [:flush])
  end
end

# end of stats_refresh_lifecycle_test.exs
