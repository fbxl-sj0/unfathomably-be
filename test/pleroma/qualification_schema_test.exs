# Project: Unfathomably private qualification regression
# File: qualification_schema_test.exs
# Purpose: Preserve ownership when schema preparation is called after application boot.
# Responsibilities: Non-writing refusal and successful real schema preparation evidence.
# Does not stop the running repository or bypass private namespace guards.

defmodule Pleroma.QualificationSchemaTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Migrator
  alias Pleroma.QualificationSchema
  alias Pleroma.Repo

  test "private schema preparation is compiled only from test support" do
    source = QualificationSchema.module_info(:compile)[:source] |> List.to_string()

    assert Enum.take(Path.split(source), -3) == [
             "test",
             "support",
             "qualification_schema.ex"
           ]

    refute File.exists?("lib/pleroma/qualification_schema.ex")
  end

  test "schema preparation refuses an already-running application repository" do
    pid = Process.whereis(Repo)
    assert is_pid(pid)

    assert_raise ArgumentError, ~r/requires a stopped application repo/, fn ->
      QualificationSchema.prepare!()
    end

    assert Process.whereis(Repo) == pid
  end

  test "the prepared schema includes the current concurrent-index migration" do
    assert 20_261_010_120_000 in Migrator.migrated_versions(Repo)
  end
end

# end of qualification_schema_test.exs
