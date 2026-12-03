# Project: Unfathomably account maintenance
# File: note_count_reconciliation_test.exs
# Purpose: Protect public-status recount semantics and concurrent counter updates.
# Responsibilities: Exercise real database rows and deterministic lock contention.
# Production actors, remote federation and timeline publication are not used.

defmodule Pleroma.User.NoteCountReconciliationTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User

  require Pleroma.Constants

  test "recounts every supported public status shape" do
    user = insert(:user, note_count: 99)

    for type <- Pleroma.Constants.status_object_types() do
      insert(:note, user: user, data: %{"type" => type})
    end

    assert {:ok, updated} = User.update_note_count(user)
    assert updated.note_count == length(Pleroma.Constants.status_object_types())
  end

  test "excludes private posts, catalogue records and tombstones" do
    user = insert(:user)
    public = Pleroma.Constants.as_public()
    insert(:note, user: user, data: %{"to" => public, "cc" => []})
    insert(:note, user: user, data: %{"to" => [], "cc" => [public]})
    insert(:note, user: user, data: %{"to" => [], "cc" => []})
    insert(:note, user: user, data: %{"to" => [user.ap_id], "cc" => []})

    for type <- ["Book", "Edition", "EconomicResource", "Tombstone"] do
      insert(:note, user: user, data: %{"type" => type})
    end

    assert {:ok, %{note_count: 2}} = User.update_note_count(user)
  end

  test "uses the locked database identity rather than a stale caller" do
    user = insert(:user)
    insert(:note, user: user)
    stale = %{user | ap_id: "https://stale.example/actor"}
    assert {:ok, %{note_count: 1, ap_id: ap_id}} = User.update_note_count(stale)
    assert ap_id == user.ap_id
  end

  test "preserves an explicit zero and rejects missing accounts" do
    user = insert(:user, note_count: 99)
    insert(:note, user: user)
    assert {:ok, %{note_count: 0}} = User.update_note_count(user, 0)
    Repo.delete!(user)
    assert {:error, :not_found} = User.update_note_count(user)
    assert {:error, :not_found} = User.update_note_count(user, 0)
    assert {:error, :not_found} = User.update_note_count(%User{})
  end

  test "a concurrent Create increment survives a recount" do
    parent = self()
    barrier = make_ref()

    user =
      Sandbox.unboxed_run(Repo, fn ->
        # A recount must change the stored value to expose the overwrite race.
        user = insert(:user, note_count: 99)
        insert(:note, user: user)
        user
      end)

    event = Keyword.get(Repo.config(), :telemetry_prefix, [:pleroma, :repo]) ++ [:query]
    handler = {__MODULE__, barrier}

    :ok =
      :telemetry.attach(
        handler,
        event,
        fn _event, _measurements, metadata, _config ->
          if Process.get(:note_count_test_barrier) == barrier and
               String.contains?(metadata.query, "count(") and
               String.contains?(metadata.query, "objects") and
               user.ap_id in metadata.params do
            send(parent, {:count_read, self()})

            receive do
              {:release_count, ^barrier} -> :ok
            after
              10_000 -> raise "recount test barrier timed out"
            end
          end
        end,
        nil
      )

    reader =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Repo.transaction(fn ->
            Process.put(:note_count_test_barrier, barrier)
            %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
            send(parent, {:reader_backend, pid})
            User.update_note_count(user)
          end)
        end)
      end)

    on_exit(fn ->
      :telemetry.detach(handler)
      if Process.alive?(reader.pid), do: Process.exit(reader.pid, :kill)

      Sandbox.unboxed_run(Repo, fn ->
        Object
        |> where([o], fragment("?->>'actor' = ?", o.data, ^user.ap_id))
        |> Repo.delete_all()

        User |> where([u], u.id == ^user.id) |> Repo.delete_all()
      end)
    end)

    assert_receive {:reader_backend, reader_backend}, 5_000
    assert_receive {:count_read, reader_process}, 5_000

    writer =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Repo.transaction(fn ->
            %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
            send(parent, {:writer_backend, pid})
            insert(:note, user: user)
            result = User.increase_note_count(user)
            send(parent, :writer_finished)
            result
          end)
        end)
      end)

    on_exit(fn ->
      if Process.alive?(writer.pid), do: Process.exit(writer.pid, :kill)
    end)

    assert_receive {:writer_backend, writer_backend}, 5_000
    deadline = System.monotonic_time(:millisecond) + 5_000
    wait_for_writer(reader_backend, writer_backend, deadline)
    send(reader_process, {:release_count, barrier})
    assert {:ok, {:ok, _}} = Task.await(reader, 5_000)
    assert {:ok, {:ok, _}} = Task.await(writer, 5_000)
    assert Sandbox.unboxed_run(Repo, fn -> Repo.get!(User, user.id).note_count end) == 2
  end

  # The old implementation lets the writer finish; the repaired one blocks it
  # on the account row. Observe PostgreSQL rather than assuming a sleep wins.
  defp wait_for_writer(reader, writer, deadline) do
    receive do
      :writer_finished -> :ok
    after
      0 ->
        %{rows: [[blocked]]} =
          Sandbox.unboxed_run(Repo, fn ->
            Repo.query!("SELECT $1::integer = ANY(pg_blocking_pids($2::integer))", [
              reader,
              writer
            ])
          end)

        cond do
          blocked ->
            :ok

          System.monotonic_time(:millisecond) >= deadline ->
            flunk("writer neither completed nor blocked on the recount row")

          true ->
            Process.sleep(10)
            wait_for_writer(reader, writer, deadline)
        end
    end
  end
end

# end of note_count_reconciliation_test.exs
