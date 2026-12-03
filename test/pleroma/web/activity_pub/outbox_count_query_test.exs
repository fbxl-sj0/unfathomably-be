# Unfathomably ActivityPub
# File: outbox_count_query_test.exs
# Purpose: Prove optional count cancellation does not poison a caller transaction.
# Responsibilities: Real PostgreSQL cancellation, connection identity and budgets.
# Does not contact peers, run migrations or create production data.

defmodule Pleroma.Web.ActivityPub.OutboxCountQueryTest do
  use Pleroma.DataCase

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.RepositoryQueryProbe
  alias Pleroma.Web.ActivityPub.OutboxCountQuery

  defp timeout_ms do
    %{rows: [[timeout]]} =
      Repo.query!("SELECT setting::bigint FROM pg_settings WHERE name = 'statement_timeout'")

    timeout
  end

  test "successful counts restore the existing caller budget" do
    activity = insert(:note_activity)
    query = from(activity in Activity, where: activity.id == ^activity.id)

    assert {:ok, :restored} =
             Repo.transaction(fn ->
               Repo.query!("SELECT set_config('statement_timeout', '2000', true)")
               assert OutboxCountQuery.run(query) == 1
               assert timeout_ms() == 2_000
               :restored
             end)
  end

  test "server cancellation keeps the same connection and parent transaction usable" do
    activity = insert(:note_activity)

    query =
      from(activity in Activity,
        where: activity.id == ^activity.id,
        where: fragment("pg_sleep(?) IS NULL", ^0.2)
      )

    assert {:ok, :usable} =
             Repo.transaction(fn ->
               Repo.query!("SELECT set_config('statement_timeout', '2000', true)")
               %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")

               exception = assert_raise Postgrex.Error, fn -> OutboxCountQuery.run(query, 50) end
               assert exception.postgres.code == :query_canceled
               assert %{rows: [[1]]} = Repo.query!("SELECT 1")
               assert %{rows: [[^pid]]} = Repo.query!("SELECT pg_backend_pid()")
               assert timeout_ms() == 2_000
               :usable
             end)
  end

  test "a shorter existing deadline is never relaxed" do
    activity = insert(:note_activity)

    query =
      from(activity in Activity,
        where: activity.id == ^activity.id,
        where: fragment("pg_sleep(?) IS NULL", ^0.2)
      )

    assert {:ok, :restored} =
             Repo.transaction(fn ->
               Repo.query!("SELECT set_config('statement_timeout', '50', true)")
               exception = assert_raise Postgrex.Error, fn -> OutboxCountQuery.run(query) end
               assert exception.postgres.code == :query_canceled
               assert timeout_ms() == 50
               assert %{rows: [[1]]} = Repo.query!("SELECT 1")
               :restored
             end)
  end

  test "cursor mode counts exact and partial batches without delivering rows" do
    Repo.query!("CREATE TEMP TABLE outbox_batch_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!(
      "INSERT INTO outbox_batch_rows SELECT id FROM generate_series(1, 2053) AS rows(id)"
    )

    actor = %{local: true, note_count: 8_192}

    for expected <- [0, 2_048, 2_053] do
      query = from(row in "outbox_batch_rows", where: row.id <= ^expected)
      assert OutboxCountQuery.run_for_actor(query, actor, nil) == expected
    end

    # Ecto applies pagination inside an aggregate subquery. Preserve that
    # behavior for callers whose selection cannot use the simple cursor form.
    limited = from(row in "outbox_batch_rows", order_by: row.id, limit: 9)
    assert OutboxCountQuery.run_for_actor(limited, actor, nil) == 9
  end

  test "bounded cursor finishes an exact count beyond the aggregate statement limit" do
    Repo.query!("CREATE TEMP TABLE outbox_slow_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!(
      "INSERT INTO outbox_slow_rows SELECT id FROM generate_series(1, 8193) AS rows(id)"
    )

    # There is one slow row at the start of each 2048-row group. Five
    # groups exceed the aggregate limit, but each advance fits its budget.
    query =
      from(row in "outbox_slow_rows",
        where:
          fragment(
            "CASE WHEN mod(?, 2048) = 1 THEN pg_sleep(?) IS NOT NULL ELSE TRUE END",
            row.id,
            ^1.15
          )
      )

    timeout = assert_raise Postgrex.Error, fn -> OutboxCountQuery.run(query) end
    assert timeout.postgres.code == :query_canceled
    assert OutboxCountQuery.run_for_actor(query, %{local: true, note_count: 8_193}, nil) == 8_193
  end

  test "a canceled cursor keeps the same parent connection and caller timeout" do
    activity = insert(:note_activity)

    query =
      from(activity in Activity,
        where: activity.id == ^activity.id,
        where: fragment("pg_sleep(?) IS NULL", ^0.2)
      )

    assert {:ok, :restored} =
             Repo.transaction(fn ->
               Repo.query!("SELECT set_config('statement_timeout', '50', true)")
               %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")

               error =
                 assert_raise Postgrex.Error, fn ->
                   OutboxCountQuery.run_for_actor(query, %{local: true, note_count: 8_192}, nil)
                 end

               assert error.postgres.code == :query_canceled
               assert timeout_ms() == 50
               assert %{rows: [[^pid]]} = Repo.query!("SELECT pg_backend_pid()")

               assert %{rows: [[0]]} =
                        Repo.query!(
                          "SELECT count(*) FROM pg_cursors WHERE name = 'outbox_count_cursor'"
                        )

               :restored
             end)
  end

  test "cursor retains the aggregate budget across two initially slow batches" do
    Repo.query!("CREATE TEMP TABLE outbox_startup_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!(
      "INSERT INTO outbox_startup_rows SELECT id FROM generate_series(1, 8193) AS rows(id)"
    )

    # Two early object lookups can each be slow while the complete plan still
    # fits the existing aggregate budget. This keeps both advances exercised.
    query =
      from(row in "outbox_startup_rows",
        where:
          fragment(
            "CASE WHEN ? IN (1, 2049) THEN pg_sleep(?) IS NOT NULL ELSE TRUE END",
            row.id,
            ^2.15
          )
      )

    assert OutboxCountQuery.run(query) == 8_193
    assert OutboxCountQuery.run_for_actor(query, %{local: true, note_count: 8_193}, nil) == 8_193
  end

  test "two startup advances finish a count whose first ordinary batch would time out" do
    Repo.query!("CREATE TEMP TABLE outbox_split_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!(
      "INSERT INTO outbox_split_rows SELECT id FROM generate_series(1, 12868) AS rows(id)"
    )

    # Two cold object lookups would take more than five seconds together.
    # They can cross a statement boundary with the rest of the rows cheap.
    query =
      from(row in "outbox_split_rows",
        where:
          fragment(
            "CASE WHEN ? IN (1, 1025) THEN pg_sleep(?) IS NOT NULL ELSE TRUE END",
            row.id,
            ^2.6
          )
      )

    {total, queries} =
      RepositoryQueryProbe.capture(fn ->
        OutboxCountQuery.run_for_actor(query, %{local: true, note_count: 12_519}, nil)
      end)

    assert total == 12_868

    assert Enum.take(for(%{query: "MOVE FORWARD " <> command} <- queries, do: command), 2) ==
             ["1024 FROM outbox_count_cursor", "1024 FROM outbox_count_cursor"]
  end

  test "bounds a cold stretch after the initial cursor advances" do
    Repo.query!("CREATE TEMP TABLE outbox_cold_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!(
      "INSERT INTO outbox_cold_rows SELECT id FROM generate_series(1, 8193) AS rows(id)"
    )

    # By the third advance, the initial 2.9-second lookup has used most of
    # the aggregate budget. The next two cold lookups cannot share a MOVE.
    query =
      from(row in "outbox_cold_rows",
        where:
          fragment(
            "CASE WHEN ? = 1 THEN pg_sleep(?) IS NOT NULL WHEN ? IN (2049, 3073) THEN pg_sleep(?) IS NOT NULL ELSE TRUE END",
            row.id,
            ^2.9,
            row.id,
            ^1.25
          )
      )

    assert OutboxCountQuery.run_for_actor(query, %{local: true, note_count: 8_193}, nil) == 8_193
  end

  test "the cursor finishes the exact count near its deadline" do
    Repo.query!("CREATE TEMP TABLE outbox_tail_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!(
      "INSERT INTO outbox_tail_rows SELECT id FROM generate_series(1, 12868) AS rows(id)"
    )

    # The slow lookups leave room for a final short statement but not a full
    # two-second window inside the eight-second count budget.
    query =
      from(row in "outbox_tail_rows",
        where:
          fragment(
            """
            CASE
              WHEN ? = 1 THEN pg_sleep(?) IS NOT NULL
              WHEN ? IN (2049, 4097, 6145, 8193, 10241) THEN pg_sleep(?) IS NOT NULL
              ELSE TRUE
            END
            """,
            row.id,
            ^3.1,
            row.id,
            ^0.55
          )
      )

    {total, queries} =
      RepositoryQueryProbe.capture(fn ->
        OutboxCountQuery.run_for_actor(query, %{local: true, note_count: 12_519}, nil)
      end)

    assert total == 12_868
    advances = for %{query: "MOVE FORWARD " <> command} <- queries, do: command

    assert advances == List.duplicate("1024 FROM outbox_count_cursor", 13)
  end

  test "finishes late cheap advances inside the remaining cursor window" do
    Repo.query!("CREATE TEMP TABLE outbox_tail_rows (id bigint PRIMARY KEY) ON COMMIT DROP")

    Repo.query!("INSERT INTO outbox_tail_rows SELECT generate_series(1, 8193)")

    # Accurate work is cheap after the fourth advance. Delaying those first
    # advances to 6.72 seconds leaves less than the former one-second tail
    # budget once cleanup is reserved.
    query =
      from(row in "outbox_tail_rows",
        where:
          fragment(
            "CASE ? WHEN 1 THEN pg_sleep(2.9) IS NOT NULL WHEN 1025 THEN pg_sleep(1.25) IS NOT NULL WHEN 2049 THEN pg_sleep(1.25) IS NOT NULL WHEN 3073 THEN pg_sleep(1.32) IS NOT NULL WHEN 4097 THEN pg_sleep(0.25) IS NOT NULL ELSE TRUE END",
            row.id
          )
      )

    assert {:ok, :restored} =
             Repo.transaction(fn ->
               before = timeout_ms()
               %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")

               assert OutboxCountQuery.run_for_actor(
                        query,
                        %{local: true, note_count: 8_193},
                        nil
                      ) == 8_193

               assert timeout_ms() == before
               assert %{rows: [[^pid]]} = Repo.query!("SELECT pg_backend_pid()")

               assert %{rows: [[0]]} =
                        Repo.query!(
                          "SELECT count(*) FROM pg_cursors WHERE name = 'outbox_count_cursor'"
                        )

               :restored
             end)
  end
end

# end of outbox_count_query_test.exs
