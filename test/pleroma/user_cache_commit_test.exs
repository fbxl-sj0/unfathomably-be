# Project: Unfathomably account cache contracts
# File: user_cache_commit_test.exs
# Purpose: Prove account identity cache effects respect persisted state.
# Responsibilities: Rollback, refill races, aliases, deletion and cache fallback.
# This file does not create production accounts or claim HA cache coherence.

defmodule Pleroma.UserCacheCommitTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Pleroma.CacheLock
  alias Pleroma.Repo
  alias Pleroma.User

  setup do
    user = insert(:user, name: "original")
    %{user: user, key: "ap_id:#{user.ap_id}"}
  end

  @tag native_147_baseline: true
  test "an inner account save cannot publish an uncommitted profile", context do
    User.set_cache(context.user)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, changed} = update_name(context.user, "uncommitted")
               assert changed.name == "uncommitted"
               assert {:ok, cached} = Cachex.get(:user_cache, context.key)
               assert cached.name == "original"
               Repo.rollback(:fixture_rollback)
             end)

    assert User.get_cached_by_ap_id(context.user.ap_id).name == "original"
  end

  @tag native_147_baseline: true
  test "a gated cold reader cannot overwrite the completed account update", context do
    parent = self()

    with_mock Cachex, [:passthrough],
      put: fn cache, key, value ->
        if cache == :user_cache and key == context.key and Process.get(:native147_reader) do
          send(parent, {:reader_loaded, self(), value.name})

          receive do
            :publish_reader -> :ok
          after
            5_000 -> raise "reader release timeout"
          end
        end

        :meck.passthrough([cache, key, value])
      end do
      reader =
        Task.async(fn ->
          Process.put(:native147_reader, true)
          User.get_cached_by_ap_id(context.user.ap_id)
        end)

      assert_receive {:reader_loaded, reader_pid, "original"}, 2_000
      assert reader_pid == reader.pid

      writer =
        Task.async(fn ->
          result = update_name(context.user, "committed")
          send(parent, {:writer_finished, self()})
          result
        end)

      try do
        assert wait_until(fn -> User.get_by_id(context.user.id).name == "committed" end)
        writer_pid = writer.pid

        assert wait_until(fn ->
                 receive do
                   {:writer_finished, ^writer_pid} -> true
                 after
                   0 -> waiting_on_cache_lock?(writer_pid)
                 end
               end)

        send(reader.pid, :publish_reader)
        assert Task.await(reader).name == "original"
        assert {:ok, _changed} = Task.await(writer)
        assert User.get_cached_by_ap_id(context.user.ap_id).name == "committed"
      after
        send(reader.pid, :publish_reader)
        Task.shutdown(reader, :brutal_kill)
        Task.shutdown(writer, :brutal_kill)
      end
    end
  end

  for lookup <- [:ap_id, :id, :nickname] do
    @lookup lookup

    test "#{@lookup} reads inside a transaction bypass a warmed shared profile", context do
      User.set_cache(context.user)

      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 Repo.update!(Ecto.Changeset.change(context.user, name: "private"))
                 assert lookup_user(context.user, @lookup).name == "private"
                 assert {:ok, cached} = Cachex.get(:user_cache, context.key)
                 assert cached.name == "original"
                 Repo.rollback(:fixture_rollback)
               end)

      assert lookup_user(context.user, @lookup).name == "original"
    end

    test "#{@lookup} cold reads inside a transaction do not warm shared identity keys", context do
      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 Repo.update!(Ecto.Changeset.change(context.user, name: "private"))
                 assert lookup_user(context.user, @lookup).name == "private"
                 assert {:ok, nil} = Cachex.get(:user_cache, context.key)

                 assert {:ok, nil} =
                          Cachex.get(:user_cache, "nickname:#{context.user.nickname}")

                 assert {:ok, nil} = Cachex.get(:user_cache, "id:#{context.user.id}")
                 Repo.rollback(:fixture_rollback)
               end)
    end
  end

  test "committed profile changes refresh all three identity lookups", context do
    User.set_cache(context.user)
    assert {:ok, _changed} = Repo.transaction(fn -> update_name(context.user, "committed") end)

    for lookup <- [:ap_id, :id, :nickname] do
      assert lookup_user(context.user, lookup).name == "committed"
    end
  end

  test "nested saves remain invisible until the outer transaction commits", context do
    User.set_cache(context.user)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, {:ok, _changed}} =
                        Repo.transaction(fn -> update_name(context.user, "nested") end)

               assert {:ok, cached} = Cachex.get(:user_cache, context.key)
               assert cached.name == "original"
               Repo.rollback(:fixture_rollback)
             end)
  end

  test "a delayed caller snapshot cannot overwrite a newer persisted profile", context do
    Repo.update!(Ecto.Changeset.change(context.user, name: "newer"))
    assert {:ok, returned} = User.set_cache(context.user)
    assert returned.name == "original"
    assert User.get_cached_by_ap_id(context.user.ap_id).name == "newer"
  end

  test "rolled back account creation does not leave a cached identity" do
    parent = self()

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               user = insert(:user)
               User.set_cache(user)
               send(parent, {:rolled_back_user, user.ap_id, user.nickname, user.id})
               Repo.rollback(:fixture_rollback)
             end)

    assert_received {:rolled_back_user, ap_id, nickname, id}
    assert {:ok, nil} = Cachex.get(:user_cache, "ap_id:#{ap_id}")
    assert {:ok, nil} = Cachex.get(:user_cache, "nickname:#{nickname}")
    assert {:ok, nil} = Cachex.get(:user_cache, "id:#{id}")
    assert User.get_by_id(id) == nil
  end

  test "identity invalidation waits for the outer commit", context do
    User.set_cache(context.user)

    assert {:ok, :done} =
             Repo.transaction(fn ->
               User.invalidate_cache(context.user)
               assert {:ok, %User{}} = Cachex.get(:user_cache, context.key)
               :done
             end)

    assert {:ok, nil} = Cachex.get(:user_cache, context.key)
    assert {:ok, nil} = Cachex.get(:user_cache, "nickname:#{context.user.nickname}")
    assert {:ok, nil} = Cachex.get(:user_cache, "id:#{context.user.id}")
  end

  test "rolled back invalidation preserves committed identity entries", context do
    User.set_cache(context.user)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               User.invalidate_cache(context.user)
               Repo.rollback(:fixture_rollback)
             end)

    assert {:ok, %User{}} = Cachex.get(:user_cache, context.key)
    assert {:ok, %User{}} = Cachex.get(:user_cache, "nickname:#{context.user.nickname}")
    assert {:ok, ap_id} = Cachex.get(:user_cache, "id:#{context.user.id}")
    assert ap_id == context.user.ap_id
  end

  test "a deleted actor cannot be resurrected by a delayed cache writer", context do
    User.set_cache(context.user)
    Repo.delete!(context.user)
    User.set_cache(context.user)
    assert User.get_cached_by_ap_id(context.user.ap_id) == nil
    assert User.get_cached_by_id(context.user.id) == nil
    assert {:ok, nil} = Cachex.get(:user_cache, "nickname:#{context.user.nickname}")
  end

  test "renaming an actor evicts the old nickname", context do
    User.set_cache(context.user)
    nickname = ("renamed" <> Ecto.UUID.generate()) |> String.replace("-", "")

    assert {:ok, changed} =
             context.user
             |> Ecto.Changeset.change(nickname: nickname)
             |> User.update_and_set_cache()

    assert {:ok, nil} = Cachex.get(:user_cache, "nickname:#{context.user.nickname}")
    assert User.get_cached_by_nickname(nickname).id == changed.id
  end

  test "changing an actor ID evicts the old AP identity", context do
    User.set_cache(context.user)
    ap_id = "https://private.invalid/native147/" <> Ecto.UUID.generate()

    assert {:ok, changed} =
             context.user
             |> Ecto.Changeset.change(ap_id: ap_id)
             |> User.update_and_set_cache()

    assert User.get_cached_by_ap_id(context.user.ap_id) == nil
    assert User.get_cached_by_id(changed.id).ap_id == ap_id
  end

  test "a wrong ID mapping never returns another account", context do
    other = insert(:user)
    User.set_cache(other)
    Cachex.put(:user_cache, "id:#{context.user.id}", other.ap_id)
    assert User.get_cached_by_id(context.user.id).id == context.user.id
  end

  test "a malformed AP cache entry falls back without logging its private body", context do
    Cachex.put(:user_cache, context.key, %{private: "private-cache-sentinel"})

    log =
      capture_log(fn ->
        assert User.get_cached_by_ap_id(context.user.ap_id).id == context.user.id
      end)

    assert log =~ "invalid_entry"
    refute log =~ "private-cache-sentinel"
  end

  for lookup <- [:ap_id, :id, :nickname] do
    @lookup lookup

    test "#{@lookup} cache read failures return the persisted account and log the failure",
         context do
      with_mock Cachex, [:passthrough],
        get: fn :user_cache, _key -> {:error, :fixture_unavailable} end do
        log =
          capture_log(fn -> assert lookup_user(context.user, @lookup).id == context.user.id end)

        assert log =~ "fixture_unavailable"
      end
    end
  end

  test "cache write failure does not turn a committed SQL update into a rollback", context do
    with_mock Cachex, [:passthrough],
      put: fn :user_cache, _key, _value -> {:error, :fixture_unavailable} end do
      log = capture_log(fn -> assert {:ok, _changed} = update_name(context.user, "committed") end)
      assert log =~ "fixture_unavailable"
      assert User.get_by_id(context.user.id).name == "committed"
    end
  end

  test "leading-at and qualified local handles still resolve to the account", context do
    assert User.get_cached_by_nickname("@" <> context.user.nickname).id == context.user.id

    handle = context.user.nickname <> "@" <> Pleroma.Web.Endpoint.host()
    assert User.get_cached_by_nickname(handle).id == context.user.id
  end

  test "missing optional identity inputs do not crash" do
    assert User.get_cached_by_ap_id(nil) == nil
    assert User.get_cached_by_id(nil) == nil
    assert User.get_cached_by_nickname(nil) == nil
  end

  defp update_name(user, name) do
    user |> Ecto.Changeset.change(name: name) |> User.update_and_set_cache()
  end

  defp lookup_user(user, :ap_id), do: User.get_cached_by_ap_id(user.ap_id)
  defp lookup_user(user, :id), do: User.get_cached_by_id(user.id)
  defp lookup_user(user, :nickname), do: User.get_cached_by_nickname(user.nickname)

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

# end of user_cache_commit_test.exs
