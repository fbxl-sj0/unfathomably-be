# Project: Unfathomably compatibility discovery
# File: compatibility_stats_cache_test.exs
# Purpose: Bound aggregate retries without losing the last accurate projection.
# Responsibilities: Failure backoff and nonblocking single-flight regressions.
# Does not benchmark production SQL or change persistent database records.

defmodule Pleroma.CompatibilityStatsCacheTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Stats
  alias Pleroma.Stats.NativeProjection

  @cache_key {Stats, :compatibility_site_stats}
  @lock_key {Stats, :compatibility_site_stats_refresh}

  setup do
    previous = :persistent_term.get(@cache_key, :absent)
    :persistent_term.erase(@cache_key)

    on_exit(fn ->
      if previous == :absent,
        do: :persistent_term.erase(@cache_key),
        else: :persistent_term.put(@cache_key, previous)
    end)

    :ok
  end

  test "failed refresh logs once and backs off repeated requests" do
    with_mock NativeProjection, calculate: fn -> {:error, :query_timeout} end do
      assert capture_log(fn ->
               first = Stats.refresh_compatibility_site_stats()
               assert Stats.get_compatibility_site_stats() == first
             end) =~ "Could not calculate compatibility site stats"

      assert_called_exactly(NativeProjection.calculate(), 1)
      {expires_at, _stats} = :persistent_term.get(@cache_key)
      assert expires_at > System.monotonic_time(:millisecond)
    end
  end

  test "failed refresh preserves the previous exact projection" do
    previous = %{posts: 123, comments: 45, communities: 6}
    :persistent_term.put(@cache_key, {System.monotonic_time(:millisecond) - 1, previous})

    with_mock NativeProjection, calculate: fn -> {:error, :query_timeout} end do
      capture_log(fn -> assert Stats.refresh_compatibility_site_stats() == previous end)
      assert Stats.get_compatibility_site_stats() == previous
      assert_called_exactly(NativeProjection.calculate(), 1)
    end
  end

  test "a concurrent refresh returns stale data without querying or waiting" do
    previous = %{posts: 123, comments: 45, communities: 6}
    :persistent_term.put(@cache_key, {System.monotonic_time(:millisecond) - 1, previous})
    parent = self()

    holder =
      spawn(fn ->
        lock = {@lock_key, self()}
        true = :global.set_lock(lock, [node()], 0)
        send(parent, :refresh_locked)

        receive do
          :release -> :global.del_lock(lock, [node()])
        end
      end)

    monitor = Process.monitor(holder)

    try do
      assert_receive :refresh_locked

      with_mock NativeProjection, calculate: fn -> flunk("duplicate aggregate") end do
        assert Stats.refresh_compatibility_site_stats() == previous
        refute called(NativeProjection.calculate())
      end
    after
      send(holder, :release)
      assert_receive {:DOWN, ^monitor, :process, ^holder, :normal}
    end
  end
end

# end of compatibility_stats_cache_test.exs
