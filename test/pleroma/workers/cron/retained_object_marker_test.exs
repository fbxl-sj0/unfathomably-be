# Unfathomably BE - retained_object_marker_test.exs
# Tests retention timestamps and real cross-connection row-lock contention.
# Uses only isolated test-database rows; never deletes user content or calls peers.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.RetainedObjectMarkerTest do
  use ExUnit.Case, async: false

  import Ecto.Query
  import ExUnit.CaptureLog
  import Mock

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Workers.Cron.RetainedObjectMarker

  setup do
    # Committed fixtures are required: a second database connection cannot see
    # the normal test sandbox's uncommitted rows. Cleanup names only these IDs.
    :ok = Sandbox.checkout(Repo, sandbox: false)
    old = NaiveDateTime.utc_now() |> NaiveDateTime.add(-86_400) |> NaiveDateTime.truncate(:second)

    objects =
      for _ <- 1..3 do
        Repo.insert!(%Object{
          data: %{"id" => "https://retained.example/" <> Ecto.UUID.generate(), "type" => "Note"},
          inserted_at: old,
          updated_at: old
        })
      end

    ids = Enum.map(objects, & &1.id)

    on_exit(fn ->
      :ok = Sandbox.checkout(Repo, sandbox: false)
      Repo.delete_all(from(object in Object, where: object.id in ^ids))
      Sandbox.checkin(Repo)
    end)

    %{objects: objects, old: old}
  end

  test "an empty candidate set does no work" do
    assert {0, nil} = RetainedObjectMarker.touch([])
  end

  test "touches only selected retained objects without changing content", %{
    objects: [first, second, excluded],
    old: old
  } do
    assert {2, nil} = RetainedObjectMarker.touch([second.id, first.id, first.id])

    for object <- [first, second] do
      current = Repo.get!(Object, object.id)
      assert current.data == object.data
      assert current.inserted_at == old
      assert NaiveDateTime.compare(current.updated_at, old) == :gt
    end

    assert Repo.get!(Object, excluded.id).updated_at == old
  end

  test "server cancellation defers marking and preserves the checked out connection", %{
    objects: [object | _],
    old: old
  } do
    %{rows: [[backend_pid]]} = Repo.query!("SELECT pg_backend_pid()")
    %{rows: [[previous_timeout]]} = Repo.query!("SHOW statement_timeout")

    # The real PostgreSQL statement must cancel before the client budget. Only
    # the expensive UPDATE is substituted; transaction/session handling is real.
    log =
      capture_log(fn ->
        with_mock Repo, [:passthrough],
          update_all: fn _query, _updates, opts ->
            Repo.query!("SELECT pg_sleep(0.1)", [], opts)
            {0, nil}
          end do
          assert {0, nil} = RetainedObjectMarker.touch([object.id], timeout: 20)
        end
      end)

    assert log =~ "marker deferred after database failure: query_canceled"
    assert Repo.query!("SELECT pg_backend_pid()").rows == [[backend_pid]]
    assert Repo.query!("SHOW statement_timeout").rows == [[previous_timeout]]
    assert Repo.get!(Object, object.id).updated_at == old
    assert {1, nil} = RetainedObjectMarker.touch([object.id])
  end

  test "successful nested marking restores the caller's statement timeout", %{
    objects: [object | _]
  } do
    assert {:ok, :restored} =
             Repo.transaction(fn ->
               Repo.query!("SET LOCAL statement_timeout = '3s'")
               assert {1, nil} = RetainedObjectMarker.touch([object.id], timeout: 100)
               assert Repo.query!("SHOW statement_timeout").rows == [["3s"]]
               :restored
             end)
  end

  test "a canceled later batch leaves committed rows marked and stops the page", %{old: old} do
    ids = insert_candidates(1_025, old)
    assert length(Enum.uniq(ids)) == 1_025
    refute Repo.in_transaction?()
    {first_batch, remaining} = Enum.split(ids, 512)
    %{rows: [[backend_pid]]} = Repo.query!("SELECT pg_backend_pid()")

    log =
      with_slow_marker(hd(remaining), fn ->
        capture_log(fn ->
          send(
            self(),
            {:mark_result, RetainedObjectMarker.touch(Enum.reverse(ids), timeout: 1_000)}
          )
        end)
      end)

    assert_received {:mark_result, {512, nil}}
    assert log =~ "marker deferred after database failure: query_canceled"
    assert Repo.query!("SELECT pg_backend_pid()").rows == [[backend_pid]]

    assert Repo.all(
             from(object in Object,
               where: object.id in ^ids and object.updated_at > ^old,
               order_by: object.id,
               select: object.id
             )
           ) == first_batch

    assert {513, nil} = RetainedObjectMarker.touch([hd(remaining) | remaining])
  end

  test "a canceled nested statement preserves the shorter caller timeout", %{
    objects: [object | _],
    old: old
  } do
    log =
      with_slow_marker(object.id, fn ->
        capture_log(fn ->
          assert {:ok, :restored} =
                   Repo.transaction(fn ->
                     Repo.query!("SET LOCAL statement_timeout = '50ms'")
                     assert {0, nil} = RetainedObjectMarker.touch([object.id], timeout: 3_000)
                     assert Repo.query!("SHOW statement_timeout").rows == [["50ms"]]
                     assert Repo.get!(Object, object.id).updated_at == old
                     :restored
                   end)
        end)
      end)

    assert log =~ "marker deferred after database failure: query_canceled"
  end

  test "skips a busy row and revisits it after the writer releases its lock", %{
    objects: [busy, available, _],
    old: old
  } do
    parent = self()

    writer =
      Task.async(fn ->
        :ok = Sandbox.checkout(Repo, sandbox: false)

        result =
          Repo.transaction(fn ->
            Repo.query!("SELECT id FROM objects WHERE id = $1 FOR UPDATE", [busy.id])
            send(parent, :row_locked)

            receive do
              :release_row -> :ok
            after
              5_000 -> raise "test writer was not released"
            end
          end)

        Sandbox.checkin(Repo)
        result
      end)

    try do
      assert_receive :row_locked, 5_000
      # A regressed blocking UPDATE fails quickly rather than hanging the suite.
      Repo.query!("SET lock_timeout = '500ms'")
      assert {1, nil} = RetainedObjectMarker.touch([busy.id, available.id])
      assert Repo.get!(Object, busy.id).updated_at == old
      assert NaiveDateTime.compare(Repo.get!(Object, available.id).updated_at, old) == :gt
    after
      Repo.query!("RESET lock_timeout")
      send(writer.pid, :release_row)
      Task.await(writer, 5_000)
    end

    assert {1, nil} = RetainedObjectMarker.touch([busy.id])
    assert NaiveDateTime.compare(Repo.get!(Object, busy.id).updated_at, old) == :gt
  end

  defp insert_candidates(count, old) do
    candidates =
      for _ <- 1..count do
        %{
          data: %{"id" => "https://retained.example/" <> Ecto.UUID.generate(), "type" => "Note"},
          inserted_at: old,
          updated_at: old
        }
      end

    {^count, marked} = Repo.insert_all(Object, candidates, returning: [:id])
    ids = marked |> Enum.map(& &1.id) |> Enum.sort()

    on_exit(fn ->
      :ok = Sandbox.checkout(Repo, sandbox: false)
      Repo.delete_all(from(object in Object, where: object.id in ^ids))
      Sandbox.checkin(Repo)
    end)

    ids
  end

  defp with_slow_marker(id, function) do
    object = Repo.get!(Object, id)
    name = "slow_retention_" <> Base.encode16(:crypto.strong_rand_bytes(8), case: :lower)

    Repo.query!("""
    CREATE FUNCTION pg_temp.#{name}() RETURNS trigger LANGUAGE plpgsql AS $slow$
    BEGIN
      IF OLD.data->>'id' = TG_ARGV[0] THEN
        PERFORM pg_sleep(2);
      END IF;
      RETURN NEW;
    END;
    $slow$;
    """)

    %{rows: [[create_trigger]]} =
      Repo.query!(
        """
        SELECT format(
          'CREATE TRIGGER #{name} BEFORE UPDATE OF updated_at ON objects
            FOR EACH ROW EXECUTE FUNCTION pg_temp.#{name}(%L)', $1::text)
        """,
        [object.data["id"]]
      )

    Repo.query!(create_trigger)

    try do
      function.()
    after
      Repo.query!("DROP TRIGGER #{name} ON objects")
      Repo.query!("DROP FUNCTION pg_temp.#{name}()")
    end
  end
end

# end of retained_object_marker_test.exs
