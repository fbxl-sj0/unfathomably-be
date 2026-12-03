# Project: Unfathomably native workflow qualification
# File: repository_query_probe_test.exs
# Purpose: Prove query budgets observe actual SQL rather than guessed counts.
# Responsibilities: Positive controls, process isolation and exception cleanup.
# These tests do not qualify application HA or background-worker SQL.

defmodule Pleroma.RepositoryQueryProbeTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Repo
  alias Pleroma.RepositoryQueryProbe

  test "captures actual SQL and preserves the caller result" do
    {result, queries} = RepositoryQueryProbe.capture(fn -> Repo.query!("SELECT 156") end)
    assert result.rows == [[156]]
    assert [%{query: "SELECT 156"}] = queries
  end

  test "does not mistake non-SQL operations for database coverage" do
    assert {:unchanged, []} = RepositoryQueryProbe.capture(fn -> :unchanged end)
  end

  test "excludes another process sharing the sandbox connection" do
    {result, queries} =
      RepositoryQueryProbe.capture(fn ->
        task = Task.async(fn -> Repo.query!("SELECT 1") end)
        Task.await(task)
        Repo.query!("SELECT 2")
      end)

    assert result.rows == [[2]]
    assert [%{query: "SELECT 2"}] = queries
  end

  test "detaches telemetry and preserves an operation exception" do
    assert_raise RuntimeError, "operation failed", fn ->
      RepositoryQueryProbe.capture(fn ->
        Repo.query!("SELECT 3")
        raise "operation failed"
      end)
    end

    refute Enum.any?(:telemetry.list_handlers([:pleroma, :repo, :query]), fn
             %{id: {RepositoryQueryProbe, owner, _}} -> owner == self()
             _ -> false
           end)

    assert {[[4]], [_]} =
             RepositoryQueryProbe.capture(fn -> Repo.query!("SELECT 4").rows end)
  end
end

# end of repository_query_probe_test.exs
