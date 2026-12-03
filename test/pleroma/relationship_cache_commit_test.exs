# Project: Unfathomably relationship cache contracts
# File: relationship_cache_commit_test.exs
# Purpose: Exercise real SQL policy/following mutations against cache lifecycle.
# Responsibilities: Commit, rollback, refill/cascade races, deadlines and errors.
# This file does not create production follows or claim distributed coherence.

defmodule Pleroma.RelationshipCacheCommitTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Pleroma.CacheLock
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship

  setup do
    source = insert(:user)
    target = insert(:user)
    %{source: source, target: target}
  end

  for type <- [:block, :mute] do
    @relationship_type type
    @tag native_148_baseline: true
    test "direct #{@relationship_type} mutation invalidates a warm empty projection", context do
      assert policy(context.source, @relationship_type) == []

      assert {:ok, _relationship} =
               UserRelationship.create(@relationship_type, context.source, context.target)

      assert policy(context.source, @relationship_type) == [context.target.ap_id]
    end

    test "#{@relationship_type} transaction-local reads see their changes without replacing the shared policy",
         context do
      assert policy(context.source, @relationship_type) == []

      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _relationship} =
                          UserRelationship.create(
                            @relationship_type,
                            context.source,
                            context.target
                          )

                 assert policy(context.source, @relationship_type) == [context.target.ap_id]

                 assert {:ok, []} =
                          Cachex.get(:user_cache, policy_key(context.source, @relationship_type))

                 Repo.rollback(:fixture_rollback)
               end)

      assert policy(context.source, @relationship_type) == []
    end

    test "#{@relationship_type} cold reads inside a transaction never enter the shared cache",
         context do
      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _relationship} =
                          UserRelationship.create(
                            @relationship_type,
                            context.source,
                            context.target
                          )

                 assert policy(context.source, @relationship_type) == [context.target.ap_id]

                 assert {:ok, nil} =
                          Cachex.get(:user_cache, policy_key(context.source, @relationship_type))

                 Repo.rollback(:fixture_rollback)
               end)
    end

    test "direct #{@relationship_type} deletion invalidates a warm target projection", context do
      UserRelationship.create(@relationship_type, context.source, context.target)
      assert policy(context.source, @relationship_type) == [context.target.ap_id]

      assert {:ok, _relationship} =
               UserRelationship.delete(@relationship_type, context.source, context.target)

      assert policy(context.source, @relationship_type) == []
    end

    test "failed #{@relationship_type} creation does not evict committed policy", context do
      assert policy(context.source, @relationship_type) == []

      assert {:error, %Ecto.Changeset{}} =
               UserRelationship.create(@relationship_type, context.source, context.source)

      assert {:ok, []} = Cachex.get(:user_cache, policy_key(context.source, @relationship_type))
    end

    test "rolled back #{@relationship_type} deletion preserves the warm committed target",
         context do
      UserRelationship.create(@relationship_type, context.source, context.target)
      assert policy(context.source, @relationship_type) == [context.target.ap_id]

      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 UserRelationship.delete(@relationship_type, context.source, context.target)
                 assert policy(context.source, @relationship_type) == []

                 assert {:ok, [target]} =
                          Cachex.get(:user_cache, policy_key(context.source, @relationship_type))

                 assert target == context.target.ap_id
                 Repo.rollback(:fixture_rollback)
               end)

      assert policy(context.source, @relationship_type) == [context.target.ap_id]
    end

    test "successful no-op #{@relationship_type} deletion repairs a stale warm projection",
         context do
      {:ok, relationship} =
        UserRelationship.create(@relationship_type, context.source, context.target)

      assert policy(context.source, @relationship_type) == [context.target.ap_id]
      Repo.delete!(relationship)

      assert {:ok, nil} =
               UserRelationship.delete(@relationship_type, context.source, context.target)

      assert policy(context.source, @relationship_type) == []
    end
  end

  @tag native_148_baseline: true
  test "following reads inside a transaction bypass a warm pre-transaction projection", context do
    before = User.following(context.source)
    {:ok, cached_before} = Cachex.get(:following_cache, following_key(context.source))

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               insert_follow(context.source, context.target)
               assert context.target.follower_address in User.following(context.source)

               assert {:ok, ^cached_before} =
                        Cachex.get(:following_cache, following_key(context.source))

               Repo.rollback(:fixture_rollback)
             end)

    assert User.following(context.source) == before
  end

  @tag native_148_baseline: true
  test "physical-target cleanup waits for a pending refill whose key was not warm", context do
    UserRelationship.create_block(context.source, context.target)
    parent = self()
    gate = :atomics.new(1, [])

    # Gate the external SQL call. Mocking User's own helper would not intercept
    # the local call from its cache loader and could manufacture a timeout.
    with_mock Repo, [:passthrough],
      all: fn query ->
        targets = :meck.passthrough([query])

        if targets == [context.target.ap_id] and :atomics.compare_exchange(gate, 1, 0, 1) == :ok do
          send(parent, {:policy_loaded, self(), targets})

          receive do
            :publish_policy -> :ok
          after
            5_000 -> raise "policy release timeout"
          end
        end

        targets
      end do
      reader = Task.async(fn -> User.cached_blocked_users_ap_ids(context.source) end)
      assert_receive {:policy_loaded, loader_pid, targets}, 2_000
      assert targets == [context.target.ap_id]

      writer =
        Task.async(fn ->
          Repo.delete!(context.target)
          result = User.invalidate_relationship_target_cache(context.target.ap_id)
          send(parent, {:cleanup_finished, self()})
          result
        end)

      try do
        assert wait_until(fn -> User.get_by_id(context.target.id) == nil end)
        writer_pid = writer.pid

        assert wait_until(fn ->
                 receive do
                   {:cleanup_finished, ^writer_pid} -> true
                 after
                   0 -> waiting_on_cache_lock?(writer_pid)
                 end
               end)

        send(loader_pid, :publish_policy)
        assert Task.await(reader) == [context.target.ap_id]
        assert :ok = Task.await(writer)
        assert User.cached_blocked_users_ap_ids(context.source) == []
      after
        send(loader_pid, :publish_policy)
        Task.shutdown(reader, :brutal_kill)
        Task.shutdown(writer, :brutal_kill)
      end
    end
  end

  test "repeated policy writes coalesce one eviction at the outer commit", context do
    assert User.cached_muted_users_ap_ids(context.source) == []
    parent = self()
    key = policy_key(context.source, :mute)

    with_mock Cachex, [:passthrough],
      del: fn cache, deleted_key ->
        if cache == :user_cache and deleted_key == key, do: send(parent, :policy_evicted)
        :meck.passthrough([cache, deleted_key])
      end do
      assert {:ok, :done} =
               Repo.transaction(fn ->
                 UserRelationship.create_mute(
                   context.source,
                   context.target,
                   DateTime.add(DateTime.utc_now(), 5)
                 )

                 UserRelationship.create_mute(
                   context.source,
                   context.target,
                   DateTime.add(DateTime.utc_now(), 10)
                 )

                 refute_received :policy_evicted
                 :done
               end)

      assert_received :policy_evicted
      refute_received :policy_evicted
    end
  end

  test "expired mutes are absent before an expiration worker runs", context do
    UserRelationship.create_mute(
      context.source,
      context.target,
      DateTime.add(DateTime.utc_now(), -1)
    )

    assert User.cached_muted_users_ap_ids(context.source) == []
  end

  test "mute cache lifetime respects the earliest active deadline", context do
    other = insert(:user)

    UserRelationship.create_mute(
      context.source,
      context.target,
      DateTime.add(DateTime.utc_now(), 5)
    )

    UserRelationship.create_mute(context.source, other)

    assert Enum.sort(User.cached_muted_users_ap_ids(context.source)) ==
             Enum.sort([context.target.ap_id, other.ap_id])

    assert {:ok, ttl} = Cachex.ttl(:user_cache, policy_key(context.source, :mute))
    assert ttl > 0 and ttl <= 5_000
  end

  test "cold following reads inside a transaction do not warm shared addresses", context do
    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               insert_follow(context.source, context.target)
               assert context.target.follower_address in User.following(context.source)
               assert {:ok, nil} = Cachex.get(:following_cache, following_key(context.source))
               Repo.rollback(:fixture_rollback)
             end)
  end

  test "committed follow and unfollow refresh addresses and friend IDs", context do
    User.following(context.source)
    User.get_cached_user_friends_ap_ids(context.source)
    assert {:ok, _, _} = FollowingRelationship.follow(context.source, context.target)
    assert context.target.follower_address in User.following(context.source)
    assert User.get_cached_user_friends_ap_ids(context.source) == [context.target.ap_id]
    assert {:ok, _, _} = FollowingRelationship.unfollow(context.source, context.target)
    refute context.target.follower_address in User.following(context.source)
    assert User.get_cached_user_friends_ap_ids(context.source) == []
  end

  test "rolled back follows preserve warm addresses", context do
    before = User.following(context.source)
    {:ok, cached_before} = Cachex.get(:following_cache, following_key(context.source))

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, _, _} = FollowingRelationship.follow(context.source, context.target)
               assert context.target.follower_address in User.following(context.source)

               assert {:ok, ^cached_before} =
                        Cachex.get(:following_cache, following_key(context.source))

               Repo.rollback(:fixture_rollback)
             end)

    assert User.following(context.source) == before
  end

  test "profile visibility evicts following addresses and ignores stale caller state", context do
    assert context.source.follower_address in User.following(context.source)

    assert {:ok, _changed} =
             context.source
             |> Ecto.Changeset.change(invisible: true)
             |> User.update_and_set_cache()

    refute context.source.follower_address in User.following(context.source)
  end

  test "following keeps its configured finite cache lifetime", context do
    clear_config([:instance, :following_cache_ttl], 1_500)
    User.following(context.source)
    assert {:ok, ttl} = Cachex.ttl(:following_cache, following_key(context.source))
    assert ttl > 0 and ttl <= 1_500
  end

  test "ordinary profile publication leaves friend projections lazy", context do
    assert {:ok, _user} = User.set_cache(context.source)
    assert {:ok, nil} = Cachex.get(:user_cache, "friends_ap_ids:#{context.source.ap_id}")
    assert User.get_cached_user_friends_ap_ids(context.source) == []
    assert {:ok, []} = Cachex.get(:user_cache, "friends_ap_ids:#{context.source.ap_id}")
  end

  test "transaction-local friend reads never publish private following state", context do
    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               insert_follow(context.source, context.target)

               assert User.get_cached_user_friends_ap_ids(context.source) == [
                        context.target.ap_id
                      ]

               assert {:ok, nil} =
                        Cachex.get(:user_cache, "friends_ap_ids:#{context.source.ap_id}")

               Repo.rollback(:fixture_rollback)
             end)
  end

  test "physical cascade cleanup evicts warm friend IDs", context do
    FollowingRelationship.follow(context.source, context.target)
    assert User.get_cached_user_friends_ap_ids(context.source) == [context.target.ap_id]
    Repo.delete!(context.target)
    assert :ok = User.invalidate_relationship_target_cache(context.target.ap_id)
    assert User.get_cached_user_friends_ap_ids(context.source) == []
  end

  test "malformed policy entries fall back without logging their private body", context do
    Cachex.put(:user_cache, policy_key(context.source, :block), %{private: "policy-body-sentinel"})

    log = capture_log(fn -> assert User.cached_blocked_users_ap_ids(context.source) == [] end)
    assert log =~ "invalid_entry"
    refute log =~ "policy-body-sentinel"
  end

  for projection <- [:block, :mute, :following] do
    @projection projection

    test "#{@projection} cache read failures return SQL state with a diagnostic", context do
      with_mock Cachex, [:passthrough],
        get: fn _cache, _key -> {:error, :fixture_unavailable} end do
        log = capture_log(fn -> assert is_list(projection(context.source, @projection)) end)
        assert log =~ "fixture_unavailable"
      end
    end
  end

  test "projection write failures do not turn an authoritative read into a server error",
       context do
    with_mock Cachex, [:passthrough],
      put: fn _cache, _key, _value, _options -> {:error, :fixture_write_failure} end do
      log = capture_log(fn -> assert User.cached_blocked_users_ap_ids(context.source) == [] end)
      assert log =~ "fixture_write_failure"
    end
  end

  test "failed policy eviction is logged without falsely rolling back SQL", context do
    with_mock Cachex, [:passthrough],
      del: fn _cache, _key -> {:error, :fixture_eviction_failure} end do
      log =
        capture_log(fn ->
          assert {:ok, _relationship} =
                   UserRelationship.create_block(context.source, context.target)
        end)

      assert log =~ "fixture_eviction_failure"
      assert UserRelationship.block_exists?(context.source, context.target)
    end
  end

  test "failed following eviction cannot disappear behind successful profile writes", context do
    with_mock Cachex, [:passthrough],
      del: fn cache, key ->
        if cache == :following_cache,
          do: {:error, :fixture_following_eviction_failure},
          else: :meck.passthrough([cache, key])
      end do
      log =
        capture_log(fn ->
          assert {:ok, _user} =
                   context.source
                   |> Ecto.Changeset.change(name: "committed")
                   |> User.update_and_set_cache()
        end)

      assert log =~ "fixture_following_eviction_failure"
      assert log =~ "Cache callback failed after commit"
      assert User.get_by_id(context.source.id).name == "committed"
    end
  end

  test "physical cleanup preserves cache errors for the deletion worker retry", context do
    with_mock Cachex, [:passthrough],
      stream: fn _cache, _query, _options -> {:error, :fixture_scan_failure} end do
      assert {:error, :fixture_scan_failure} =
               User.invalidate_relationship_target_cache(context.target.ap_id)
    end
  end

  test "physical-target invalidation does not evict committed policy on rollback", context do
    UserRelationship.create_block(context.source, context.target)
    assert User.cached_blocked_users_ap_ids(context.source) == [context.target.ap_id]

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               Repo.delete!(context.target)
               assert :ok = User.invalidate_relationship_target_cache(context.target.ap_id)

               assert {:ok, [target]} =
                        Cachex.get(:user_cache, policy_key(context.source, :block))

               assert target == context.target.ap_id
               Repo.rollback(:fixture_rollback)
             end)

    assert User.cached_blocked_users_ap_ids(context.source) == [context.target.ap_id]
  end

  defp policy(user, :block), do: User.cached_blocked_users_ap_ids(user)
  defp policy(user, :mute), do: User.cached_muted_users_ap_ids(user)
  defp projection(user, :following), do: User.following(user)
  defp projection(user, type), do: policy(user, type)
  defp policy_key(user, :block), do: "blocked_users_ap_ids:#{user.ap_id}"
  defp policy_key(user, :mute), do: "muted_users_ap_ids:#{user.ap_id}"
  defp following_key(user), do: "following_addresses:#{user.ap_id}"

  defp insert_follow(source, target) do
    Repo.insert!(%FollowingRelationship{
      follower_id: source.id,
      following_id: target.id,
      state: :follow_accept
    })
  end

  defp waiting_on_cache_lock?(pid) do
    case Process.info(pid, :current_stacktrace) do
      {:current_stacktrace, stack} ->
        Enum.any?(stack, fn {module, _, _, _} -> module == CacheLock end)

      _ ->
        false
    end
  end

  defp wait_until(callback, remaining \\ 200)
  defp wait_until(_callback, 0), do: false

  defp wait_until(callback, remaining) do
    if callback.() do
      true
    else
      Process.sleep(10)
      wait_until(callback, remaining - 1)
    end
  end
end

# end of relationship_cache_commit_test.exs
