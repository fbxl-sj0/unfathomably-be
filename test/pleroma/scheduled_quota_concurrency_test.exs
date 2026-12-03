# Unfathomably scheduled_quota_concurrency_test.exs
# Exercise native quota admission on independent PostgreSQL connections.
# A private test trigger pauses writes after validation; it never replaces
# production quota logic. No production schema, timers or users are touched.
defmodule Pleroma.ScheduledQuotaConcurrencyTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.ScheduledActivity
  import Pleroma.Factory

  setup do
    clear_config([ScheduledActivity, :enabled], true)
    clear_config([ScheduledActivity, :daily_user_limit], 100)
    clear_config([ScheduledActivity, :total_user_limit], 100)
    :ok
  end

  defp time(day, date) do
    date |> Date.add(day) |> NaiveDateTime.new!(~T[12:00:00])
  end

  defp install_gate do
    assert [[true]] =
             Repo.query!(
               "SELECT to_regprocedure('unfathomably_test_scheduled_quota_gate()') IS NULL"
             ).rows

    Repo.query!("""
    CREATE FUNCTION unfathomably_test_scheduled_quota_gate() RETURNS trigger
    LANGUAGE plpgsql AS $gate$
    DECLARE key text := NEW.params->>'unfathomably_quota_fixture_gate';
    BEGIN
      IF key IS NOT NULL THEN
        PERFORM pg_advisory_xact_lock(hashtextextended(key, 0));
      END IF;
      RETURN NEW;
    END
    $gate$
    """)

    Repo.query!("""
    CREATE TRIGGER unfathomably_test_scheduled_quota_gate
    BEFORE INSERT OR UPDATE ON scheduled_activities FOR EACH ROW
    EXECUTE FUNCTION unfathomably_test_scheduled_quota_gate()
    """)
  end

  defp wait_for_locks(pids, deadline) do
    count =
      Repo.query!(
        """
        SELECT count(*) FROM pg_stat_activity
        WHERE pid = ANY($1) AND wait_event_type = 'Lock'
          AND cardinality(pg_blocking_pids(pid)) > 0
        """,
        [pids]
      ).rows

    cond do
      count == [[length(pids)]] ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        flunk("Native writers did not reach independent database lock waits")

      true ->
        Process.sleep(10)
        wait_for_locks(pids, deadline)
    end
  end

  defp run_race(kind) do
    Sandbox.unboxed_run(Repo, fn ->
      user = insert(:user)
      date = Date.utc_today()
      gate = "scheduled-quota-fixture:" <> Ecto.UUID.generate()
      params = %{"status" => "Private quota fixture", "unfathomably_quota_fixture_gate" => gate}

      drafts =
        if kind == :reschedule do
          Enum.map([3, 4], fn day ->
            {:ok, draft} =
              ScheduledActivity.create(user, %{params: params, scheduled_at: time(day, date)})

            draft
          end)
        else
          []
        end

      clear_config([ScheduledActivity, :daily_user_limit], if(kind == :total, do: 100, else: 1))
      clear_config([ScheduledActivity, :total_user_limit], if(kind == :total, do: 1, else: 100))
      install_gate()
      parent = self()

      blocker =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Repo.transaction(fn ->
              Repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [gate])
              send(parent, :quota_gate_held)

              receive do
                :release_quota_gate -> :ok
              after
                10_000 -> raise "Quota fixture gate deadline"
              end
            end)
          end)
        end)

      assert_receive :quota_gate_held, 2_000

      tasks =
        Enum.map(0..1, fn index ->
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              [[pid]] = Repo.query!("SELECT pg_backend_pid()").rows
              send(parent, {:quota_writer, pid})

              if kind == :reschedule do
                ScheduledActivity.update(Enum.at(drafts, index), %{scheduled_at: time(2, date)})
              else
                day = if kind == :total, do: 2 + index, else: 2
                ScheduledActivity.create(user, %{params: params, scheduled_at: time(day, date)})
              end
            end)
          end)
        end)

      try do
        pids =
          for _ <- tasks do
            assert_receive {:quota_writer, pid}, 2_000
            pid
          end

        assert length(Enum.uniq(pids)) == 2
        wait_for_locks(pids, System.monotonic_time(:millisecond) + 5_000)
        send(blocker.pid, :release_quota_gate)
        results = Enum.map(tasks, &Task.await(&1, 5_000))
        Task.await(blocker, 5_000)
        assert Enum.count(results, &match?({:ok, %ScheduledActivity{}}, &1)) == 1

        assert [{:error, %Ecto.Changeset{} = rejected}] =
                 Enum.filter(results, &match?({:error, _}, &1))

        expected = if kind == :total, do: "total limit exceeded", else: "daily limit exceeded"
        assert rejected.errors[:scheduled_at] == {expected, []}
        rows = Repo.all(ScheduledActivity.for_user_query(user))
        assert length(rows) == if(kind == :reschedule, do: 2, else: 1)
        # Total admission may legitimately choose either writer's day. Daily
        # admission and rescheduling must leave exactly one on the target day.
        if kind == :total do
          assert NaiveDateTime.to_date(hd(rows).scheduled_at) in [
                   Date.add(date, 2),
                   Date.add(date, 3)
                 ]
        else
          assert Enum.count(rows, &(NaiveDateTime.to_date(&1.scheduled_at) == Date.add(date, 2))) ==
                   1
        end

        assert Enum.sum(
                 Enum.map(rows, &Repo.aggregate(ScheduledActivity.job_query(&1.id), :count))
               ) == length(rows)
      after
        send(blocker.pid, :release_quota_gate)
        Enum.each(tasks, &Task.shutdown(&1, :brutal_kill))
        Task.shutdown(blocker, :brutal_kill)
        Repo.query!("DROP TRIGGER unfathomably_test_scheduled_quota_gate ON scheduled_activities")
        Repo.query!("DROP FUNCTION unfathomably_test_scheduled_quota_gate()")

        for draft <- Repo.all(ScheduledActivity.for_user_query(user)) do
          Repo.delete_all(ScheduledActivity.job_query(draft.id))
          Repo.delete!(draft)
        end

        Repo.delete!(user)
      end
    end)
  end

  @tag :counterfactual
  test "concurrent daily admission has one winning draft and job", do: run_race(:daily)
  @tag :counterfactual
  test "concurrent total admission across days has one winning draft and job",
    do: run_race(:total)

  @tag :counterfactual
  test "concurrent moves into one day preserve the rejected draft and timer",
    do: run_race(:reschedule)
end

# end of scheduled_quota_concurrency_test.exs
