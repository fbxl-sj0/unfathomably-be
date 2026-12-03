# Unfathomably search maintenance
# File: search_index_repair_worker_test.exs
# Purpose: Prove SQL-side Meilisearch repair is bounded and restart-safe.
# Responsibilities: Check missing/stale docs, async confirmation and privacy.
# Does not publish activities or contact production search services.

defmodule Pleroma.Workers.Cron.SearchIndexRepairWorkerTest do
  use Pleroma.DataCase

  import Mock
  import Mox, only: [stub: 3]
  import Pleroma.Factory

  alias Pleroma.HTTP
  alias Pleroma.Repo
  alias Pleroma.Search
  alias Pleroma.Search.IndexCleanupState
  alias Pleroma.Search.Meilisearch
  alias Pleroma.UnstubbedConfigMock, as: ConfigMock
  alias Pleroma.Workers.Cron.SearchIndexRepairWorker, as: Worker

  setup do
    clear_config([Worker, :enabled], true)
    clear_config([Worker, :batch_size], 200)
    clear_config([Search, :module], Meilisearch)

    ConfigMock
    |> stub(:get, fn
      [Meilisearch, :url], nil -> "https://search.example"
      [Meilisearch, :private_key], nil -> nil
    end)

    :ok
  end

  test "repairs a missing public document and advances only after task confirmation" do
    object = insert(:note)
    key = to_string(object.id)
    expected = wire(object)

    with_wire(
      fn
        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => []}

        :put, "/indexes/objects/documents", [document] ->
          assert document == expected
          receipt(8)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().offset == object.id
        assert checkpoint().pending_task_id == 8
        assert checkpoint().pending_document_ids == [key]
      end
    )
  end

  test "matching documents advance the SQL cursor without a rewrite" do
    object = insert(:note)
    key = to_string(object.id)
    document = Map.put(wire(object), "id", key)

    with_wire(
      fn :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
        %{"results" => [document]}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().offset == object.id
        refute_received {:wire, :put, _path, _payload}
      end
    )
  end

  test "confirmed updates retire pending IDs and preserve the SQL cursor" do
    object = insert(:note)
    key = to_string(object.id)
    put_pending(object.id, [key])
    document = Map.put(wire(object), "id", key)

    with_wire(
      fn
        :get, "/tasks/8", nil ->
          task("succeeded")

        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => [document]}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().offset == object.id
        assert checkpoint().pending_task_id == nil
        assert checkpoint().pending_document_ids == []
      end
    )
  end

  test "edits during async repair queue the current projection" do
    object = insert(:note)
    key = to_string(object.id)
    put_pending(object.id, [key])
    changed = changed_note_for(object, %{"content" => "edited after the scan"})
    old = Map.put(wire(changed), "content", "old indexed content")
    expected = wire(changed)

    with_wire(
      fn
        :get, "/tasks/8", nil ->
          task("succeeded")

        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => [old]}

        :put, "/indexes/objects/documents", [document] ->
          assert document["content"] == expected["content"]
          receipt(9)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 9
        assert checkpoint().offset == object.id
      end
    )
  end

  test "a post made private during repair is deleted, not restored" do
    object = insert(:note)
    key = to_string(object.id)
    old = Map.put(wire(object), "content", "previous public content")
    put_pending(object.id, [key])
    _private = changed_note_for(object, %{"to" => [], "cc" => []})

    with_wire(
      fn
        :get, "/tasks/8", nil ->
          task("succeeded")

        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => [old]}

        :post, "/indexes/objects/documents/delete-batch", [^key] ->
          receipt(9)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 9
        assert checkpoint().offset == object.id
        refute_received {:wire, :put, _path, _payload}
      end
    )
  end

  test "disabled repair does not create state or contact search" do
    clear_config([Worker, :enabled], false)

    with_wire(fn _method, _path, _payload -> flunk("disabled repair contacted search") end, fn ->
      assert :ok = perform()
      assert Repo.aggregate(IndexCleanupState, :count) == 0
    end)
  end

  test "another search backend does not create repair state" do
    clear_config([Search, :module], Pleroma.Search.DatabaseSearch)

    with_wire(
      fn _method, _path, _payload -> flunk("other backend contacted Meilisearch") end,
      fn ->
        assert :ok = perform()
        assert Repo.aggregate(IndexCleanupState, :count) == 0
      end
    )
  end

  defp perform, do: Worker.perform(%Oban.Job{})
  defp checkpoint, do: Repo.get!(IndexCleanupState, "objects_repair")

  defp put_pending(cursor, ids) do
    {:ok, state} = IndexCleanupState.load("objects_repair")

    IndexCleanupState.update(state, %{
      offset: cursor,
      pending_task_id: 8,
      pending_document_ids: ids
    })
  end

  defp changed_note_for(object, changes) do
    data = Map.merge(object.data, changes)
    object |> Ecto.Changeset.change(data: data) |> Repo.update!()
  end

  defp wire(object),
    do: object |> Search.object_to_search_data() |> Jason.encode!() |> Jason.decode!()

  defp task(status),
    do: %{
      "uid" => 8,
      "status" => status,
      "type" => "documentAdditionOrUpdate",
      "indexUid" => "objects"
    }

  defp receipt(uid), do: %{"taskUid" => uid, "status" => "enqueued", "indexUid" => "objects"}

  defp with_wire(reply, callback) do
    owner = self()

    request = fn method, url, body, _headers, _options ->
      uri = URI.parse(url)
      endpoint = if uri.query, do: uri.path <> "?" <> uri.query, else: uri.path
      payload = if body in [nil, ""], do: nil, else: Jason.decode!(body)
      send(owner, {:wire, method, endpoint, payload})
      wire_response(reply.(method, endpoint, payload))
    end

    with_mock HTTP, [:passthrough],
      get: fn url, headers -> request.(:get, url, "", headers, []) end,
      post: fn url, body, headers -> request.(:post, url, body, headers, []) end,
      request: request do
      callback.()
    end
  end

  defp wire_response({:http, status}), do: {:ok, %Tesla.Env{status: status, body: "{}"}}
  defp wire_response(payload), do: {:ok, %Tesla.Env{status: 200, body: Jason.encode!(payload)}}
end

# end of search_index_repair_worker_test.exs
