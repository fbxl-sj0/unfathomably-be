# Project: Unfathomably private qualification
# File: qualification_fixture_reset_test.exs
# Purpose: Prove reset rejection boundaries without executing destructive SQL.
# Responsibilities: Endpoint, real server identity and bounded statement guards.
# Does not reset a running application or open production database connections.

defmodule Pleroma.QualificationFixtureResetTest do
  use ExUnit.Case, async: true

  alias Pleroma.QualificationFixtures

  @repo [hostname: "127.0.0.1", port: 55_432]
  @marker %{"root" => "/var/tmp/private-qa", "database" => "pleroma_test"}
  @tables [["public", "users"], ["public", "objects"], ["public", "activities"]]

  test "rejects production ports and redirected connections" do
    for repo <- [
          Keyword.put(@repo, :port, 5_432),
          Keyword.put(@repo, :hostname, "remote"),
          Keyword.put(@repo, :url, "postgres://elsewhere"),
          Keyword.put(@repo, :socket_dir, "/tmp")
        ] do
      assert_raise ArgumentError, fn -> QualificationFixtures.assert_endpoint!(repo) end
    end
  end

  test "accepts only its actual private writable server" do
    row = [["pleroma_test", "127.0.0.1", 55_432, "/var/tmp/private-qa/pg/data", false]]
    assert QualificationFixtures.assert_server!(row, @marker) == :ok
  end

  test "rejects different data directories and replicas" do
    for row <- [
          [["pleroma_test", "127.0.0.1", 55_432, "/production", false]],
          [["pleroma_test", "127.0.0.1", 55_432, "/var/tmp/private-qa/pg/data", true]]
        ] do
      assert_raise ArgumentError, fn -> QualificationFixtures.assert_server!(row, @marker) end
    end
  end

  test "keeps migration and extension tables protected" do
    for name <- ~w(schema_migrations spatial_ref_sys) do
      assert_raise ArgumentError, fn ->
        QualificationFixtures.statement!(@tables ++ [["public", name]])
      end
    end
  end

  test "refuses unbounded and foreign-schema inventories" do
    assert_raise ArgumentError, fn ->
      QualificationFixtures.statement!(List.duplicate(["public", "users"], 513))
    end

    assert_raise ArgumentError, fn ->
      QualificationFixtures.statement!(@tables ++ [["private", "extra"]])
    end
  end

  test "quotes identifiers without allowing cascade cleanup" do
    sql = QualificationFixtures.statement!(@tables ++ [["public", "odd\"table"]])
    assert sql =~ "\"odd\"\"table\""
    assert String.ends_with?(sql, " RESTART IDENTITY")
    refute sql =~ "CASCADE"
  end
end

# end of qualification_fixture_reset_test.exs
