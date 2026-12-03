# Unfathomably BE - service_actor_conflict_test.exs
# Tests internal actor recovery without aborting caller transactions.
# Covers raced lookup, stale hidden aliases and protection of visible users;
# does not authenticate remote actors or change production identities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.ServiceActorConflictTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Repo
  alias Pleroma.User

  import Mock
  import Pleroma.Factory

  # Scheduling budget for real database sessions, not a race-winning delay.
  @race_timeout 15_000

  test "a first signing actor can be created without a caller transaction" do
    Sandbox.unboxed_run(Repo, fn ->
      nickname = "service-#{Ecto.UUID.generate()}"
      uri = "https://service.example/actors/#{nickname}"

      try do
        refute Repo.in_transaction?()
        actor = User.get_or_create_service_actor_by_ap_id(uri, nickname)
        assert %User{local: true, invisible: true, actor_type: "Application"} = actor
        assert actor.ap_id == uri
        assert is_binary(actor.keys)
        assert {:ok, _key} = User.public_key(actor)
        assert User.get_or_create_service_actor_by_ap_id(uri, nickname).id == actor.id
        assert %{rows: [[1]]} = Repo.query!("SELECT 1")
      after
        Repo.delete_all(from(user in User, where: user.ap_id == ^uri))
      end
    end)
  end

  test "a standalone stale URI lookup recovers without a savepoint" do
    Sandbox.unboxed_run(Repo, fn ->
      nickname = "service-#{Ecto.UUID.generate()}"
      uri = "https://service.example/actors/#{nickname}"

      try do
        refute Repo.in_transaction?()
        original = User.get_or_create_service_actor_by_ap_id(uri, nickname)
        assert %User{} = original

        with_mock User, [:passthrough], get_cached_by_ap_id: fn ^uri -> nil end do
          recovered = User.get_or_create_service_actor_by_ap_id(uri, nickname)
          assert recovered.id == original.id
          assert_same_key(recovered, original)
          assert %{rows: [[1]]} = Repo.query!("SELECT 1")
        end
      after
        Repo.delete_all(from(user in User, where: user.ap_id == ^uri))
      end
    end)
  end

  test "a new service actor remains owned by its caller transaction" do
    nickname = "service-#{Ecto.UUID.generate()}"
    uri = "https://service.example/actors/#{nickname}"

    assert {:error, :discard_actor} =
             Repo.transaction(fn ->
               assert %User{} = User.get_or_create_service_actor_by_ap_id(uri, nickname)
               assert %{rows: [[1]]} = Repo.query!("SELECT 1")
               Repo.rollback(:discard_actor)
             end)

    refute Repo.get_by(User, ap_id: uri)
  end

  test "a stale URI lookup recovers the existing actor inside a transaction" do
    nickname = "service-#{Ecto.UUID.generate()}"
    uri = "https://service.example/actors/#{nickname}"

    original =
      insert(:user,
        nickname: nickname,
        ap_id: uri,
        local: true,
        invisible: true,
        actor_type: "Application"
      )

    with_mock User, [:passthrough], get_cached_by_ap_id: fn ^uri -> nil end do
      assert {:ok, recovered_id} =
               Repo.transaction(fn ->
                 recovered = User.get_or_create_service_actor_by_ap_id(uri, nickname)
                 assert %User{} = recovered
                 assert_same_key(recovered, original)
                 assert %{rows: [[1]]} = Repo.query!("SELECT 1")
                 recovered.id
               end)

      assert recovered_id == original.id
    end
  end

  test "a stale hidden service nickname is repaired without poisoning its caller transaction" do
    nickname = "service-#{Ecto.UUID.generate()}"

    original =
      insert(:user,
        nickname: nickname,
        ap_id: "https://old.example/#{nickname}",
        local: true,
        invisible: true,
        actor_type: "Application"
      )

    uri = "https://service.example/actors/#{nickname}"

    assert {:ok, recovered_id} =
             Repo.transaction(fn ->
               recovered = User.get_or_create_service_actor_by_ap_id(uri, nickname)
               assert %User{local: true, invisible: true, actor_type: "Application"} = recovered
               assert recovered.ap_id == uri
               assert_same_key(recovered, original)
               assert %{rows: [[1]]} = Repo.query!("SELECT 1")
               recovered.id
             end)

    assert recovered_id == original.id
  end

  test "a visible account cannot be converted into an internal actor by nickname" do
    nickname = "visible-#{Ecto.UUID.generate()}"
    original = insert(:user, nickname: nickname, local: true, invisible: false)
    uri = "https://service.example/actors/#{nickname}"

    assert {:ok, nil} =
             Repo.transaction(fn ->
               result = User.get_or_create_service_actor_by_ap_id(uri, nickname)
               assert %{rows: [[1]]} = Repo.query!("SELECT 1")
               result
             end)

    current = Repo.get!(User, original.id)
    assert current.ap_id == original.ap_id
    refute current.invisible
    assert current.actor_type == original.actor_type
    assert_same_key(current, original)
  end

  test "a remotely owned nickname cannot be claimed by internal actor repair" do
    nickname = "remote-#{Ecto.UUID.generate()}@remote.example"
    original = insert(:user, nickname: nickname, local: false, invisible: true)
    uri = "https://service.example/actors/remote-recovery"

    assert {:ok, nil} =
             Repo.transaction(fn ->
               result = User.get_or_create_service_actor_by_ap_id(uri, nickname)
               assert %{rows: [[1]]} = Repo.query!("SELECT 1")
               result
             end)

    current = Repo.get!(User, original.id)
    refute current.local
    assert current.ap_id == original.ap_id
    assert current.actor_type == original.actor_type
    assert_same_key(current, original)
  end

  test "independent signing sessions converge without database uniqueness errors" do
    assert_service_actor_race(false)
  end

  test "concurrent caller transactions wait for and reuse the committed signing actor" do
    assert_service_actor_race(true)
  end

  test "a raced visible URI cannot redirect an existing hidden nickname" do
    nickname = "service-#{Ecto.UUID.generate()}"
    uri = "https://service.example/actors/raced-#{Ecto.UUID.generate()}"
    barrier = make_ref()

    hidden =
      Sandbox.unboxed_run(Repo, fn ->
        insert(:user, nickname: nickname, local: true, invisible: true)
      end)

    handler = attach_service_actor_barriers(barrier, uri, false)

    task =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Process.put(:service_actor_race, barrier)
          %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
          Process.put(:service_actor_backend, backend)

          Repo.transaction(fn ->
            actor = User.get_or_create_service_actor_by_ap_id(uri, nickname)
            assert %{rows: [[1]]} = Repo.query!("SELECT 1")
            actor
          end)
        end)
      end)

    try do
      assert_receive {:service_actor_missing, ^barrier, caller, _backend}, @race_timeout

      # Another SQL session claims the URI after the service lookup returned
      # no row. A self-mock cannot reproduce this database visibility boundary.
      visible =
        Sandbox.unboxed_run(Repo, fn ->
          insert(:user, ap_id: uri, local: true, invisible: false)
        end)

      send(caller, {:release_service_actor_lookup, barrier})
      assert {:ok, nil} = Task.await(task, @race_timeout)

      {current_hidden, current_visible} =
        Sandbox.unboxed_run(Repo, fn ->
          {Repo.get!(User, hidden.id), Repo.get!(User, visible.id)}
        end)

      assert current_hidden.ap_id == hidden.ap_id
      assert_same_key(current_hidden, hidden)
      refute current_visible.invisible
      assert_same_key(current_visible, visible)
    after
      if Process.alive?(task.pid), do: Task.shutdown(task, :brutal_kill)
      :telemetry.detach(handler)
      delete_service_actor_fixture(uri, nickname)
    end
  end

  defp assert_service_actor_race(transactional?) do
    barrier = make_ref()
    nickname = "service-#{Ecto.UUID.generate()}"
    uri = "https://service.example/actors/#{nickname}"
    handler = attach_service_actor_barriers(barrier, uri, transactional?)

    tasks =
      for _ <- 1..2 do
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Process.put(:service_actor_race, barrier)
            %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
            Process.put(:service_actor_backend, backend)

            create = fn ->
              actor = User.get_or_create_service_actor_by_ap_id(uri, nickname)
              assert %{rows: [[1]]} = Repo.query!("SELECT 1")
              actor
            end

            if transactional?, do: Repo.transaction(create), else: {:ok, create.()}
          end)
        end)
      end

    try do
      assert_receive {:service_actor_missing, ^barrier, first, first_backend}, @race_timeout
      assert_receive {:service_actor_missing, ^barrier, second, second_backend}, @race_timeout
      refute first_backend == second_backend
      assert MapSet.new([first, second]) == MapSet.new(Enum.map(tasks, & &1.pid))
      send(first, {:release_service_actor_lookup, barrier})
      send(second, {:release_service_actor_lookup, barrier})

      if transactional? do
        assert_receive {:service_actor_insert_held, ^barrier, holder}, @race_timeout

        {reader, writer} =
          if holder == first,
            do: {first_backend, second_backend},
            else: {second_backend, first_backend}

        wait_for_service_actor_lock(
          reader,
          writer,
          System.monotonic_time(:millisecond) + @race_timeout
        )

        send(holder, {:release_service_actor_insert, barrier})
      end

      actors =
        Enum.map(tasks, fn task ->
          assert {:ok, %User{local: true, invisible: true, actor_type: "Application"} = actor} =
                   Task.await(task, @race_timeout)

          actor
        end)

      assert [winner] = Enum.uniq_by(actors, & &1.id)
      Enum.each(actors, &assert_same_key(&1, winner))

      counts =
        for _ <- 1..2 do
          assert_receive {:service_actor_insert, ^barrier, query, failed, rows}, @race_timeout
          refute failed
          assert String.contains?(query, "ON CONFLICT DO NOTHING")
          rows
        end

      assert Enum.sort(counts) == [0, 1]

      Sandbox.unboxed_run(Repo, fn ->
        assert Repo.aggregate(from(user in User, where: user.ap_id == ^uri), :count) == 1
        cached = User.get_cached_by_ap_id(uri)
        assert cached.id == winner.id
        assert_same_key(cached, winner)
      end)
    after
      Enum.each(tasks, fn task ->
        if Process.alive?(task.pid), do: Task.shutdown(task, :brutal_kill)
      end)

      :telemetry.detach(handler)
      delete_service_actor_fixture(uri, nickname)
    end
  end

  defp attach_service_actor_barriers(barrier, uri, hold_insert?) do
    parent = self()
    event = Keyword.get(Repo.config(), :telemetry_prefix, [:pleroma, :repo]) ++ [:query]
    handler = {__MODULE__, barrier}

    :ok =
      :telemetry.attach(
        handler,
        event,
        fn _event, _measurements, metadata, _config ->
          if Process.get(:service_actor_race) == barrier and uri in (metadata.params || []) do
            cond do
              String.contains?(metadata.query, "FROM \"users\"") and
                match?({:ok, %{rows: []}}, metadata.result) and
                  not Process.get(:service_actor_lookup_released, false) ->
                Process.put(:service_actor_lookup_released, true)

                send(
                  parent,
                  {:service_actor_missing, barrier, self(), Process.get(:service_actor_backend)}
                )

                receive do
                  {:release_service_actor_lookup, ^barrier} -> :ok
                after
                  @race_timeout -> raise "service actor lookup barrier timed out"
                end

              String.contains?(metadata.query, "INSERT INTO \"users\"") ->
                rows =
                  case metadata.result do
                    {:ok, %{num_rows: count}} -> count
                    _ -> nil
                  end

                send(
                  parent,
                  {:service_actor_insert, barrier, metadata.query,
                   match?({:error, _}, metadata.result), rows}
                )

                if hold_insert? and rows == 1 do
                  send(parent, {:service_actor_insert_held, barrier, self()})

                  receive do
                    {:release_service_actor_insert, ^barrier} -> :ok
                  after
                    @race_timeout -> raise "service actor insert barrier timed out"
                  end
                end

              true ->
                :ok
            end
          end
        end,
        nil
      )

    handler
  end

  defp delete_service_actor_fixture(uri, nickname) do
    Sandbox.unboxed_run(Repo, fn ->
      query = from(user in User, where: user.ap_id == ^uri or user.nickname == ^nickname)
      Enum.each(Repo.all(query), &User.invalidate_cache/1)
      Repo.delete_all(query)
    end)
  end

  # Observe PostgreSQL's lock graph; elapsed time alone is not proof that the
  # losing session waited for the uncommitted actor instead of racing a cache.
  defp wait_for_service_actor_lock(reader, writer, deadline) do
    %{rows: [[blocked]]} =
      Sandbox.unboxed_run(Repo, fn ->
        Repo.query!("SELECT $1::integer = ANY(pg_blocking_pids($2::integer))", [reader, writer])
      end)

    cond do
      blocked ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        flunk("service actor insert did not block on the winning transaction")

      true ->
        Process.sleep(10)
        wait_for_service_actor_lock(reader, writer, deadline)
    end
  end

  defp assert_same_key(left, right) do
    assert :crypto.hash(:sha256, left.keys) == :crypto.hash(:sha256, right.keys)
  end
end

# end of service_actor_conflict_test.exs
