# Unfathomably BE
# ----------------
#
# File: base_migrator_test.exs
#
# Purpose:
#   Verify clustered background-migrator startup result handling.
#
# Responsibilities:
#   - preserve successful local GenServer starts
#   - accept the distributed-registration winner after a startup race
#   - preserve unrelated startup failures
#
# This file intentionally does NOT run a data migration or touch the database.

defmodule Pleroma.Migrators.Support.BaseMigratorTest do
  use ExUnit.Case, async: true

  alias Pleroma.Migrators.Support.BaseMigrator

  test "accepts the global migrator that won a concurrent startup race" do
    pid = self()

    assert {:ok, ^pid} = BaseMigrator.normalize_start_result({:error, {:already_started, pid}})
  end

  test "preserves successful starts and unrelated failures" do
    pid = self()

    assert {:ok, ^pid} = BaseMigrator.normalize_start_result({:ok, pid})
    assert {:error, :shutdown} = BaseMigrator.normalize_start_result({:error, :shutdown})
  end
end

# end of base_migrator_test.exs
