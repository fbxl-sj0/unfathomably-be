# Unfathomably local group admission concurrency
# File: local_group_creation_race_test.exs
# Purpose: Prove competing creators serialize before allocating the final group.
# Responsibilities: Separate PostgreSQL connections, bounded lock proof and fixture cleanup.
# This suite does not create production data or prove protocol publication.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.LocalGroupCreationRaceTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Keys
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Workers.LocalGroupSetupWorker

  # Observation is shorter than the transaction handshake so a missing lock
  # fails its actual invariant before the holder times out.
  @lock_wait_ms 5_000
  @handshake_wait_ms 15_000
  @lock_poll_ms 10

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :max_owned_groups], 1)
    :ok
  end

  test "only one connection can allocate the last owned local group" do
    with_committed_owner(fn owner, prefix ->
      test_pid = self()

      with_mock Keys, [:passthrough],
        generate_rsa_pem: fn ->
          hold_first_constructor(test_pid)
          {:ok, owner.keys}
        end do
        holder = create_task(owner, prefix <> " holder", :holder, test_pid)

        try do
          assert_receive {:constructor_held, holder_pid, holder_backend, true}, @lock_wait_ms
          waiter = create_task(owner, prefix <> " waiter", :waiter, test_pid)

          try do
            assert_receive {:creation_started, :waiter, waiter_backend}, @lock_wait_ms
            assert_blocked_by(waiter_backend, holder_backend)
            refute_receive :waiter_allocated_keys, 0
            send(holder_pid, :release_constructor)

            assert {:ok, group} = Task.await(holder, @handshake_wait_ms)

            assert {:error, {:group_limit_reached, 1}} =
                     Task.await(waiter, @handshake_wait_ms)

            assert_owned_result(owner, group, prefix)
            refute_receive :waiter_allocated_keys, 0
          after
            Task.shutdown(waiter, :brutal_kill)
          end
        after
          Task.shutdown(holder, :brutal_kill)
        end
      end
    end)
  end

  defp hold_first_constructor(test_pid) do
    if Process.get(:group_creation_role) == :holder do
      %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
      send(test_pid, {:constructor_held, self(), backend, Repo.in_transaction?()})

      receive do
        :release_constructor -> :ok
      after
        @handshake_wait_ms -> raise "group constructor handshake timed out"
      end
    else
      send(test_pid, :waiter_allocated_keys)
    end
  end

  defp create_task(owner, title, role, test_pid) do
    Task.async(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Process.put(:group_creation_role, role)
        %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
        send(test_pid, {:creation_started, role, backend})

        create_group(owner, title)
      end)
    end)
  end

  defp assert_owned_result(owner, group, prefix) do
    assert Repo.aggregate(groups_named(prefix), :count, :id) == 1
    assert GroupMembership.owner?(group, owner)

    assert %FollowingRelationship{state: :follow_accept} =
             FollowingRelationship.get(owner, group)

    assert Repo.get(User, owner.id).following_count == 1
    assert Repo.get(User, group.id).follower_count == 1

    assert [%Oban.Job{args: args, state: "available"}] = Repo.all(setup_jobs(owner))
    assert args["group_id"] == group.id
    assert args["owner_id"] == owner.id
    assert args["op"] == "setup_group"
  end

  defp with_committed_owner(operation) do
    suffix = Ecto.UUID.generate() |> String.replace("-", "")
    prefix = "group race #{suffix}"

    owner =
      Sandbox.unboxed_run(Repo, fn ->
        nickname = "group_race_#{suffix}"

        insert(:user,
          nickname: nickname,
          email: "#{suffix}@example.com",
          ap_id: "http://localhost:4001/users/#{nickname}",
          follower_address: "http://localhost:4001/users/#{nickname}/followers",
          following_address: "http://localhost:4001/users/#{nickname}/following"
        )
      end)

    # Committed rows let independent connections observe each other. Cleanup
    # belongs to ExUnit as well as task shutdown so failed assertions cannot
    # leave an allocated actor in the reusable private database.
    on_exit(fn -> delete_committed_owner(owner, prefix) end)

    try do
      Sandbox.unboxed_run(Repo, fn -> operation.(owner, prefix) end)
    after
      delete_committed_owner(owner, prefix)
    end
  end

  defp delete_committed_owner(owner, prefix) do
    Sandbox.unboxed_run(Repo, fn ->
      group_ids = Repo.all(from(group in groups_named(prefix), select: group.id))
      actor_ids = [owner.id | group_ids]

      Repo.delete_all(setup_jobs(owner))

      Repo.delete_all(
        from(row in FollowingRelationship,
          where: row.follower_id in ^actor_ids or row.following_id in ^actor_ids
        )
      )

      Repo.delete_all(
        from(row in GroupMembership,
          where: row.account_id in ^actor_ids or row.group_id in ^actor_ids
        )
      )

      Enum.each(actor_ids, &invalidate_actor/1)

      Repo.delete_all(from(actor in User, where: actor.id in ^actor_ids))
    end)
  end

  defp create_group(owner, title) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      FederatedTarget.create_local_group(owner, %{"display_name" => title})
    end)
  end

  defp invalidate_actor(actor_id) do
    case Repo.get(User, actor_id) do
      %User{} = actor -> User.invalidate_cache(actor)
      nil -> :ok
    end
  end

  defp setup_jobs(owner) do
    # Oban normalizes module names when casting the worker field. Use that
    # same changeset rather than guessing the persisted string representation.
    job = LocalGroupSetupWorker.new(%{})
    worker = Ecto.Changeset.get_field(job, :worker)

    from(job in Oban.Job,
      where:
        job.worker == ^worker and
          fragment("?->>'owner_id' = ?", job.args, ^to_string(owner.id))
    )
  end

  defp groups_named(prefix) do
    from(group in User,
      where: group.actor_type == "Group" and like(group.name, ^(prefix <> "%"))
    )
  end

  defp assert_blocked_by(waiter, holder) do
    deadline = System.monotonic_time(:millisecond) + @lock_wait_ms
    wait_for_blocker(waiter, holder, deadline)
  end

  defp wait_for_blocker(waiter, holder, deadline) do
    %{rows: [[blocked]]} = Repo.query!("SELECT $1 = ANY(pg_blocking_pids($2))", [holder, waiter])

    if blocked do
      :ok
    else
      assert System.monotonic_time(:millisecond) < deadline,
             "expected PostgreSQL backend #{waiter} to wait for #{holder}"

      Process.sleep(@lock_poll_ms)
      wait_for_blocker(waiter, holder, deadline)
    end
  end
end

# end of local_group_creation_race_test.exs
