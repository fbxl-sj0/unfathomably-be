# Unfathomably search maintenance
# File: search_index_cleanup_worker.ex
# Purpose: Reconcile historical Meilisearch documents with current native objects.
# Responsibilities: Bounded ID scans, HA exclusion and asynchronous task recovery.
# Does not delete native objects, rebuild the index or publish user activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.SearchIndexCleanupWorker do
  use Pleroma.Workers.WorkerHelper,
    queue: "background",
    max_attempts: 3,
    unique: [
      period: :infinity,
      fields: [:worker],
      states: [:available, :scheduled, :retryable, :executing, :suspended]
    ]

  import Ecto.Query

  alias Pleroma.Config
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Search
  alias Pleroma.Search.IndexCleanupState
  alias Pleroma.Search.Meilisearch

  require Logger

  @default_batch_size 200
  # One page and at most one asynchronous repair are handled in each run.
  @worker_timeout 45_000
  @query_timeout 5_000
  # Cleanup and repair share the index lock so they cannot race external writes.
  @lock_namespace "pleroma:search-index-maintenance"
  # Confirm the complete projection produced by Search.object_to_search_data/1.
  # Omitting filter fields makes a successfully restored document look stale
  # forever, causing another identical PUT on every checkpoint recovery.
  @document_fields ~w[
    id content ap published is_reply has_media has_image has_video has_audio has_poll sensitive
  ]
  # Old servers without ID-filtered fetches must not require hundreds of HTTP
  # requests within one worker timeout. Retain the unexamined checkpoint tail.
  @legacy_confirmation_batch 8

  @impl Oban.Worker
  def timeout(_job), do: @worker_timeout

  @impl Oban.Worker
  def perform(%Oban.Job{}) do
    if enabled?() and Config.get([Search, :module]) == Meilisearch do
      case Repo.transaction(&run_locked/0, timeout: @worker_timeout) do
        {:ok, result} -> result
        {:error, reason} -> {:error, reason}
      end
    else
      :ok
    end
  end

  # The transaction-level lock is released after failures and process exits.
  # Both HA nodes share the checkpoint; a busy run must not enqueue more deletes.
  defp run_locked do
    with {:ok, %{rows: [[true]]}} <-
           Repo.query("SELECT pg_try_advisory_xact_lock(hashtext($1))", [@lock_namespace],
             timeout: @query_timeout
           ),
         {:ok, state} <- IndexCleanupState.load() do
      reconcile(state)
    else
      {:ok, %{rows: [[false]]}} -> {:snooze, 30}
      {:error, reason} -> {:error, reason}
    end
  end

  defp reconcile(%IndexCleanupState{pending_task_id: nil} = state), do: scan_page(state)

  defp reconcile(%IndexCleanupState{} = state) do
    with {:ok, task} <- Meilisearch.meili_get("tasks/#{state.pending_task_id}"),
         :ok <- validate_task(task, state.pending_task_id) do
      handle_task(task["status"], state)
    else
      # Meilisearch can prune completed task receipts while this service is down.
      # Recheck remembered objects and the same offset instead of getting stuck.
      {:error, {:http, 404}} -> finish_pending(state)
      {:error, reason} -> {:error, reason}
    end
  end

  defp validate_task(task, uid) when is_map(task) do
    received_uid = Map.get(task, "uid", Map.get(task, "taskUid"))

    if received_uid == uid and Map.get(task, "indexUid", "objects") == "objects" and
         Map.get(task, "type", "documentDeletion") in [
           "documentDeletion",
           "documentAdditionOrUpdate"
         ] do
      :ok
    else
      {:error, :unexpected_search_cleanup_task}
    end
  end

  defp validate_task(_task, _uid), do: {:error, :unexpected_search_cleanup_task}

  defp handle_task(status, _state) when status in ["enqueued", "processing"], do: :ok
  defp handle_task("succeeded", state), do: finish_pending(state)

  defp handle_task(status, state) when status in ["failed", "canceled"] do
    with :ok <- finish_pending(state) do
      {:error, {:search_cleanup_task_failed, state.pending_task_id}}
    end
  end

  defp handle_task(_status, _state), do: {:error, :unexpected_search_cleanup_task_status}

  defp finish_pending(state) do
    # Enqueueing is not completion. Keep the IDs across deletion, restoration,
    # failure and pruned receipts until actual documents match current SQL data.
    # This also repairs edits and visibility changes during an asynchronous PUT.
    # Normal indexing still owns changes after confirmation; this is not a
    # global serialization guarantee between SQL and the external index.
    with {:ok, ids, documents} <- confirmation_documents(state.pending_document_ids) do
      reconcile_confirmation(state, ids, documents)
    end
  end

  defp confirmation_documents(ids) do
    payload = %{"ids" => ids, "limit" => length(ids), "fields" => @document_fields}

    case Meilisearch.meili_post("indexes/objects/documents/fetch", payload) do
      {:ok, %{"results" => documents}} ->
        with {:ok, indexed} <- confirmation_map(documents, ids), do: {:ok, ids, indexed}

      {:error, {:http, status}} when status in [400, 404, 405] ->
        legacy_confirmation(Enum.take(ids, @legacy_confirmation_batch))

      {:ok, _response} ->
        {:error, :invalid_search_cleanup_confirmation}

      error ->
        error
    end
  end

  defp confirmation_map(documents, ids) when is_list(documents) do
    with true <- length(documents) <= length(ids),
         {:ok, keys} <- document_ids(documents),
         true <- Enum.all?(keys, &(&1 in ids)) do
      {:ok, Map.new(Enum.zip(keys, documents))}
    else
      _ -> {:error, :invalid_search_cleanup_confirmation}
    end
  end

  defp confirmation_map(_documents, _ids),
    do: {:error, :invalid_search_cleanup_confirmation}

  defp legacy_confirmation(ids) do
    Enum.reduce_while(ids, {:ok, ids, %{}}, &confirm_legacy_document/2)
  end

  defp confirm_legacy_document(key, {:ok, ids, documents}) do
    case Meilisearch.meili_get("indexes/objects/documents/#{URI.encode_www_form(key)}") do
      {:ok, document} ->
        case confirmation_map([document], [key]) do
          {:ok, indexed} -> {:cont, {:ok, ids, Map.merge(documents, indexed)}}
          error -> {:halt, error}
        end

      {:error, {:http, 404}} ->
        {:cont, {:ok, ids, documents}}

      error ->
        {:halt, error}
    end
  end

  defp reconcile_confirmation(state, ids, documents) do
    objects = current_objects(ids)

    desired =
      Map.new(ids, fn key ->
        object =
          case native_object_id(key) do
            [id] -> Map.get(objects, id)
            [] -> nil
          end

        {key, object |> Search.object_to_search_data() |> wire_document()}
      end)

    obsolete = Enum.filter(ids, &(is_nil(desired[&1]) and Map.has_key?(documents, &1)))

    replacements =
      ids
      |> Enum.filter(
        &(not is_nil(desired[&1]) and not confirmed_document?(documents[&1], desired[&1]))
      )
      |> Enum.map(&desired[&1])

    repair_confirmation(state, ids, obsolete, replacements)
  end

  defp wire_document(nil), do: nil
  defp wire_document(document), do: document |> Jason.encode!() |> Jason.decode!()

  defp confirmed_document?(document, desired) when is_map(document) do
    # Meilisearch permits a numeric primary key to be returned as a string.
    document |> Map.take(@document_fields) |> Map.put("id", desired["id"]) == desired
  end

  defp confirmed_document?(_document, _desired), do: false

  defp repair_confirmation(state, _ids, [_ | _] = obsolete, _replacements) do
    with {:ok, receipt} <-
           Meilisearch.meili_post("indexes/objects/documents/delete-batch", obsolete) do
      remember_repair(state, receipt)
    end
  end

  defp repair_confirmation(state, _ids, [], [_ | _] = replacements) do
    with {:ok, receipt} <- Meilisearch.meili_put("indexes/objects/documents", replacements) do
      remember_repair(state, receipt)
    end
  end

  defp repair_confirmation(state, ids, [], []) do
    remaining = state.pending_document_ids -- ids

    result =
      if remaining == [],
        do: clear_pending(state),
        else: IndexCleanupState.update(state, %{pending_document_ids: remaining})

    with {:ok, _state} <- result, do: :ok
  end

  defp remember_repair(state, receipt) do
    with {:ok, uid} <- deletion_task_id(receipt),
         {:ok, _state} <- IndexCleanupState.update(state, %{pending_task_id: uid}) do
      :ok
    end
  end

  defp clear_pending(state) do
    IndexCleanupState.update(state, %{pending_task_id: nil, pending_document_ids: []})
  end

  defp scan_page(state) do
    size = batch_size()

    with {:ok, page} <- fetch_page(state.offset, size),
         {:ok, ids} <- page_document_ids(page, state.offset, size) do
      reconcile_page(state, ids)
    end
  end

  defp fetch_page(offset, size) do
    payload = %{"offset" => offset, "limit" => size, "fields" => ["id"]}

    case Meilisearch.meili_post("indexes/objects/documents/fetch", payload) do
      {:error, {:http, status}} when status in [404, 405] ->
        query = URI.encode_query(%{"offset" => offset, "limit" => size, "fields" => "id"})
        Meilisearch.meili_get("indexes/objects/documents?#{query}")

      result ->
        result
    end
  end

  defp page_document_ids(%{"results" => documents, "offset" => offset} = page, offset, size)
       when is_list(documents) do
    limit = page["limit"]

    if is_integer(limit) and limit > 0 and limit <= size and length(documents) <= limit do
      document_ids(documents)
    else
      {:error, :invalid_search_cleanup_page}
    end
  end

  # Older document-list endpoints returned a bare list rather than a page map.
  defp page_document_ids(documents, _offset, size)
       when is_list(documents) and length(documents) <= size,
       do: document_ids(documents)

  defp page_document_ids(_page, _offset, _size), do: {:error, :invalid_search_cleanup_page}

  defp document_ids(documents) do
    result = Enum.reduce_while(documents, {:ok, []}, &collect_document_id/2)

    case result do
      {:ok, ids} -> unique_document_ids(ids)
      error -> error
    end
  end

  defp collect_document_id(%{"id" => id}, {:ok, ids}) when is_binary(id) or is_integer(id) do
    key = to_string(id)

    if IndexCleanupState.document_key?(key) do
      {:cont, {:ok, [key | ids]}}
    else
      {:halt, {:error, :invalid_search_cleanup_document_id}}
    end
  end

  defp collect_document_id(_document, _acc),
    do: {:halt, {:error, :invalid_search_cleanup_document_id}}

  defp unique_document_ids(ids) do
    if length(ids) == length(Enum.uniq(ids)) do
      {:ok, Enum.reverse(ids)}
    else
      {:error, :duplicate_search_cleanup_document_id}
    end
  end

  defp reconcile_page(state, []) do
    with {:ok, _state} <- IndexCleanupState.update(state, %{offset: 0}) do
      :ok
    end
  end

  defp reconcile_page(state, ids) do
    objects = current_objects(ids)
    obsolete = Enum.reject(ids, &indexable_document?(&1, objects))
    update_page(state, ids, obsolete)
  end

  defp update_page(state, ids, []) do
    with {:ok, _state} <- IndexCleanupState.update(state, %{offset: state.offset + length(ids)}) do
      :ok
    end
  end

  defp update_page(state, _ids, obsolete) do
    with {:ok, receipt} <-
           Meilisearch.meili_post("indexes/objects/documents/delete-batch", obsolete),
         {:ok, uid} <- deletion_task_id(receipt),
         {:ok, _state} <-
           IndexCleanupState.update(state, %{
             pending_task_id: uid,
             pending_document_ids: obsolete
           }) do
      Logger.info("Search index cleanup queued #{length(obsolete)} obsolete documents")
      :ok
    end
  end

  defp deletion_task_id(receipt) when is_map(receipt) do
    uid = Map.get(receipt, "taskUid", Map.get(receipt, "uid"))

    if is_integer(uid) and uid >= 0 and uid <= IndexCleanupState.max_integer() and
         Map.get(receipt, "status", "enqueued") == "enqueued" and
         Map.get(receipt, "indexUid", "objects") == "objects" do
      {:ok, uid}
    else
      {:error, :invalid_search_cleanup_task_receipt}
    end
  end

  defp deletion_task_id(_receipt), do: {:error, :invalid_search_cleanup_task_receipt}

  defp current_objects(ids) do
    native_ids = Enum.flat_map(ids, &native_object_id/1)
    load_objects(native_ids)
  end

  defp load_objects([]), do: %{}

  defp load_objects(ids) do
    Object
    |> where([object], object.id in ^ids)
    |> Repo.all(timeout: @query_timeout)
    |> Map.new(&{&1.id, &1})
  end

  defp native_object_id(key) do
    case Integer.parse(key) do
      {id, ""} when id > 0 -> canonical_object_id(id, key)
      _result -> []
    end
  end

  defp canonical_object_id(id, key) do
    if id <= IndexCleanupState.max_integer() and Integer.to_string(id) == key, do: [id], else: []
  end

  defp indexable_document?(key, objects) do
    case native_object_id(key) do
      [id] -> indexable_object?(Map.get(objects, id))
      [] -> false
    end
  end

  defp indexable_object?(%Object{} = object), do: not is_nil(Search.object_to_search_data(object))
  defp indexable_object?(_object), do: false

  defp enabled?, do: Config.get([__MODULE__, :enabled], true)

  defp batch_size do
    value = Config.get([__MODULE__, :batch_size], @default_batch_size)
    bounded_batch_size(value)
  end

  defp bounded_batch_size(value) when is_integer(value) and value > 0,
    do: min(value, IndexCleanupState.max_batch_size())

  defp bounded_batch_size(_value), do: @default_batch_size
end

# end of search_index_cleanup_worker.ex
