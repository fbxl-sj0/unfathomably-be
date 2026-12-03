# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: object_cache_commit_test.exs
# Purpose: Exercise cache publication against real object commit/rollback paths.
# Responsibilities: Reader/writer races, deletion, local warnings and fallback.
# This file does not write production posts or claim cross-node cache coherence.

defmodule Pleroma.ObjectCacheCommitTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Activity
  alias Pleroma.CacheLock
  alias Pleroma.Object
  alias Pleroma.Repo

  setup do
    data = %{
      "id" => "https://private.invalid/native146/" <> Ecto.UUID.generate(),
      "type" => "Note",
      "content" => "original"
    }

    {:ok, object} = Object.create(data)
    %{object: object, ap_id: data["id"], key: "object:#{data["id"]}"}
  end

  @tag native_146_baseline: true
  test "uncommitted mutations never publish to another request's cache", context do
    Object.set_cache(context.object)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, updated} =
                        Object.update_data(context.object, %{"content" => "uncommitted"})

               assert updated.data["content"] == "uncommitted"
               assert {:ok, cached} = Cachex.get(:object_cache, context.key)
               assert cached.data["content"] == "original"
               Repo.rollback(:fixture_rollback)
             end)

    assert Object.get_cached_by_ap_id(context.ap_id).data["content"] == "original"
  end

  @tag native_146_baseline: true
  test "a cold reader cannot rewarm a stale row after the writer invalidates it", context do
    parent = self()
    Cachex.del(:object_cache, context.key)

    with_mock Cachex, [:passthrough],
      put: fn cache, key, value ->
        if cache == :object_cache and key == context.key and Process.get(:native146_reader) do
          send(parent, {:reader_loaded, self(), value.data["content"]})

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
          Process.put(:native146_reader, true)
          Object.get_cached_by_ap_id(context.ap_id)
        end)

      assert_receive {:reader_loaded, reader_pid, "original"}, 2_000
      assert reader_pid == reader.pid

      writer =
        Task.async(fn ->
          result = Object.update_data(context.object, %{"content" => "committed"})
          send(parent, {:writer_finished, self()})
          result
        end)

      try do
        assert wait_until(fn ->
                 Object.get_by_ap_id(context.ap_id).data["content"] == "committed"
               end)

        # A repaired writer waits behind the gated refill; the original writer
        # completes first. Both must reach an observable state before release,
        # so the final value assertion proves the stale publication itself.
        writer_pid = writer.pid

        assert wait_until(fn ->
                 receive do
                   {:writer_finished, ^writer_pid} -> true
                 after
                   0 -> waiting_on_cache_lock?(writer_pid)
                 end
               end)

        send(reader.pid, :publish_reader)
        assert Task.await(reader).data["content"] == "original"
        assert {:ok, _updated} = Task.await(writer)
        assert Object.get_cached_by_ap_id(context.ap_id).data["content"] == "committed"
      after
        send(reader.pid, :publish_reader)
        Task.shutdown(reader, :brutal_kill)
        Task.shutdown(writer, :brutal_kill)
      end
    end
  end

  test "transaction-local reads bypass a warmed shared snapshot", context do
    Object.set_cache(context.object)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               Repo.update!(
                 Ecto.Changeset.change(context.object,
                   data: Map.put(context.object.data, "content", "private")
                 )
               )

               assert Object.get_cached_by_ap_id(context.ap_id).data["content"] == "private"
               assert {:ok, cached} = Cachex.get(:object_cache, context.key)
               assert cached.data["content"] == "original"
               Repo.rollback(:fixture_rollback)
             end)
  end

  test "transaction-local cold reads do not populate a shared cache", context do
    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert Object.get_cached_by_ap_id(context.ap_id).id == context.object.id
               assert {:ok, nil} = Cachex.get(:object_cache, context.key)
               Repo.rollback(:fixture_rollback)
             end)
  end

  test "successful mutation refreshes the cache after the commit", context do
    Object.set_cache(context.object)
    assert {:ok, updated} = Object.update_data(context.object, %{"content" => "committed"})
    assert Object.get_cached_by_ap_id(context.ap_id).data == updated.data
  end

  test "nested mutations wait for their enclosing transaction", context do
    Object.set_cache(context.object)

    assert {:ok, :outer} =
             Repo.transaction(fn ->
               assert {:ok, _} = Object.update_data(context.object, %{"content" => "nested"})
               assert {:ok, cached} = Cachex.get(:object_cache, context.key)
               assert cached.data["content"] == "original"
               :outer
             end)

    assert Object.get_cached_by_ap_id(context.ap_id).data["content"] == "nested"
  end

  test "multiple mutations of one object publish only the final committed row", context do
    parent = self()

    with_mock Cachex, [:passthrough],
      put: fn cache, key, value ->
        if cache == :object_cache and key == context.key,
          do: send(parent, {:publication, value.data["content"]})

        :meck.passthrough([cache, key, value])
      end do
      assert {:ok, :outer} =
               Repo.transaction(fn ->
                 assert {:ok, first} = Object.update_data(context.object, %{"content" => "first"})
                 assert {:ok, _} = Object.update_data(first, %{"content" => "last"})
                 refute_received {:publication, _}
                 :outer
               end)

      assert_received {:publication, "last"}
      refute_received {:publication, _}
    end
  end

  test "a delayed snapshot cannot overwrite a newer persisted value", context do
    Repo.update!(
      Ecto.Changeset.change(context.object,
        data: Map.put(context.object.data, "content", "latest")
      )
    )

    assert {:ok, returned} = Object.set_cache(context.object)
    assert returned == context.object
    assert Object.get_cached_by_ap_id(context.ap_id).data["content"] == "latest"
  end

  test "a rolled back insertion cannot leave a phantom cached object" do
    id = "https://private.invalid/native146/" <> Ecto.UUID.generate()

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, object} = Object.create(%{"id" => id, "type" => "Note"})
               Object.set_cache(object)
               Repo.rollback(:fixture_rollback)
             end)

    assert Object.get_by_ap_id(id) == nil
    assert {:ok, nil} = Cachex.get(:object_cache, "object:#{id}")
  end

  test "rolled back deletion retains the committed cache snapshot", context do
    Object.set_cache(context.object)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, _tombstone, _activities} = Object.delete(context.object)
               assert {:ok, cached} = Cachex.get(:object_cache, context.key)
               assert cached.data["type"] == "Note"
               Repo.rollback(:fixture_rollback)
             end)

    assert Object.get_cached_by_ap_id(context.ap_id).data["type"] == "Note"
  end

  test "committed pruning removes cached object and web responses", context do
    Object.set_cache(context.object)
    path = URI.parse(context.ap_id).path
    Cachex.put(:web_resp_cache, path, "stale response")

    assert {:ok, _} =
             Repo.transaction(fn ->
               assert {:ok, object} = Object.prune(context.object)
               object
             end)

    assert {:ok, nil} = Cachex.get(:object_cache, context.key)
    assert {:ok, nil} = Cachex.get(:web_resp_cache, path)
  end

  test "rolled back local warning changes do not evict committed HTML", context do
    parent = self()

    with_mock Activity.HTML, [:passthrough],
      invalidate_cache_for: fn id ->
        send(parent, {:html_evicted, id})
        {:ok, true}
      end do
      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _} = Object.set_sensitive_override(context.object, true)
                 refute_received {:html_evicted, _}
                 Repo.rollback(:fixture_rollback)
               end)

      refute_received {:html_evicted, _}
    end
  end

  test "committed local warnings evict HTML only after the outer commit", context do
    parent = self()

    with_mock Activity.HTML, [:passthrough],
      invalidate_cache_for: fn id ->
        send(parent, {:html_evicted, id})
        {:ok, true}
      end do
      assert {:ok, _} =
               Repo.transaction(fn ->
                 assert {:ok, updated} = Object.set_sensitive_override(context.object, true)
                 refute_received {:html_evicted, _}
                 updated
               end)

      object_id = context.object.id
      assert_received {:html_evicted, ^object_id}
      assert Object.get_cached_by_ap_id(context.ap_id).local_sensitive == true
    end
  end

  test "cache read failures return the database object and retain diagnostics", context do
    with_mock Cachex, [:passthrough],
      get: fn cache, key ->
        if cache == :object_cache and key == context.key,
          do: {:error, :fixture_cache_unavailable},
          else: :meck.passthrough([cache, key])
      end do
      log =
        capture_log(fn ->
          assert Object.get_cached_by_ap_id(context.ap_id).id == context.object.id
        end)

      assert log =~ "Object cache read failed"
      assert log =~ "fixture_cache_unavailable"
    end
  end

  test "cache write failures retain the usable database result and diagnostics", context do
    with_mock Cachex, [:passthrough],
      put: fn cache, key, value ->
        if cache == :object_cache and key == context.key,
          do: {:error, :fixture_cache_unavailable},
          else: :meck.passthrough([cache, key, value])
      end do
      log =
        capture_log(fn ->
          assert Object.get_cached_by_ap_id(context.ap_id).id == context.object.id
        end)

      assert log =~ "Object cache write failed"
      assert log =~ "fixture_cache_unavailable"
    end
  end

  test "malformed cached values are replaced without logging their contents", context do
    Cachex.put(:object_cache, context.key, %{"private_body" => "must_not_be_logged"})

    log =
      capture_log(fn ->
        assert Object.get_cached_by_ap_id(context.ap_id).id == context.object.id
      end)

    assert log =~ "invalid_entry"
    refute log =~ "must_not_be_logged"
    assert {:ok, %Object{}} = Cachex.get(:object_cache, context.key)
  end

  test "invalid optional object identifiers return a normal miss" do
    for id <- [nil, %{}, [], 42], do: assert(Object.get_cached_by_ap_id(id) == nil)
  end

  test "a missing persisted row is not recreated from a stale snapshot", context do
    Repo.delete!(context.object)
    assert {:ok, _} = Object.set_cache(context.object)
    assert {:ok, nil} = Cachex.get(:object_cache, context.key)
    assert Object.get_by_ap_id(context.ap_id) == nil
  end

  test "identifier changes evict the original cache alias", context do
    Object.set_cache(context.object)
    new_id = "https://private.invalid/native146/" <> Ecto.UUID.generate()
    assert {:ok, _} = Object.update_data(context.object, %{"id" => new_id})
    assert Object.get_cached_by_ap_id(context.ap_id) == nil
    assert Object.get_cached_by_ap_id(new_id).id == context.object.id
  end

  defp waiting_on_cache_lock?(pid) do
    case Process.info(pid, :current_stacktrace) do
      {:current_stacktrace, stack} ->
        Enum.any?(stack, fn {module, _, _, _} -> module == CacheLock end)

      nil ->
        false
    end
  end

  defp wait_until(callback), do: wait_until(callback, System.monotonic_time(:millisecond) + 2_000)

  defp wait_until(callback, deadline) do
    cond do
      callback.() ->
        true

      System.monotonic_time(:millisecond) >= deadline ->
        false

      true ->
        Process.sleep(5)
        wait_until(callback, deadline)
    end
  end
end

# end of object_cache_commit_test.exs
