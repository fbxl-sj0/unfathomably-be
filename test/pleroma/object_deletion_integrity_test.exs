# Unfathomably backend object deletion integrity
#
# File: object_deletion_integrity_test.exs
# Purpose: Protect deleted bodies and edit history from stale object writers.
# Responsibilities: Verify real PostgreSQL writer ordering, cache invalidation,
# and the minimum attachment cleanup payload.
# This file does not grant ActivityPub permissions or send federation traffic.

defmodule Pleroma.ObjectDeletionIntegrityTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Changeset
  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.Repo

  setup do
    # Sandbox workers share a connection and cannot prove row-lock ordering.
    # A per-test dynamic repository gives writers separate real connections;
    # every committed fixture is removed before its explicitly owned pool stops.
    previous_repo = Repo.get_dynamic_repo()

    {:ok, repository} =
      Repo.start_link(name: nil, pool: DBConnection.ConnectionPool, pool_size: 4)

    Process.unlink(repository)
    Repo.put_dynamic_repo(repository)
    namespace = Ecto.UUID.generate()
    actor = "https://deletion-integrity.invalid/users/#{namespace}"
    local_object_pattern = "#{Pleroma.Web.Endpoint.url()}/objects/#{namespace}/%"

    on_exit(fn ->
      try do
        Repo.put_dynamic_repo(repository)

        Repo.delete_all(
          from(job in Oban.Job,
            where:
              job.worker == "Pleroma.Workers.AttachmentsCleanupWorker" and
                fragment("?->'object'->'data'->>'actor' = ?", job.args, ^actor)
          )
        )

        Repo.delete_all(
          from(object in Object,
            where:
              fragment("?->>'id' LIKE ?", object.data, ^"#{actor}/objects/%") or
                fragment("?->>'id' LIKE ?", object.data, ^local_object_pattern)
          )
        )
      after
        Repo.put_dynamic_repo(previous_repo)
        Supervisor.stop(repository)
      end
    end)

    {:ok, actor: actor, namespace: namespace, repository: repository}
  end

  for kind <- [:local, :remote] do
    test "#{kind} object deletion removes cached content and former representations", context do
      object = object(context, unquote(kind))
      assert Object.local?(object) == (unquote(kind) == :local)
      assert {:ok, _} = Object.set_cache(object)
      assert Object.get_cached_by_ap_id(object.data["id"]).data["formerRepresentations"]
      assert {:ok, tombstone, _deleted_activity} = Object.delete(object)
      assert_tombstone(tombstone)
      assert_tombstone(Object.get_by_id(object.id))
      assert_tombstone(Object.get_cached_by_ap_id(object.data["id"]))
    end
  end

  test "a stale object writer cannot restore a deleted body or its edit history", context do
    object = object(context)
    changeset = edited_object(object)
    assert {:ok, _tombstone, _deleted_activity} = Object.delete(object)
    assert {:error, %Changeset{valid?: false}} = Object.update_and_set_cache(changeset)
    assert_tombstone(Object.get_by_id(object.id))
    assert_tombstone(Object.get_cached_by_ap_id(object.data["id"]))
  end

  test "a writer blocked behind a committed deletion cannot resurrect the object", context do
    object = object(context)
    changeset = edited_object(object)
    parent = self()

    deleter =
      Task.async(fn ->
        Repo.put_dynamic_repo(context.repository)

        Repo.transaction(fn ->
          Repo.query!("SELECT id FROM objects WHERE id = $1 FOR UPDATE", [object.id])
          assert {:ok, _tombstone, _deleted_activity} = Object.delete(object)
          [[backend]] = Repo.query!("SELECT pg_backend_pid()", []).rows
          send(parent, {:deletion_holds_row, backend})

          receive do
            :commit_deletion -> :ok
          after
            5_000 -> raise "private deletion coordinator timed out"
          end
        end)
      end)

    try do
      assert_receive {:deletion_holds_row, deleter_backend}, 3_000

      updater =
        Task.async(fn ->
          Repo.put_dynamic_repo(context.repository)

          Repo.checkout(fn ->
            [[backend]] = Repo.query!("SELECT pg_backend_pid()", []).rows
            send(parent, {:update_backend, backend})
            Object.update_and_set_cache(changeset)
          end)
        end)

      assert_receive {:update_backend, updater_backend}, 3_000
      refute updater_backend == deleter_backend
      assert await_row_lock(updater_backend, deleter_backend)
      send(deleter.pid, :commit_deletion)
      assert {:ok, :ok} = Task.await(deleter, 5_000)
      assert {:error, %Changeset{valid?: false}} = Task.await(updater, 5_000)
      assert_tombstone(Object.get_by_id(object.id))
      assert_tombstone(Object.get_cached_by_ap_id(object.data["id"]))
    after
      send(deleter.pid, :commit_deletion)
    end
  end

  test "a stale writer returns a changeset error after cache pruning", context do
    object = object(context)
    changeset = edited_object(object)
    assert {:ok, _object} = Object.prune(object)
    assert {:error, %Changeset{valid?: false}} = Object.update_and_set_cache(changeset)
    refute Object.get_by_id(object.id)
    refute Object.get_cached_by_ap_id(object.data["id"])
  end

  test "normal object edits still update the persisted row and cache", context do
    object = object(context)
    assert {:ok, updated} = Object.update_and_set_cache(edited_object(object))
    assert updated.data["content"] == "New live revision"
    assert Object.get_by_id(object.id).data == updated.data
    assert Object.get_cached_by_ap_id(object.data["id"]).data == updated.data
  end

  for method <- [:ordinary, :custom, :upgrade] do
    test "#{method} updater rejects a deleted object before restoring fields", context do
      object = object(context)
      incoming = Map.put(object.data, "updated", "2026-10-03T23:00:00Z")
      assert {:ok, _tombstone, _deleted_activity} = Object.delete(object)

      result =
        case unquote(method) do
          :ordinary -> Updater.do_update_and_invalidate_cache(object, incoming)
          :custom -> Updater.do_custom_update_and_invalidate_cache(object, incoming)
          :upgrade -> Updater.do_custom_compatibility_upgrade(object, incoming, context.actor)
        end

      assert {:error, :object_deleted} = result
      assert_tombstone(Object.get_by_id(object.id))
      assert_tombstone(Object.get_cached_by_ap_id(object.data["id"]))
    end
  end

  test "attachment cleanup jobs retain ownership and media but not deleted revisions", context do
    clear_config([:instance, :cleanup_attachments], true)
    object = object(context)

    attachments = [
      %{"name" => "private.png", "url" => [%{"href" => "https://media.invalid/private.png"}]}
    ]

    object = %{object | data: Map.put(object.data, "attachment", attachments)}
    assert {:ok, %Oban.Job{id: job_id}} = Object.cleanup_attachments(true, %{"object" => object})
    args = Repo.get!(Oban.Job, job_id).args
    assert args["object"]["data"]["actor"] == context.actor
    assert args["object"]["data"]["attachment"] == attachments
    assert args["object"]["data"]["id"] == object.data["id"]
    refute Map.has_key?(args["object"]["data"], "content")
    refute Map.has_key?(args["object"]["data"], "formerRepresentations")
  end

  test "objects with no attachments do not leave meaningless cleanup jobs", context do
    clear_config([:instance, :cleanup_attachments], true)
    assert {:ok, nil} = Object.cleanup_attachments(true, %{"object" => object(context)})
  end

  defp object(context, kind \\ :remote) do
    # These are object-layer fixtures, not posts or users sent to any protocol.
    data = %{
      "id" => "#{context.actor}/objects/#{Ecto.UUID.generate()}",
      "type" => "Note",
      "actor" => context.actor,
      "content" => "Deleted private fixture",
      "tag" => [],
      "attachment" => [],
      "formerRepresentations" => %{
        "type" => "OrderedCollection",
        "orderedItems" => [%{"type" => "Note", "content" => "Old private revision"}]
      }
    }

    data =
      if kind == :local do
        data
        |> Map.put(
          "id",
          "#{Pleroma.Web.Endpoint.url()}/objects/#{context.namespace}/#{Ecto.UUID.generate()}"
        )
        |> Map.put("actor", "#{Pleroma.Web.Endpoint.url()}/users/#{context.namespace}")
      else
        data
      end

    {:ok, object} = Object.create(data)
    object
  end

  defp edited_object(object) do
    Object.change(object, %{data: Map.put(object.data, "content", "New live revision")})
  end

  defp assert_tombstone(%Object{data: data}) do
    assert data["type"] == "Tombstone"
    refute Map.has_key?(data, "content")
    refute Map.has_key?(data, "formerRepresentations")
  end

  defp await_row_lock(updater, deleter) do
    deadline = System.monotonic_time(:millisecond) + 2_000
    await_row_lock(updater, deleter, deadline)
  end

  defp await_row_lock(updater, deleter, deadline) do
    rows =
      Repo.query!(
        "SELECT wait_event_type, pg_blocking_pids(pid) FROM pg_stat_activity WHERE pid = $1",
        [updater]
      ).rows

    case rows do
      [["Lock", blockers]] when is_list(blockers) ->
        deleter in blockers

      _ ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(10)
          await_row_lock(updater, deleter, deadline)
        else
          false
        end
    end
  end
end

# end of object_deletion_integrity_test.exs
