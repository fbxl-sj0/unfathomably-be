# Project: Unfathomably cache recovery qualification
# File: cache_recovery_test.exs
# Purpose: Prove recovery drains owners without serializing unrelated loaders.
# Responsibilities: Reentrancy, readiness, stale refill exclusion and dead owners.
# Does not change production caches or prove durable publisher-death recovery.

defmodule Pleroma.CacheRecoveryTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.CacheLock
  alias Pleroma.CacheRecovery

  setup do
    assert :ok = CacheRecovery.recover()
    :ok
  end

  test "recovery waits for the old publisher and holds new loaders behind its clear" do
    parent = self()
    key = "cache-recovery:" <> Ecto.UUID.generate()

    first =
      Task.async(fn ->
        CacheLock.with_key({:recovery_test, key}, fn ->
          send(parent, :old_loader_entered)

          receive do
            :release -> Cachex.put(:user_cache, key, :old)
          end
        end)
      end)

    assert_receive :old_loader_entered
    repair = Task.async(fn -> CacheRecovery.recover() end)

    try do
      assert await_pending()
      refute CacheRecovery.ready?()

      reader =
        Task.async(fn ->
          CacheLock.with_key({:recovery_test, :new}, fn -> Cachex.get(:user_cache, key) end)
        end)

      try do
        send(first.pid, :release)
        assert {:ok, true} = Task.await(first)
        assert :ok = Task.await(repair)
        assert {:ok, nil} = Task.await(reader)
        assert CacheRecovery.ready?()
      after
        Task.shutdown(reader, :brutal_kill)
      end
    after
      send(first.pid, :release)
      Task.shutdown(first, :brutal_kill)
      Task.shutdown(repair, :brutal_kill)
    end
  end

  test "a dead loader releases pending recovery without stranding the barrier" do
    parent = self()

    {owner, monitor} =
      spawn_monitor(fn ->
        CacheLock.with_key({:recovery_test, make_ref()}, fn ->
          send(parent, :owner_entered)

          receive do
            :never -> :unreachable
          end
        end)
      end)

    assert_receive :owner_entered
    repair = Task.async(fn -> CacheRecovery.recover() end)

    try do
      assert await_pending()
      Process.exit(owner, :kill)
      assert_receive {:DOWN, ^monitor, :process, ^owner, :killed}
      assert Task.await(repair) == :ok
      assert CacheRecovery.ready?()
    after
      Process.exit(owner, :kill)
      Task.shutdown(repair, :brutal_kill)
    end
  end

  test "a nested recovery cannot upgrade its loader lease into a deadlock" do
    assert {:error, :cache_recovery_lock_upgrade} =
             CacheLock.with_key({:recovery_test, make_ref()}, fn -> CacheRecovery.recover() end)

    assert CacheRecovery.ready?()
  end

  for failure <- [:error, :exit] do
    test "a #{failure} clear failure retries without peer traffic and holds new loaders" do
      parent = self()
      key = "cache-retry:" <> Ecto.UUID.generate()
      failures = :atomics.new(1, [])
      :atomics.put(failures, 1, 1)
      assert {:ok, true} = Cachex.put(:user_cache, key, :stale)

      with_mock Cachex, [:passthrough],
        clear: fn cache ->
          if cache == :user_cache and :atomics.exchange(failures, 1, 0) == 1 do
            case unquote(failure) do
              :error -> {:error, :temporary_clear_failure}
              :exit -> exit(:temporary_cache_process_exit)
            end
          else
            :meck.passthrough([cache])
          end
        end do
        assert {:error, _reason} = CacheRecovery.recover()
        refute CacheRecovery.ready?()
        %{retry: {token, _timer}} = :sys.get_state(CacheRecovery)

        reader =
          Task.async(fn ->
            CacheLock.with_key({:recovery_retry, key}, fn ->
              send(parent, :retry_reader_entered)
              Cachex.get(:user_cache, key)
            end)
          end)

        try do
          refute_receive :retry_reader_entered, 50
          assert {:ok, nil} = Task.await(reader, 5_000)
          assert_receive :retry_reader_entered
          assert CacheRecovery.ready?()

          # A delayed timer from a completed repair must not start another clear.
          assert {:ok, true} = Cachex.put(:user_cache, key, :fresh)
          send(CacheRecovery, {:retry_recovery, token})
          assert CacheRecovery.ready?()
          assert {:ok, :fresh} = Cachex.get(:user_cache, key)
        after
          :atomics.put(failures, 1, 0)
          Task.shutdown(reader, :brutal_kill)
          assert :ok = CacheRecovery.recover()
        end
      end
    end
  end

  test "recovery casts coalesce behind one failed-clear retry" do
    failures = :atomics.new(1, [])
    attempts = :atomics.new(1, [])
    :atomics.put(failures, 1, 1)

    with_mock Cachex, [:passthrough],
      clear: fn cache ->
        if cache == :user_cache do
          :atomics.add(attempts, 1, 1)

          if :atomics.get(failures, 1) == 1,
            do: {:error, :temporary_clear_failure},
            else: :meck.passthrough([cache])
        else
          :meck.passthrough([cache])
        end
      end do
      try do
        assert {:error, _reason} = CacheRecovery.recover()
        %{retry: {token, timer}} = :sys.get_state(CacheRecovery)
        Enum.each(1..50, fn _ -> GenServer.cast(CacheRecovery, :recover) end)
        refute CacheRecovery.ready?()
        assert :sys.get_state(CacheRecovery).retry == {token, timer}
        assert :atomics.get(attempts, 1) == 1

        :atomics.put(failures, 1, 0)
        send(CacheRecovery, {:retry_recovery, token})
        assert CacheRecovery.ready?()
        assert :atomics.get(attempts, 1) == 2
        send(CacheRecovery, {:retry_recovery, token})
        assert CacheRecovery.ready?()
        assert :atomics.get(attempts, 1) == 2
      after
        :atomics.put(failures, 1, 0)
        assert :ok = CacheRecovery.recover()
      end
    end
  end

  for synchronous <- [false, true] do
    test "a queued repair burst clears caches once with synchronous join #{synchronous}" do
      attempts = :atomics.new(1, [])
      key = "cache-burst:" <> Ecto.UUID.generate()
      assert {:ok, true} = Cachex.put(:user_cache, key, :stale)

      with_mock Cachex, [:passthrough],
        clear: fn cache ->
          if cache == :user_cache, do: :atomics.add(attempts, 1, 1)
          :meck.passthrough([cache])
        end do
        server = Process.whereis(CacheRecovery)
        ready = make_ref()
        repair = make_ref()
        assert :ok = :sys.suspend(server)

        try do
          # Queue the whole wave before the manager runs. Its first cast starts
          # the timer, so the readiness message precedes that timer regardless
          # of machine speed. No sleeps or production timing assumptions.
          Enum.each(1..50, fn _ -> CacheRecovery.request([node()]) end)

          if unquote(synchronous) do
            send(server, {:"$gen_call", {self(), repair}, :recover})
          end

          send(server, {:"$gen_call", {self(), ready}, :ready})
        after
          :sys.resume(server)
        end

        assert_receive {^ready, false}, 1_000

        if unquote(synchronous), do: assert_receive({^repair, :ok}, 1_000)

        assert await_ready()
        assert :atomics.get(attempts, 1) == 1
        assert {:ok, nil} = Cachex.get(:user_cache, key)
      end
    end
  end

  test "manager restart retains an old loader until its stale publish is retired" do
    parent = self()
    key = "cache-restart:" <> Ecto.UUID.generate()
    old_manager = Process.whereis(CacheRecovery)

    loader =
      Task.async(fn ->
        CacheLock.with_key({:recovery_test, key}, fn ->
          send(parent, :restart_loader_entered)

          receive do
            :release -> Cachex.put(:user_cache, key, :old)
          end
        end)
      end)

    assert_receive :restart_loader_entered

    try do
      Process.exit(old_manager, :kill)
      assert await_restarted(old_manager)
      refute CacheRecovery.ready?()
      send(loader.pid, :release)
      assert {:ok, true} = Task.await(loader)
      assert CacheRecovery.ready?()
      assert {:ok, nil} = Cachex.get(:user_cache, key)
    after
      send(loader.pid, :release)
      Task.shutdown(loader, :brutal_kill)
    end
  end

  defp await_ready(remaining \\ 200)
  defp await_ready(0), do: false

  defp await_ready(remaining) do
    if CacheRecovery.ready?() do
      true
    else
      Process.sleep(5)
      await_ready(remaining - 1)
    end
  end

  defp await_restarted(old_manager, remaining \\ 200)
  defp await_restarted(_old_manager, 0), do: false

  defp await_restarted(old_manager, remaining) do
    current = Process.whereis(CacheRecovery)

    if is_pid(current) and current != old_manager do
      true
    else
      Process.sleep(5)
      await_restarted(old_manager, remaining - 1)
    end
  end

  defp await_pending(remaining \\ 200)
  defp await_pending(0), do: false

  defp await_pending(remaining) do
    if CacheRecovery.ready?() do
      Process.sleep(5)
      await_pending(remaining - 1)
    else
      true
    end
  end
end

# end of cache_recovery_test.exs
