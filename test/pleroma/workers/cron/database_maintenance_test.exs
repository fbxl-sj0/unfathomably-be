# Unfathomably backend database maintenance
#
# File: database_maintenance_test.exs
#
# Exercise bounded maintenance detection and conservative failure handling.
# These tests never run pg_repack or alter production maintenance artifacts.

defmodule Pleroma.Workers.Cron.DatabaseMaintenanceTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Repo
  alias Pleroma.Workers.Cron.DatabaseMaintenance

  test "ordinary catalogs permit cleanup without requiring the extension" do
    assert DatabaseMaintenance.ready?()
  end

  test "an idle repack session defers cleanup" do
    with_mock Repo, [:passthrough],
      query: fn query, [], opts ->
        assert query =~ "application_name = 'pg_repack'"
        refute query =~ "state = 'active'"
        assert opts[:timeout] == 5_000
        {:ok, %{rows: [["session", "pg_repack"]]}}
      end do
      assert capture_log(fn -> refute DatabaseMaintenance.ready?() end) =~
               "Database cleanup deferred for pg_repack"
    end
  end

  test "an abandoned trigger defers cleanup even without a repack session" do
    with_mock Repo, [:passthrough],
      query: fn query, [], _opts ->
        assert query =~ "pn.nspname = 'repack'"
        assert query =~ "p.proname = 'repack_trigger'"
        assert query =~ "t.tgenabled <> 'D'"
        {:ok, %{rows: [["trigger", "public.activities"]]}}
      end do
      assert capture_log(fn -> refute DatabaseMaintenance.ready?() end) =~ "public.activities"
    end
  end

  test "a catalog query failure defers rather than starting destructive work" do
    with_mock Repo, [:passthrough], query: fn _query, [], _opts -> {:error, :timeout} end do
      assert capture_log(fn -> refute DatabaseMaintenance.ready?() end) =~
               "maintenance state unavailable"
    end
  end

  test "connection checkout failures also defer cleanup" do
    with_mock Repo, [:passthrough],
      query: fn _query, [], _opts -> raise DBConnection.ConnectionError, "pool unavailable" end do
      assert capture_log(fn -> refute DatabaseMaintenance.ready?() end) =~ "pool unavailable"
    end
  end
end

# end of database_maintenance_test.exs
