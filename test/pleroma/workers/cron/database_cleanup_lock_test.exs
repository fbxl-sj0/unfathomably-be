# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.DatabaseCleanupLockTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Workers.Cron.DatabaseCleanupLock
  alias Pleroma.Workers.Cron.DatabaseMaintenance

  setup_with_mocks [{DatabaseMaintenance, [], [ready?: fn -> true end]}] do
    :ok
  end

  test "external maintenance yields without running the batch or retaining the lock" do
    :meck.expect(DatabaseMaintenance, :ready?, fn -> false end)
    assert :busy = DatabaseCleanupLock.run(fn -> flunk("cleanup ran during repacking") end)

    :meck.expect(DatabaseMaintenance, :ready?, fn -> true end)
    assert {:acquired, :resumed} = DatabaseCleanupLock.run(fn -> :resumed end)
  end

  test "a failed batch releases the runtime lock" do
    assert_raise RuntimeError, "batch failed", fn ->
      DatabaseCleanupLock.run(fn -> raise "batch failed" end)
    end

    assert {:acquired, :resumed} = DatabaseCleanupLock.run(fn -> :resumed end)
  end

  test "returns busy instead of waiting while another cleanup owns the lock" do
    parent = self()

    holder =
      Task.async(fn ->
        DatabaseCleanupLock.run(fn ->
          send(parent, :cleanup_lock_acquired)

          receive do
            :release_cleanup_lock -> :released
          end
        end)
      end)

    assert_receive :cleanup_lock_acquired
    assert :busy = DatabaseCleanupLock.run(fn -> :unexpected end)

    send(holder.pid, :release_cleanup_lock)
    assert {:acquired, :released} = Task.await(holder)
    assert {:acquired, :available} = DatabaseCleanupLock.run(fn -> :available end)
  end
end

# end of database_cleanup_lock_test.exs
