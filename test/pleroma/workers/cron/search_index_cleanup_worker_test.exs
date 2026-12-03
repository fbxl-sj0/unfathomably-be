# Unfathomably search maintenance
# File: search_index_cleanup_worker_test.exs
# Purpose: Prove bounded historical index repair and asynchronous recovery.
# Responsibilities: API wire contracts, failures, HA exclusion and visibility races.
# Does not publish activities or contact production search services.

defmodule Pleroma.Workers.Cron.SearchIndexCleanupWorkerTest do
  use Pleroma.DataCase

  import Mock
  import Mox, only: [stub: 3]
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.HTTP
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Search
  alias Pleroma.Search.IndexCleanupState
  alias Pleroma.Search.Meilisearch
  alias Pleroma.UnstubbedConfigMock, as: ConfigMock
  alias Pleroma.Workers.Cron.SearchIndexCleanupWorker, as: Worker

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

  test "valid documents advance a bounded page without reindexing" do
    object = insert(:note)

    with_wire(
      fn :post, "/indexes/objects/documents/fetch", payload ->
        assert payload == %{"offset" => 0, "limit" => 200, "fields" => ["id"]}
        page([object.id])
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().offset == 1
        assert checkpoint().pending_task_id == nil
        refute_received {:wire, :put, _path, _payload}
        refute_received {:wire, :post, "/indexes/objects/documents/delete-batch", _payload}
      end
    )
  end

  test "removes historical missing documents without scanning native objects" do
    with_wire(
      fn
        :post, "/indexes/objects/documents/fetch", _payload -> page(["orphan-document"])
        :post, "/indexes/objects/documents/delete-batch", ["orphan-document"] -> receipt(7)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 7
        assert checkpoint().pending_document_ids == ["orphan-document"]
        assert checkpoint().offset == 0
        assert Repo.aggregate(Object, :count) == 0
      end
    )
  end

  for changes <- [
        %{"to" => [], "cc" => []},
        %{"indexable" => false},
        %{"discoverable" => false},
        %{"type" => "Tombstone"},
        %{"content" => ""}
      ] do
    test "removes historical ineligible document #{inspect(changes)}" do
      object = changed_note(unquote(Macro.escape(changes)))
      key = to_string(object.id)

      with_wire(
        fn
          :post, "/indexes/objects/documents/fetch", _payload -> page([object.id])
          :post, "/indexes/objects/documents/delete-batch", [^key] -> receipt(7)
        end,
        fn ->
          assert :ok = perform()
          assert checkpoint().pending_document_ids == [key]
          assert Repo.get!(Object, object.id).data == object.data
        end
      )
    end
  end

  for status <- ["enqueued", "processing"] do
    test "does not repeat or advance #{status} deletion work" do
      put_pending()

      with_wire(fn :get, "/tasks/7", nil -> task(unquote(status)) end, fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 7
        assert checkpoint().offset == 20
        refute_received {:wire, :post, _path, _payload}
      end)
    end
  end

  test "confirmed deletion retains its offset so shifted documents are not skipped" do
    put_pending()

    with_wire(
      fn
        :get, "/tasks/7", nil -> task("succeeded")
        :post, "/indexes/objects/documents/fetch", %{"ids" => _ids} -> %{"results" => []}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().offset == 20
        assert checkpoint().pending_task_id == nil
        assert checkpoint().pending_document_ids == []
      end
    )
  end

  test "restores a document that became public while deletion was pending" do
    object = insert(:note)
    put_pending([to_string(object.id)])
    activities_before = Repo.aggregate(Activity, :count)

    with_wire(
      fn
        :get, "/tasks/7", nil ->
          task("succeeded")

        :post, "/indexes/objects/documents/fetch", %{"ids" => _ids} ->
          %{"results" => []}

        :put, "/indexes/objects/documents", [document] ->
          assert document["id"] == object.id
          receipt(8)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 8
        assert checkpoint().pending_document_ids == [to_string(object.id)]
        assert Repo.aggregate(Activity, :count) == activities_before
        assert_received {:wire, :put, "/indexes/objects/documents", [_document]}
      end
    )
  end

  test "failed restoration preserves remembered work for another attempt" do
    object = insert(:note)
    put_pending([to_string(object.id)])

    with_wire(
      fn
        :get, "/tasks/7", nil -> task("succeeded")
        :post, "/indexes/objects/documents/fetch", %{"ids" => _ids} -> %{"results" => []}
        :put, "/indexes/objects/documents", _payload -> {:http, 503}
      end,
      fn ->
        assert {:error, {:http, 503}} = perform()
        assert checkpoint().pending_task_id == 7
        assert checkpoint().pending_document_ids == [to_string(object.id)]
      end
    )
  end

  test "a pruned task receipt recovers the same checkpoint instead of pinning it forever" do
    put_pending()

    with_wire(
      fn
        :get, "/tasks/7", nil -> {:http, 404}
        :post, "/indexes/objects/documents/fetch", %{"ids" => _ids} -> %{"results" => []}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().offset == 20
        assert checkpoint().pending_task_id == nil
      end
    )
  end

  for status <- ["failed", "canceled"] do
    test "reports #{status} deletion instead of claiming cleanup succeeded" do
      put_pending()

      with_wire(
        fn
          :get, "/tasks/7", nil -> task(unquote(status))
          :post, "/indexes/objects/documents/fetch", %{"ids" => _ids} -> %{"results" => []}
        end,
        fn ->
          assert {:error, {:search_cleanup_task_failed, 7}} = perform()
          assert checkpoint().offset == 20
          assert checkpoint().pending_task_id == nil
        end
      )
    end
  end

  test "rejects a task for another index" do
    put_pending()

    with_wire(
      fn :get, "/tasks/7", nil -> Map.put(task("succeeded"), "indexUid", "books") end,
      fn ->
        assert {:error, :unexpected_search_cleanup_task} = perform()
        assert checkpoint().pending_task_id == 7
      end
    )
  end

  test "a failed asynchronous restoration keeps IDs and queues a fresh repair" do
    object = insert(:note)
    key = to_string(object.id)
    put_pending([key])

    with_wire(
      fn
        :get, "/tasks/7", nil -> Map.put(task("failed"), "type", "documentAdditionOrUpdate")
        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} -> %{"results" => []}
        :put, "/indexes/objects/documents", [_document] -> receipt(8)
      end,
      fn ->
        assert {:error, {:search_cleanup_task_failed, 7}} = perform()
        assert checkpoint().pending_task_id == 8
        assert checkpoint().pending_document_ids == [key]
      end
    )
  end

  test "confirmed current content retires the checkpoint without another PUT" do
    object = insert(:note)
    key = to_string(object.id)
    put_pending([key])
    document = object |> Search.object_to_search_data() |> Jason.encode!() |> Jason.decode!()

    with_wire(
      fn
        :get, "/tasks/7", nil ->
          Map.put(task("succeeded"), "type", "documentAdditionOrUpdate")

        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => [Map.put(document, "id", key)]}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == nil
        refute_received {:wire, :put, _path, _payload}
      end
    )
  end

  test "a post made private during restoration is deleted before checkpoint retirement" do
    object = changed_note(%{"to" => [], "cc" => []})
    key = to_string(object.id)
    put_pending([key])

    with_wire(
      fn
        :get, "/tasks/7", nil ->
          Map.put(task("succeeded"), "type", "documentAdditionOrUpdate")

        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => [%{"id" => object.id, "content" => "old public text"}]}

        :post, "/indexes/objects/documents/delete-batch", [^key] ->
          receipt(8)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 8
        assert checkpoint().pending_document_ids == [key]
      end
    )
  end

  test "edits during restoration are repaired from current content" do
    object = changed_note(%{"content" => "new public text"})
    key = to_string(object.id)
    put_pending([key])

    with_wire(
      fn
        :get, "/tasks/7", nil ->
          Map.put(task("succeeded"), "type", "documentAdditionOrUpdate")

        :post, "/indexes/objects/documents/fetch", %{"ids" => [^key]} ->
          %{"results" => [%{"id" => object.id, "content" => "old public text"}]}

        :put, "/indexes/objects/documents", [document] ->
          assert document["content"] == "new public text"
          receipt(8)
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 8
      end
    )
  end

  test "legacy confirmation bounds direct reads and preserves the remaining IDs" do
    ids = Enum.map(1..10, &"orphan-#{&1}")
    put_pending(ids)

    with_wire(
      fn
        :get, "/tasks/7", nil -> task("succeeded")
        :post, "/indexes/objects/documents/fetch", %{"ids" => ^ids} -> {:http, 400}
        :get, "/indexes/objects/documents/orphan-" <> _key, nil -> {:http, 404}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_document_ids == ["orphan-9", "orphan-10"]
        assert checkpoint().pending_task_id == 7
        refute_received {:wire, :get, "/indexes/objects/documents/orphan-9", _payload}
      end
    )
  end

  test "unrequested confirmation documents cannot retire or mutate work" do
    put_pending()

    with_wire(
      fn
        :get, "/tasks/7", nil ->
          task("succeeded")

        :post, "/indexes/objects/documents/fetch", _payload ->
          %{"results" => [%{"id" => "other"}]}
      end,
      fn ->
        assert {:error, :invalid_search_cleanup_confirmation} = perform()
        assert checkpoint().pending_task_id == 7
        refute_received {:wire, :put, _path, _payload}
        refute_received {:wire, :post, "/indexes/objects/documents/delete-batch", _payload}
      end
    )
  end

  test "empty pages restart the cyclic scan" do
    {:ok, state} = IndexCleanupState.load()
    {:ok, _state} = IndexCleanupState.update(state, %{offset: 20})

    with_wire(fn :post, "/indexes/objects/documents/fetch", _payload -> page([], 20) end, fn ->
      assert :ok = perform()
      assert checkpoint().offset == 0
    end)
  end

  for status <- [404, 405] do
    test "falls back to the older GET document endpoint only for #{status}" do
      with_wire(
        fn
          :post, "/indexes/objects/documents/fetch", _payload ->
            {:http, unquote(status)}

          :get, "/indexes/objects/documents?" <> query, nil ->
            assert URI.decode_query(query) == %{
                     "offset" => "0",
                     "limit" => "200",
                     "fields" => "id"
                   }

            page([])
        end,
        fn ->
          assert :ok = perform()
        end
      )
    end
  end

  for status <- [401, 403, 429, 503] do
    test "preserves #{status} fetch failures without authentication fallback" do
      with_wire(
        fn :post, "/indexes/objects/documents/fetch", _payload -> {:http, unquote(status)} end,
        fn ->
          assert {:error, {:http, unquote(status)}} = perform()
          assert checkpoint().offset == 0
          refute_received {:wire, :get, _path, _payload}
        end
      )
    end
  end

  test "rejects malformed and duplicate page IDs without deletion" do
    for documents <- [
          [%{"id" => nil}],
          [%{"id" => "unsafe/path"}],
          [%{"id" => 1}, %{"id" => "1"}]
        ] do
      with_wire(
        fn :post, "/indexes/objects/documents/fetch", _payload ->
          %{"results" => documents, "offset" => 0, "limit" => 200}
        end,
        fn ->
          assert {:error, _reason} = perform()
          assert checkpoint().offset == 0
          refute_received {:wire, :post, "/indexes/objects/documents/delete-batch", _payload}
        end
      )
    end
  end

  test "rejects wrong-offset or over-limit pages" do
    for response <- [
          page([], 1),
          %{"results" => Enum.map(1..201, &%{"id" => &1}), "offset" => 0, "limit" => 200}
        ] do
      with_wire(fn :post, "/indexes/objects/documents/fetch", _payload -> response end, fn ->
        assert {:error, :invalid_search_cleanup_page} = perform()
        assert checkpoint().offset == 0
      end)
    end
  end

  test "caps an excessive configured batch" do
    clear_config([Worker, :batch_size], 100_000)

    with_wire(
      fn :post, "/indexes/objects/documents/fetch", payload ->
        assert payload["limit"] == 500
        %{"results" => [], "offset" => 0, "limit" => 500}
      end,
      fn -> assert :ok = perform() end
    )
  end

  test "accepts a bounded legacy list response and uid receipt" do
    with_wire(
      fn
        :post, "/indexes/objects/documents/fetch", _payload -> {:http, 405}
        :get, "/indexes/objects/documents?" <> _query, nil -> [%{"id" => "old-orphan"}]
        :post, "/indexes/objects/documents/delete-batch", ["old-orphan"] -> %{"uid" => 0}
      end,
      fn ->
        assert :ok = perform()
        assert checkpoint().pending_task_id == 0
      end
    )
  end

  test "invalid deletion receipts do not advance or record completed work" do
    with_wire(
      fn
        :post, "/indexes/objects/documents/fetch", _payload ->
          page(["orphan"])

        :post, "/indexes/objects/documents/delete-batch", ["orphan"] ->
          %{"taskUid" => 7, "status" => "failed"}
      end,
      fn ->
        assert {:error, :invalid_search_cleanup_task_receipt} = perform()
        assert checkpoint().offset == 0
        assert checkpoint().pending_task_id == nil
      end
    )
  end

  test "noncanonical and overflowing numeric keys never enter the native bigint query" do
    with_wire(
      fn
        :post, "/indexes/objects/documents/fetch", _payload ->
          page(["0001", "9223372036854775808"])

        :post, "/indexes/objects/documents/delete-batch", keys ->
          assert keys == ["0001", "9223372036854775808"]
          receipt(7)
      end,
      fn -> assert :ok = perform() end
    )
  end

  test "disabled cleanup does not create checkpoint state or contact search" do
    clear_config([Worker, :enabled], false)

    with_wire(fn _method, _path, _payload -> flunk("disabled cleanup contacted search") end, fn ->
      assert :ok = perform()
      assert Repo.aggregate(IndexCleanupState, :count) == 0
    end)
  end

  test "another search backend does not create checkpoint state" do
    clear_config([Search, :module], Pleroma.Search.DatabaseSearch)

    with_wire(
      fn _method, _path, _payload -> flunk("other backend contacted Meilisearch") end,
      fn ->
        assert :ok = perform()
        assert Repo.aggregate(IndexCleanupState, :count) == 0
      end
    )
  end

  test "busy HA lock yields without creating state or scheduling deletion" do
    with_mock Repo, [:passthrough],
      query: fn "SELECT pg_try_advisory_xact_lock(hashtext($1))", _params, _options ->
        {:ok, %{rows: [[false]]}}
      end do
      assert {:snooze, 30} = perform()
      assert Repo.aggregate(IndexCleanupState, :count) == 0
    end
  end

  test "a long pending job still prevents minute-by-minute queue amplification" do
    old = DateTime.add(DateTime.utc_now(), -7_200, :second)

    assert {:ok, first} =
             %{}
             |> Worker.new()
             |> Ecto.Changeset.change(inserted_at: old)
             |> Oban.insert()

    assert {:ok, duplicate} = Oban.insert(Worker.new(%{}))
    assert duplicate.conflict?
    assert duplicate.id == first.id
  end

  defp perform, do: Worker.perform(%Oban.Job{})
  defp checkpoint, do: Repo.get!(IndexCleanupState, "objects")

  defp put_pending(ids \\ ["orphan"]) do
    {:ok, state} = IndexCleanupState.load()

    IndexCleanupState.update(state, %{
      offset: 20,
      pending_task_id: 7,
      pending_document_ids: ids
    })
  end

  defp changed_note(changes) do
    object = insert(:note)
    data = Map.merge(object.data, changes)
    object |> Ecto.Changeset.change(data: data) |> Repo.update!()
  end

  defp page(ids, offset \\ 0),
    do: %{"results" => Enum.map(ids, &%{"id" => &1}), "offset" => offset, "limit" => 200}

  defp receipt(uid), do: %{"taskUid" => uid, "status" => "enqueued", "indexUid" => "objects"}

  defp task(status),
    do: %{"uid" => 7, "status" => status, "type" => "documentDeletion", "indexUid" => "objects"}

  defp with_wire(reply, callback) do
    owner = self()

    request = fn method, url, body, _headers, _options ->
      uri = URI.parse(url)
      endpoint = if uri.query, do: uri.path <> "?" <> uri.query, else: uri.path
      payload = if body in [nil, ""], do: nil, else: Jason.decode!(body)
      send(owner, {:wire, method, endpoint, payload})
      wire_response(reply.(method, endpoint, payload))
    end

    # Passthrough wrappers can retain calls to the original module. Mock each
    # public entry point used by the adapter so all methods reach this fixture.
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

# end of search_index_cleanup_worker_test.exs
