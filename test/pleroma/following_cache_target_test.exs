# Project: Unfathomably following projection contracts
# File: following_cache_target_test.exs
# Purpose: Exercise actor-dependent following addresses against real SQL changes.
# Responsibilities: Target cleanup, refresh boundaries, cold races and retry errors.
# This file does not create production relationships or prove HA cache coherence.

defmodule Pleroma.FollowingCacheTargetTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Pleroma.CacheLock
  alias Pleroma.FollowingRelationship
  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Workers.DeleteWorker

  @moduletag capture_log: true

  setup do
    source = insert(:user)
    target = insert(:user)
    accept(source, target)
    %{source: source, target: target}
  end

  @tag native_150_baseline: true
  test "physical target cleanup removes its warm following address", %{
    source: source,
    target: target
  } do
    assert target.follower_address in User.following(source)
    Repo.delete!(target)
    assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
    refute target.follower_address in User.following(source)
  end

  @tag native_150_baseline: true
  test "a changed target collection refreshes its followers' warm addresses", %{
    source: source,
    target: target
  } do
    assert target.follower_address in User.following(source)
    updated_address = target.follower_address <> "/current"

    assert {:ok, _updated} =
             target
             |> Ecto.Changeset.change(follower_address: updated_address)
             |> User.update_and_set_cache()

    addresses = User.following(source)
    assert updated_address in addresses
    refute target.follower_address in addresses
  end

  @tag native_150_baseline: true
  test "target cleanup excludes an address refill whose key was not warm", %{
    source: source,
    target: target
  } do
    parent = self()
    gate = :atomics.new(1, [])

    with_mock Repo, [:passthrough],
      all: fn query ->
        values = :meck.passthrough([query])

        if values == [target.follower_address] and
             :atomics.compare_exchange(gate, 1, 0, 1) == :ok do
          send(parent, {:addresses_loaded, self()})

          receive do
            :publish_addresses -> :ok
          after
            5_000 -> raise "address release timeout"
          end
        end

        values
      end do
      reader = Task.async(fn -> User.following(source) end)
      assert_receive {:addresses_loaded, loader_pid}, 2_000

      writer =
        Task.async(fn ->
          Repo.delete!(target)
          result = User.invalidate_relationship_target_cache(target.ap_id)
          send(parent, {:cleanup_finished, self()})
          result
        end)

      try do
        assert wait_until(fn -> User.get_by_id(target.id) == nil end)
        writer_pid = writer.pid

        assert wait_until(fn ->
                 receive do
                   {:cleanup_finished, ^writer_pid} -> true
                 after
                   0 -> waiting_on_cache_lock?(writer_pid)
                 end
               end)

        send(loader_pid, :publish_addresses)
        assert target.follower_address in Task.await(reader)
        assert :ok = Task.await(writer)
        refute target.follower_address in User.following(source)
      after
        send(loader_pid, :publish_addresses)
        Task.shutdown(reader, :brutal_kill)
        Task.shutdown(writer, :brutal_kill)
      end
    end
  end

  test "transaction-local target refreshes leave the committed projection unchanged", %{
    source: source,
    target: target
  } do
    User.following(source)
    before = stored(source)
    updated_address = target.follower_address <> "/committed"

    assert {:ok, :saved} =
             Repo.transaction(fn ->
               assert {:ok, _updated} =
                        target
                        |> Ecto.Changeset.change(follower_address: updated_address)
                        |> User.update_and_set_cache()

               assert updated_address in User.following(source)
               assert stored(source) == before
               :saved
             end)

    assert updated_address in User.following(source)
  end

  test "rolled back target refreshes keep the committed address projection", %{
    source: source,
    target: target
  } do
    before_addresses = User.following(source)
    before = stored(source)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               target
               |> Ecto.Changeset.change(
                 follower_address: target.follower_address <> "/rolled-back"
               )
               |> User.update_and_set_cache()

               assert stored(source) == before
               Repo.rollback(:fixture_rollback)
             end)

    assert stored(source) == before
    assert User.following(source) == before_addresses
  end

  test "internal dependencies never replace the public address list", %{
    source: source,
    target: target
  } do
    addresses = User.following(source)
    assert is_list(addresses)
    assert target.follower_address in addresses
    refute target.ap_id in addresses
    assert %{addresses: ^addresses, actor_ap_ids: dependencies} = stored(source)
    assert target.ap_id in dependencies
  end

  test "target cleanup preserves an unrelated current-format projection", %{
    source: source,
    target: target
  } do
    other = insert(:user)
    other_target = insert(:user)
    accept(other, other_target)
    User.following(other)
    before = stored(other)
    User.following(source)

    Repo.delete!(target)
    assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
    assert stored(other) == before
  end

  test "legacy address lists rebuild from SQL without upgrade warning noise", %{source: source} do
    Cachex.put(:following_cache, key(source), ["https://stale.invalid/followers"])

    log =
      capture_log(fn ->
        refute "https://stale.invalid/followers" in User.following(source)
      end)

    assert %{actor_ap_ids: dependencies} = stored(source)
    assert is_list(dependencies)
    refute log =~ "invalid_entry"
  end

  test "target cleanup conservatively retires legacy following entries", %{
    source: source,
    target: target
  } do
    Cachex.put(:following_cache, key(source), [target.follower_address])
    Repo.delete!(target)
    assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
    assert stored(source) == nil
  end

  test "malformed dependency entries rebuild without exposing their private body", %{
    source: source
  } do
    Cachex.put(:following_cache, key(source), %{
      addresses: [],
      private: "dependency-body-sentinel"
    })

    log = capture_log(fn -> assert is_list(User.following(source)) end)
    assert log =~ "invalid_entry"
    refute log =~ "dependency-body-sentinel"
    assert %{actor_ap_ids: dependencies} = stored(source)
    assert is_list(dependencies)
  end

  test "addresses and dependency metadata keep the same finite cache lifetime", %{source: source} do
    clear_config([:instance, :following_cache_ttl], 1_500)
    User.following(source)
    assert %{addresses: addresses, actor_ap_ids: dependencies} = stored(source)
    assert is_list(addresses) and is_list(dependencies)
    assert {:ok, ttl} = Cachex.ttl(:following_cache, key(source))
    assert ttl > 0 and ttl <= 1_500
  end

  test "following scan failures remain retryable after policy cleanup", %{target: target} do
    with_mock Cachex, [:passthrough],
      stream: fn cache, query, options ->
        if cache == :following_cache,
          do: {:error, :fixture_following_scan_failure},
          else: :meck.passthrough([cache, query, options])
      end do
      assert {:error, :fixture_following_scan_failure} =
               User.invalidate_relationship_target_cache(target.ap_id)
    end
  end

  test "following eviction failures remain retryable after a physical cascade", %{
    source: source,
    target: target
  } do
    User.following(source)
    Repo.delete!(target)
    cache_key = key(source)

    with_mock Cachex, [:passthrough],
      del: fn cache, deleted_key ->
        if cache == :following_cache and deleted_key == cache_key,
          do: {:error, :fixture_following_eviction_failure},
          else: :meck.passthrough([cache, deleted_key])
      end do
      assert {:error, :fixture_following_eviction_failure} =
               User.invalidate_relationship_target_cache(target.ap_id)
    end

    assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
    refute target.follower_address in User.following(source)
  end

  test "the deletion worker retries cached addresses after the SQL row is gone", %{
    source: source,
    target: target
  } do
    User.following(source)
    Repo.delete!(target)
    assert {:cancel, :user_not_found} = DeleteWorker.perform(delete_job(target))
    refute target.follower_address in User.following(source)
  end

  test "a missing-user deletion retry does not discard a following cache failure", %{
    target: target
  } do
    Repo.delete!(target)

    with_mock Cachex, [:passthrough],
      stream: fn cache, query, options ->
        if cache == :following_cache,
          do: {:error, :fixture_retry_scan_failure},
          else: :meck.passthrough([cache, query, options])
      end do
      assert {:error, :fixture_retry_scan_failure} = DeleteWorker.perform(delete_job(target))
    end
  end

  test "ordinary profile changes do not scan other accounts' following caches", %{
    source: source,
    target: target
  } do
    User.following(source)
    before = stored(source)
    parent = self()

    with_mock Cachex, [:passthrough],
      stream: fn cache, query, options ->
        name =
          if is_tuple(cache) and tuple_size(cache) > 1 and elem(cache, 0) == :cache,
            do: elem(cache, 1),
            else: cache

        if name == :following_cache, do: send(parent, {:target_scan, cache})
        :meck.passthrough([cache, query, options])
      end do
      assert {:ok, _updated} =
               target
               |> Ecto.Changeset.change(name: "ordinary profile update")
               |> User.update_and_set_cache()

      refute_received {:target_scan, _cache}
      assert stored(source) == before
    end
  end

  test "pending requests are not accepted target dependencies", %{source: source, target: target} do
    Repo.delete_all(FollowingRelationship)
    accept(source, target, :follow_pending)
    User.following(source)
    assert %{actor_ap_ids: dependencies} = stored(source)
    refute target.ap_id in dependencies
  end

  test "dormant targets stay dependencies when their addresses are absent", %{source: source} do
    host = "dormant-following.invalid"

    dormant =
      insert(:user,
        local: false,
        ap_id: "https://#{host}/users/reader",
        follower_address: "https://#{host}/users/reader/followers"
      )

    Repo.insert!(%Instance{
      host: host,
      unreachable_since: NaiveDateTime.add(NaiveDateTime.utc_now(), -400 * 86_400)
    })

    accept(source, dormant)
    refute dormant.follower_address in User.following(source)
    assert dormant.ap_id in stored(source).actor_ap_ids

    new_address = "https://reachable-following.invalid/users/reader/followers"

    assert {:ok, _updated} =
             dormant
             |> Ecto.Changeset.change(
               ap_id: "https://reachable-following.invalid/users/reader",
               follower_address: new_address
             )
             |> User.update_and_set_cache()

    assert new_address in User.following(source)
  end

  test "following uses current source visibility rather than an old caller", %{
    source: source,
    target: target
  } do
    assert source.follower_address in User.following(source)

    assert {:ok, _updated} =
             source
             |> Ecto.Changeset.change(invisible: true)
             |> User.update_and_set_cache()

    addresses = User.following(source)
    refute source.follower_address in addresses
    assert target.follower_address in addresses
  end

  test "following write failures keep the authoritative SQL address list", %{
    source: source,
    target: target
  } do
    with_mock Cachex, [:passthrough],
      put: fn _cache, _key, _value, _options -> {:error, :fixture_dependency_write_failure} end do
      log =
        capture_log(fn ->
          assert target.follower_address in User.following(source)
        end)

      assert log =~ "fixture_dependency_write_failure"
    end
  end

  for kind <- [:block, :mute, :friends] do
    @policy_kind kind

    test "an actor URI change also refreshes #{@policy_kind} references", %{
      source: source,
      target: target
    } do
      prepare_policy(source, target, @policy_kind)
      assert target.ap_id in policy(source, @policy_kind)
      User.following(source)
      new_ap_id = target.ap_id <> "/canonical"

      assert {:ok, _updated} =
               target
               |> Ecto.Changeset.change(ap_id: new_ap_id)
               |> User.update_and_set_cache()

      assert new_ap_id in policy(source, @policy_kind)
      refute target.ap_id in policy(source, @policy_kind)
    end
  end

  test "target sweeps do not delete unrelated keys in the following namespace", %{target: target} do
    value = %{addresses: [], actor_ap_ids: [target.ap_id]}
    Cachex.put(:following_cache, "unrelated-key", value)
    assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
    assert {:ok, ^value} = Cachex.get(:following_cache, "unrelated-key")
  end

  test "target sweeps page both namespaces in bounded batches", %{target: target} do
    parent = self()

    with_mock Cachex, [:passthrough],
      stream: fn cache, query, options ->
        send(parent, {:cache_page, cache, options[:buffer]})
        :meck.passthrough([cache, query, options])
      end do
      assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
      assert_received {:cache_page, :user_cache, 50}
      assert_received {:cache_page, :following_cache, 50}
      refute_received {:cache_page, _cache, _buffer}
    end
  end

  test "physical target rollback preserves the committed following projection", %{
    source: source,
    target: target
  } do
    addresses = User.following(source)
    before = stored(source)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               Repo.delete!(target)
               assert :ok = User.invalidate_relationship_target_cache(target.ap_id)
               assert stored(source) == before
               Repo.rollback(:fixture_rollback)
             end)

    assert User.following(source) == addresses
    assert stored(source) == before
  end

  test "target cleanup also retires a deleted source owner's projection", %{source: source} do
    assert source.follower_address in User.following(source)
    Repo.delete!(source)
    assert :ok = User.invalidate_relationship_target_cache(source.ap_id)
    assert User.following(source) == []
  end

  test "failed actor-address changes leave the committed follower projection intact", %{
    source: source,
    target: target
  } do
    User.following(source)
    before = stored(source)

    assert {:error, %Ecto.Changeset{}} =
             target
             |> Ecto.Changeset.change(follower_address: target.follower_address <> "/invalid")
             |> Ecto.Changeset.add_error(:follower_address, "fixture invalid address")
             |> User.update_and_set_cache()

    assert stored(source) == before
    assert target.follower_address in User.following(source)
  end

  @tag native_150_counter_baseline: true
  test "an already-correct following counter does not rewrite its timestamp", %{source: source} do
    unchanged_at = ~N[2020-01-01 00:00:00]

    Repo.update_all(from(user in User, where: user.id == ^source.id),
      set: [following_count: 1, updated_at: unchanged_at]
    )

    assert {:ok, current} = User.update_following_count(source)
    assert current.following_count == 1
    assert current.updated_at == unchanged_at
    assert User.get_by_id(source.id).updated_at == unchanged_at
  end

  @tag native_150_counter_baseline: true
  test "an already-correct follower counter does not rewrite its timestamp", %{target: target} do
    unchanged_at = ~N[2020-01-01 00:00:00]

    Repo.update_all(from(user in User, where: user.id == ^target.id),
      set: [follower_count: 1, updated_at: unchanged_at]
    )

    assert {:ok, current} = User.update_follower_count(target)
    assert current.follower_count == 1
    assert current.updated_at == unchanged_at
    assert User.get_by_id(target.id).updated_at == unchanged_at
  end

  test "counter refreshes return the current profile instead of the caller's snapshot", %{
    source: source
  } do
    Repo.update_all(from(user in User, where: user.id == ^source.id),
      set: [name: "Current profile", following_count: 1]
    )

    assert {:ok, current} = User.update_following_count(source)
    assert current.name == "Current profile"
    assert User.get_cached_by_id(source.id).name == "Current profile"
  end

  test "counter refreshes on a physically deleted actor return a stale changeset", %{
    source: source
  } do
    Repo.delete!(source)

    assert {:error, %Ecto.Changeset{action: :update} = changeset} =
             User.update_following_count(source)

    assert changeset.errors[:id] == {"is stale", [stale: true]}
    assert User.get_cached_by_id(source.id) == nil
  end

  defp accept(source, target, state \\ :follow_accept) do
    Repo.insert!(%FollowingRelationship{
      follower_id: source.id,
      following_id: target.id,
      state: state
    })
  end

  defp stored(source) do
    {:ok, value} = Cachex.get(:following_cache, key(source))
    value
  end

  defp key(source), do: "following_addresses:#{source.ap_id}"

  defp delete_job(target) do
    %Oban.Job{
      args: %{"op" => "delete_user", "user_id" => target.id, "actor_id" => target.ap_id}
    }
  end

  defp prepare_policy(source, target, :block), do: UserRelationship.create_block(source, target)
  defp prepare_policy(source, target, :mute), do: UserRelationship.create_mute(source, target)
  defp prepare_policy(_source, _target, :friends), do: :ok
  defp policy(source, :block), do: User.cached_blocked_users_ap_ids(source)
  defp policy(source, :mute), do: User.cached_muted_users_ap_ids(source)
  defp policy(source, :friends), do: User.get_cached_user_friends_ap_ids(source)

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

# end of following_cache_target_test.exs
