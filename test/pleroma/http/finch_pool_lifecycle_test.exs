# Project: Unfathomably public Finch transport
# File: finch_pool_lifecycle_test.exs
# Purpose: Qualify bounded pool ownership independently of network admission.
# Responsibilities: Saturation, leases, eviction, expiry and owner/manager death.
# Does not connect to an external host or alter production processes.
defmodule Pleroma.HTTP.FinchPoolLifecycleTest do
  use ExUnit.Case, async: false
  import Mock
  alias Pleroma.HTTP.Adapter.FinchPools

  setup do
    start_supervised!({Finch, name: __MODULE__.Client})
    :ok
  end

  test "active pools cannot be evicted to admit another origin" do
    manager = manager(maximum_pools: 1)
    assert {:ok, lease, _tag} = acquire(manager, :one)
    assert {:error, :public_finch_pool_limit} = acquire(manager, :two)
    FinchPools.release(lease, manager)
    assert {:ok, next, _tag} = acquire(manager, :two)
    assert FinchPools.stats(manager) == %{pools: 1, leases: 1}
    FinchPools.release(next, manager)
  end

  test "leases are bounded even within the same pool" do
    manager = manager(maximum_leases: 1)
    assert {:ok, lease, _tag} = acquire(manager, :one)
    assert {:error, :public_finch_lease_limit} = acquire(manager, :one)
    FinchPools.release(lease, manager)
    assert {:ok, next, _tag} = acquire(manager, :one)
    FinchPools.release(next, manager)
  end

  test "failed pool retirement cannot manufacture free capacity" do
    manager = manager(maximum_pools: 1)
    assert {:ok, lease, _tag} = acquire(manager, :one)
    FinchPools.release(lease, manager)
    assert FinchPools.stats(manager) == %{pools: 1, leases: 0}

    with_mock Finch, [:passthrough],
      stop_pool: fn _name, _pool -> exit(:simulated_stop_timeout) end do
      assert {:error, :public_finch_pool_limit} = acquire(manager, :two)
      assert FinchPools.stats(manager) == %{pools: 1, leases: 0}
    end
  end

  test "duplicate release does not underflow the active count" do
    manager = manager()
    assert {:ok, lease, _tag} = acquire(manager, :one)
    FinchPools.release(lease, manager)
    FinchPools.release(lease, manager)
    assert FinchPools.stats(manager) == %{pools: 1, leases: 0}
  end

  test "owner death releases an unconsumed lease" do
    manager = manager()
    parent = self()

    {owner, monitor} =
      spawn_monitor(fn ->
        send(parent, {:leased, acquire(manager, :one)})

        receive do
          :finish -> :ok
        end
      end)

    assert_receive {:leased, {:ok, _lease, _tag}}
    assert FinchPools.stats(manager).leases == 1
    send(owner, :finish)
    assert_receive {:DOWN, ^monitor, :process, ^owner, :normal}
    eventually(fn -> FinchPools.stats(manager).leases == 0 end)
  end

  test "idle cleanup leaves an active stream lease alone" do
    manager = manager(idle_timeout: 10, sweep_interval: 10)
    assert {:ok, lease, tag} = acquire(manager, :one)
    Process.sleep(30)
    assert FinchPools.stats(manager) == %{pools: 1, leases: 1}
    FinchPools.release(lease, manager)
    eventually(fn -> FinchPools.stats(manager).pools == 0 end)
    assert {:error, :not_found} = Finch.get_pool_count(__MODULE__.Client, pool(:one, tag))
  end

  test "an untrappable manager death reaps only its own boot-tagged pool" do
    manager = manager()
    assert {:ok, _lease, tag} = acquire(manager, :one)
    Process.exit(manager, :kill)

    eventually(fn ->
      Finch.get_pool_count(__MODULE__.Client, pool(:one, tag)) == {:error, :not_found}
    end)

    replacement = manager([], :replacement)
    assert {:ok, lease, next_tag} = acquire(replacement, :one)
    refute tag == next_tag
    assert {:ok, 1} = Finch.get_pool_count(__MODULE__.Client, pool(:one, next_tag))
    FinchPools.release(lease, replacement)
  end

  defp manager(options \\ [], id \\ :manager) do
    start_supervised!(%{
      id: id,
      start: {FinchPools, :start_link, [[name: nil] ++ options]},
      restart: :temporary
    })
  end

  defp acquire(manager, tag) do
    FinchPools.acquire(
      __MODULE__.Client,
      pool(tag),
      [size: 1, count: 1, protocols: [:http1]],
      manager
    )
  end

  defp pool(tag, actual_tag \\ nil), do: Finch.Pool.new("http://8.8.8.8", tag: actual_tag || tag)

  defp eventually(check, remaining \\ 50)
  defp eventually(check, 0), do: assert(check.())

  defp eventually(check, remaining) do
    unless check.() do
      Process.sleep(10)
      eventually(check, remaining - 1)
    end
  end
end

# end of finch_pool_lifecycle_test.exs
