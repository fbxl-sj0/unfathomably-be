# Project: Unfathomably search maintenance
# File: search_index_repair_worker.ex
# Purpose: Restore missing or outdated public documents in the Meilisearch index.
# Responsibilities: Bounded SQL keyset scan, comparison and async task recovery.
# This worker does not index private objects, delete native data or publish posts.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.SearchIndexRepairWorker do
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
  @worker_timeout 45_000
  @query_timeout 5_000
  @lock_namespace "pleroma:search-index-maintenance"
  @legacy_batch_size 8
  @document_fields ~w[
    id content ap published is_reply has_media has_image has_video has_audio has_poll sensitive
  ]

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

  defp run_locked do
    with {:ok, %{rows: [[true]]}} <-
           Repo.query("SELECT pg_try_advisory_xact_lock(hashtext($1))", [@lock_namespace],
             timeout: @query_timeout
           ),
         {:ok, state} <- IndexCleanupState.load("objects_repair") do
      if state.pending_task_id, do: reconcile_pending(state), else: scan_page(state)
    else
      {:ok, %{rows: [[false]]}} -> {:snooze, 30}
      {:error, reason} -> {:error, reason}
    end
  end

  defp reconcile_pending(state) do
    with {:ok, task} <- Meilisearch.meili_get("tasks/#{state.pending_task_id}"),
         :ok <- validate_task(task, state.pending_task_id) do
      case task["status"] do
        status when status in ["enqueued", "processing"] ->
          :ok

        "succeeded" ->
          finish_pending(state)

        status when status in ["failed", "canceled"] ->
          with :ok <- finish_pending(state) do
            {:error, {:search_repair_task_failed, state.pending_task_id}}
          end

        _ ->
          {:error, :unexpected_search_repair_task_status}
      end
    else
      {:error, {:http, 404}} -> finish_pending(state)
      {:error, reason} -> {:error, reason}
    end
  end

  defp validate_task(task, uid) when is_map(task) do
    received_uid = Map.get(task, "uid", Map.get(task, "taskUid"))

    if received_uid == uid and Map.get(task, "indexUid", "objects") == "objects" and
         Map.get(task, "type", "documentAdditionOrUpdate") in [
           "documentAdditionOrUpdate",
           "documentDeletion"
         ] do
      :ok
    else
      {:error, :unexpected_search_repair_task}
    end
  end

  defp validate_task(_task, _uid), do: {:error, :unexpected_search_repair_task}

  defp scan_page(state) do
    size = batch_size()

    objects =
      Object
      |> where([object], object.id > ^state.offset)
      |> order_by([object], asc: object.id)
      |> limit(^size)
      |> Repo.all(timeout: @query_timeout)

    case objects do
      [] -> advance(state, 0)
      _ -> reconcile_page(state, objects)
    end
  end

  defp reconcile_page(state, objects) do
    documents = search_documents(objects)

    if documents == [] do
      advance(state, List.last(objects).id)
    else
      ids = document_keys(documents)
      cursor = List.last(documents)["id"]

      case indexed_documents(ids) do
        {:ok, indexed} ->
          compare_page(state, documents, ids, indexed, cursor)

        {:error, {:http, status}} when status in [400, 404, 405] ->
          reconcile_legacy_page(state, Enum.take(objects, @legacy_batch_size))

        error ->
          error
      end
    end
  end

  defp reconcile_legacy_page(state, objects) do
    documents = search_documents(objects)

    if documents == [] do
      advance(state, List.last(objects).id)
    else
      ids = document_keys(documents)
      cursor = List.last(documents)["id"]

      with {:ok, indexed} <- legacy_documents(ids) do
        compare_page(state, documents, ids, indexed, cursor)
      end
    end
  end

  defp compare_page(state, documents, ids, indexed, cursor) do
    replacements =
      Enum.reject(documents, fn document ->
        confirmed_document?(Map.get(indexed, to_string(document["id"])), document)
      end)

    if replacements == [] do
      advance(state, cursor)
    else
      with {:ok, receipt} <- Meilisearch.meili_put("indexes/objects/documents", replacements),
           {:ok, uid} <- task_id(receipt),
           {:ok, _state} <-
             IndexCleanupState.update(state, %{
               offset: cursor,
               pending_task_id: uid,
               pending_document_ids: ids
             }) do
        Logger.info("Search index repair queued #{length(replacements)} current documents")
        :ok
      end
    end
  end

  defp finish_pending(state) do
    ids = state.pending_document_ids

    with {:ok, indexed} <- indexed_documents(ids),
         {:ok, current} <- current_documents(ids) do
      obsolete = Enum.filter(ids, &(is_nil(current[&1]) and Map.has_key?(indexed, &1)))

      replacements =
        Enum.filter(ids, fn key ->
          expected = current[key]
          not is_nil(expected) and not confirmed_document?(indexed[key], expected)
        end)
        |> Enum.map(&current[&1])

      cond do
        obsolete != [] ->
          with {:ok, receipt} <-
                 Meilisearch.meili_post("indexes/objects/documents/delete-batch", obsolete),
               {:ok, uid} <- task_id(receipt),
               {:ok, _state} <- IndexCleanupState.update(state, %{pending_task_id: uid}) do
            :ok
          end

        replacements != [] ->
          with {:ok, receipt} <- Meilisearch.meili_put("indexes/objects/documents", replacements),
               {:ok, uid} <- task_id(receipt),
               {:ok, _state} <- IndexCleanupState.update(state, %{pending_task_id: uid}) do
            :ok
          end

        true ->
          with {:ok, _state} <-
                 IndexCleanupState.update(state, %{pending_task_id: nil, pending_document_ids: []}) do
            :ok
          end
      end
    end
  end

  defp current_documents(ids) do
    object_ids = Enum.flat_map(ids, &native_object_id/1)

    objects =
      case object_ids do
        [] ->
          []

        _ ->
          Object
          |> where([object], object.id in ^object_ids)
          |> Repo.all(timeout: @query_timeout)
      end

    current =
      objects
      |> search_documents()
      |> Map.new(&{to_string(&1["id"]), &1})

    {:ok, Map.new(ids, &{&1, current[&1]})}
  end

  defp search_documents(objects) do
    Enum.flat_map(objects, fn object ->
      case object |> Search.object_to_search_data() |> wire_document() do
        nil -> []
        document -> [document]
      end
    end)
  end

  defp indexed_documents([]), do: {:ok, %{}}

  defp indexed_documents(ids) do
    payload = %{"ids" => ids, "limit" => length(ids), "fields" => @document_fields}

    case Meilisearch.meili_post("indexes/objects/documents/fetch", payload) do
      {:ok, %{"results" => documents}} ->
        document_map(documents, ids)

      {:error, {:http, status}}
      when status in [400, 404, 405] and length(ids) <= @legacy_batch_size ->
        legacy_documents(ids)

      {:error, {:http, status}} when status in [400, 404, 405] ->
        {:error, :legacy_search_repair_batch_exceeded}

      {:ok, _response} ->
        {:error, :invalid_search_repair_response}

      error ->
        error
    end
  end

  defp legacy_documents(ids) do
    Enum.reduce_while(ids, {:ok, %{}}, fn key, {:ok, indexed} ->
      case Meilisearch.meili_get("indexes/objects/documents/#{URI.encode_www_form(key)}") do
        {:ok, document} ->
          case document_map([document], [key]) do
            {:ok, result} -> {:cont, {:ok, Map.merge(indexed, result)}}
            error -> {:halt, error}
          end

        {:error, {:http, 404}} ->
          {:cont, {:ok, indexed}}

        error ->
          {:halt, error}
      end
    end)
  end

  defp document_map(documents, ids) when is_list(documents) do
    with true <- length(documents) <= length(ids),
         {:ok, keys} <- document_ids(documents),
         true <- Enum.all?(keys, &(&1 in ids)) do
      {:ok, Map.new(Enum.zip(keys, documents))}
    else
      _ -> {:error, :invalid_search_repair_response}
    end
  end

  defp document_map(_documents, _ids), do: {:error, :invalid_search_repair_response}

  defp document_ids(documents) do
    result = Enum.reduce_while(documents, {:ok, []}, &collect_document_id/2)

    case result do
      {:ok, ids} ->
        if length(ids) == length(Enum.uniq(ids)),
          do: {:ok, Enum.reverse(ids)},
          else: {:error, :duplicate_search_repair_document_id}

      error ->
        error
    end
  end

  defp collect_document_id(%{"id" => id}, {:ok, ids}) when is_binary(id) or is_integer(id) do
    key = to_string(id)

    if IndexCleanupState.document_key?(key),
      do: {:cont, {:ok, [key | ids]}},
      else: {:halt, {:error, :invalid_search_repair_document_id}}
  end

  defp collect_document_id(_document, _acc),
    do: {:halt, {:error, :invalid_search_repair_document_id}}

  defp confirmed_document?(document, desired) when is_map(document) do
    document |> Map.take(@document_fields) |> Map.put("id", desired["id"]) == desired
  end

  defp confirmed_document?(_document, _desired), do: false

  defp document_keys(documents), do: Enum.map(documents, &to_string(&1["id"]))

  defp task_id(receipt) when is_map(receipt) do
    uid = Map.get(receipt, "taskUid", Map.get(receipt, "uid"))

    if is_integer(uid) and uid >= 0 and uid <= IndexCleanupState.max_integer() and
         Map.get(receipt, "status", "enqueued") == "enqueued" and
         Map.get(receipt, "indexUid", "objects") == "objects" do
      {:ok, uid}
    else
      {:error, :invalid_search_repair_task_receipt}
    end
  end

  defp task_id(_receipt), do: {:error, :invalid_search_repair_task_receipt}

  defp native_object_id(key) do
    case Integer.parse(key) do
      {id, ""} when id > 0 ->
        if id <= IndexCleanupState.max_integer() and Integer.to_string(id) == key do
          [id]
        else
          []
        end

      _ ->
        []
    end
  end

  defp advance(state, offset) do
    with {:ok, _state} <- IndexCleanupState.update(state, %{offset: offset}), do: :ok
  end

  defp wire_document(nil), do: nil
  defp wire_document(document), do: document |> Jason.encode!() |> Jason.decode!()

  defp enabled?, do: Config.get([__MODULE__, :enabled], true)

  defp batch_size do
    value = Config.get([__MODULE__, :batch_size], @default_batch_size)

    if is_integer(value) and value > 0,
      do: min(value, IndexCleanupState.max_batch_size()),
      else: @default_batch_size
  end
end

# end of search_index_repair_worker.ex
