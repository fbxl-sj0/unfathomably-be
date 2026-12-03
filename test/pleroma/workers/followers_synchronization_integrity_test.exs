# Unfathomably follower snapshot integrity
#
# File: followers_synchronization_integrity_test.exs
# Purpose: Prove that delayed follower repair respects current local decisions.
# Responsibilities: Real SQL state/counter checks and separate-connection races.
# This suite does not send production follows or prove remote wire delivery.

defmodule Pleroma.Workers.FollowersSynchronizationIntegrityTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Ecto.Adapters.SQL
  alias Ecto.Adapters.SQL.Sandbox
  alias Ecto.UUID
  alias Pleroma.FollowingRelationship
  alias Pleroma.HTTP
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.FollowersSynchronization
  alias Pleroma.Web.ActivityPub.InternalFetchActor
  alias Pleroma.Web.Endpoint
  alias Pleroma.Workers.FollowersSynchronizationWorker

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([FollowersSynchronization, :enabled], true)
    clear_config([FollowersSynchronization, :managed_origin], Endpoint.url())
    :ok
  end

  test "a recent accepted follow survives an older empty snapshot" do
    context = fixture(:follow_accept)

    assert {:snooze, 600} = synchronize(context, [])
    assert %FollowingRelationship{state: :follow_accept} = relationship(context)
    assert Repo.get!(User, context.follower.id).following_count == 1
  end

  test "a protected follow is rechecked and cleaned after the grace window" do
    context = fixture(:follow_accept)
    assert {:snooze, 600} = synchronize(context, [])
    age_relationship(context)

    assert :ok = synchronize(context, [])
    assert relationship(context) == nil
    assert Repo.get!(User, context.follower.id).following_count == 0
  end

  test "an old accepted follow absent from a verified snapshot is removed" do
    context = fixture(:follow_accept)
    age_relationship(context)

    assert :ok = synchronize(context, [])
    assert relationship(context) == nil
    assert Repo.get!(User, context.follower.id).following_count == 0
    assert Repo.get!(User, context.sender.id).follower_count == 0
  end

  test "a listed pending request is accepted and counters are refreshed" do
    context = fixture(:follow_pending)
    age_relationship(context)

    assert :ok = synchronize(context, [context.follower.ap_id])

    assert %FollowingRelationship{state: :follow_accept, updated_at: updated_at} =
             relationship(context)

    assert NaiveDateTime.diff(NaiveDateTime.utc_now(), updated_at, :second) < 60
    assert Repo.get!(User, context.follower.id).following_count == 1
  end

  test "an unlisted pending request is not removed" do
    context = fixture(:follow_pending)
    age_relationship(context)

    assert :ok = synchronize(context, [])
    assert %FollowingRelationship{state: :follow_pending} = relationship(context)
  end

  test "a snapshot cannot create a relationship with no local request" do
    context = fixture(:follow_pending)
    Repo.delete_all(from(r in FollowingRelationship, where: r.id == ^context.relationship.id))

    assert :ok = synchronize(context, [context.follower.ap_id])
    assert relationship(context) == nil
  end

  test "an acceptance refreshed after selection is not removed" do
    context = fixture(:follow_accept)
    age_relationship(context)

    after_snapshot(
      fn ->
        Repo.update_all(
          from(r in FollowingRelationship, where: r.id == ^context.relationship.id),
          set: [updated_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)]
        )
      end,
      fn ->
        assert {:snooze, 600} = synchronize(context, [])
      end
    )

    assert %FollowingRelationship{state: :follow_accept} = relationship(context)
  end

  test "a pending transition after selection is not removed" do
    context = fixture(:follow_accept)
    age_relationship(context)

    after_snapshot(
      fn ->
        Repo.update_all(
          from(r in FollowingRelationship, where: r.id == ^context.relationship.id),
          set: [state: :follow_pending]
        )
      end,
      fn ->
        assert :ok = synchronize(context, [])
      end
    )

    assert %FollowingRelationship{state: :follow_pending} = relationship(context)
  end

  test "a replacement accepted row survives a stale selected row" do
    context = fixture(:follow_accept)
    age_relationship(context)

    after_snapshot(
      fn ->
        Repo.delete_all(from(r in FollowingRelationship, where: r.id == ^context.relationship.id))

        assert {:ok, _, _} =
                 FollowingRelationship.follow(context.follower, context.sender, :follow_accept)

        age_relationship(%{context | relationship: relationship(context)})
      end,
      fn ->
        assert :ok = synchronize(context, [])
      end
    )

    assert %FollowingRelationship{state: :follow_accept, id: id} = relationship(context)
    refute id == context.relationship.id
  end

  test "a request cancelled after selection is not recreated" do
    context = fixture(:follow_pending)

    after_snapshot(
      fn ->
        Repo.delete_all(from(r in FollowingRelationship, where: r.id == ^context.relationship.id))
      end,
      fn ->
        assert :ok = synchronize(context, [context.follower.ap_id])
      end
    )

    assert relationship(context) == nil
  end

  test "a rejected replacement is not accepted from a stale pending row" do
    context = fixture(:follow_pending)

    after_snapshot(
      fn ->
        Repo.delete_all(from(r in FollowingRelationship, where: r.id == ^context.relationship.id))

        assert {:ok, _, _} =
                 FollowingRelationship.follow(context.follower, context.sender, :follow_pending)

        Repo.update_all(
          from(r in FollowingRelationship,
            where: r.follower_id == ^context.follower.id and r.following_id == ^context.sender.id
          ),
          set: [state: :follow_reject]
        )
      end,
      fn ->
        assert :ok = synchronize(context, [context.follower.ap_id])
      end
    )

    assert %FollowingRelationship{state: :follow_reject, id: id} = relationship(context)
    refute id == context.relationship.id
  end

  test "a digest mismatch leaves all local relationships unchanged" do
    context = fixture(:follow_accept)
    age_relationship(context)

    with_transport(context, [], fn ->
      job = job(context, [context.follower.ap_id])

      assert {:cancel, :invalid_follower_synchronization} =
               FollowersSynchronizationWorker.perform(job)
    end)

    assert %FollowingRelationship{state: :follow_accept} = relationship(context)
  end

  test "foreign collection entries cannot remove local relationships" do
    context = fixture(:follow_accept)
    age_relationship(context)

    assert {:cancel, :invalid_collection} =
             synchronize(context, ["https://other.example/users/foreign"])

    assert %FollowingRelationship{state: :follow_accept} = relationship(context)
  end

  test "snoozed repair remains unique after the former five-minute window" do
    context = fixture(:follow_accept)
    args = job(context, []).args
    assert {:ok, original} = args |> FollowersSynchronizationWorker.new() |> Oban.insert()
    now = DateTime.utc_now()

    Repo.update_all(
      from(j in Oban.Job, where: j.id == ^original.id),
      set: [
        state: "scheduled",
        inserted_at: DateTime.add(now, -900, :second),
        scheduled_at: DateTime.add(now, 600, :second)
      ]
    )

    assert {:ok, duplicate} = args |> FollowersSynchronizationWorker.new() |> Oban.insert()
    assert duplicate.id == original.id
    assert duplicate.conflict?
  end

  test "a concurrent pending transition wins over stale removal" do
    assert :ok = unboxed_race(:follow_accept, [], :follow_pending)
  end

  test "a concurrent rejection wins over stale pending acceptance" do
    assert :ok = unboxed_race(:follow_pending, :listed, :follow_reject)
  end

  defp fixture(state) do
    actor_id = "https://snapshot-peer.example/users/" <> UUID.generate()

    context = %{
      signer: insert(:user),
      follower: insert(:user),
      sender:
        insert(:user, local: false, ap_id: actor_id, follower_address: actor_id <> "/followers")
    }

    assert {:ok, _, _} = FollowingRelationship.follow(context.follower, context.sender, state)
    Map.put(context, :relationship, relationship(context))
  end

  defp relationship(context), do: FollowingRelationship.get(context.follower, context.sender)

  defp age_relationship(context) do
    # Fifteen minutes is safely outside the ten-minute grace window.
    old =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(-900, :second)
      |> NaiveDateTime.truncate(:second)

    Repo.update_all(
      from(r in FollowingRelationship, where: r.id == ^context.relationship.id),
      set: [inserted_at: old, updated_at: old]
    )
  end

  defp job(context, ids) do
    %Oban.Job{
      args: %{
        "actor" => context.sender.ap_id,
        "url" => FollowersSynchronization.synchronization_url(context.sender),
        "digest" => FollowersSynchronization.digest(ids)
      }
    }
  end

  defp synchronize(context, ids) do
    with_transport(context, ids, fn ->
      FollowersSynchronizationWorker.perform(job(context, ids))
    end)
  end

  defp with_transport(context, ids, function) do
    body =
      Jason.encode!(%{
        "type" => "OrderedCollection",
        "totalItems" => length(ids),
        "orderedItems" => ids
      })

    with_mocks [
      {InternalFetchActor, [:passthrough], [get_actor: fn -> context.signer end]},
      {HTTP, [:passthrough],
       [
         get: fn _url, headers, options ->
           assert {"signature", signature} = List.keyfind(headers, "signature", 0)
           assert is_binary(signature)
           assert options[:public_only]
           {:ok, %Tesla.Env{status: 200, body: body}}
         end
       ]}
    ] do
      function.()
    end
  end

  defp after_snapshot(change, function) do
    # Model a committed user action immediately after the actual SELECT.
    # Do not replace its rows or mock the conditional mutation SQL.
    with_mock Repo, [:passthrough],
      all: fn query ->
        rows = :meck.passthrough([query])

        if match?([{%FollowingRelationship{}, %User{}} | _], rows), do: change.()
        rows
      end do
      function.()
    end
  end

  defp unboxed_race(initial, items, next_state) do
    Sandbox.unboxed_run(Repo, fn ->
      context = fixture(initial)
      age_relationship(context)
      ids = if items == :listed, do: [context.follower.ap_id], else: items

      try do
        with_transport(context, ids, fn ->
          parent = self()

          locker =
            Task.async(fn ->
              assert :ok = Sandbox.checkout(Repo, sandbox: false)

              try do
                {:ok, :released} =
                  Repo.transaction(fn ->
                    Repo.update_all(
                      from(r in FollowingRelationship, where: r.id == ^context.relationship.id),
                      set: [
                        state: next_state,
                        updated_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
                      ]
                    )

                    send(parent, {:row_locked, self()})

                    receive do
                      :release -> :released
                    after
                      10_000 -> raise "Reconciliation lock was not released"
                    end
                  end)
              after
                Sandbox.checkin(Repo)
              end
            end)

          assert_receive {:row_locked, locker_pid}, 5_000

          worker =
            Task.async(fn ->
              receive do
                :begin ->
                  assert :ok = Sandbox.checkout(Repo, sandbox: false)

                  try do
                    %{rows: [[pid]]} = SQL.query!(Repo, "SELECT pg_backend_pid()", [])
                    send(parent, {:worker_backend, pid})
                    FollowersSynchronizationWorker.perform(job(context, ids))
                  after
                    Sandbox.checkin(Repo)
                  end
              after
                10_000 -> raise "Reconciliation worker was not started"
              end
            end)

          Mox.allow(Pleroma.UnstubbedConfigMock, parent, worker.pid)
          send(worker.pid, :begin)

          try do
            assert_receive {:worker_backend, pid}, 5_000
            %{rows: [[parent_pid]]} = SQL.query!(Repo, "SELECT pg_backend_pid()", [])
            refute pid == parent_pid
            await_database_lock(pid, System.monotonic_time(:millisecond) + 5_000)
            send(locker_pid, :release)
            assert :ok = Task.await(worker, 10_000)
            Task.await(locker, 10_000)
            assert %FollowingRelationship{state: ^next_state} = relationship(context)
            :ok
          after
            send(locker_pid, :release)
            if Process.alive?(worker.pid), do: Task.shutdown(worker, :brutal_kill)
            if Process.alive?(locker.pid), do: Task.shutdown(locker, :brutal_kill)
          end
        end)
      after
        ids = [context.follower.id, context.sender.id, context.signer.id]

        Repo.delete_all(
          from(r in FollowingRelationship, where: r.follower_id in ^ids or r.following_id in ^ids)
        )

        Enum.each([context.follower, context.sender, context.signer], &User.invalidate_cache/1)
        Repo.delete_all(from(u in User, where: u.id in ^ids))
      end
    end)
  end

  defp await_database_lock(pid, deadline) do
    case SQL.query!(Repo, "SELECT wait_event_type FROM pg_stat_activity WHERE pid = $1", [pid]).rows do
      [["Lock"]] ->
        :ok

      _ ->
        if System.monotonic_time(:millisecond) >= deadline do
          flunk("Separate worker connection never waited on the relationship row lock")
        end

        Process.sleep(20)
        await_database_lock(pid, deadline)
    end
  end
end

# end of followers_synchronization_integrity_test.exs
