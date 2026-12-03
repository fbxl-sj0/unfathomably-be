# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably search queue
# File: search_indexing_worker.ex
# Purpose: Dispatch indexing jobs without confusing lookup failures with absence.
# Responsibilities: Validate IDs, retain retryable failures and load backend callbacks.
# Does not interpret visibility policy or contact search without a backend adapter.

defmodule Pleroma.Workers.SearchIndexingWorker do
  use Pleroma.Workers.WorkerHelper, queue: "search_indexing"

  alias Pleroma.Config.Getting, as: Config
  alias Pleroma.Search.IndexCleanupState

  defguardp valid_job_id(id) when (is_binary(id) and byte_size(id) > 0) or is_integer(id)

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "add_to_index", "activity" => activity_id}})
      when valid_job_id(activity_id) do
    with %Pleroma.Activity{} = activity <- get_activity(activity_id) do
      search_module = Config.get([Pleroma.Search, :module])

      search_module.add_to_index(activity)
    else
      nil -> {:cancel, :activity_not_found}
      {:error, :invalid_activity_id} -> {:cancel, :invalid_activity_id}
    end
  end

  def perform(%Job{args: %{"op" => "remove_from_index", "object" => object_id}})
      when valid_job_id(object_id) do
    search_module = Config.get([Pleroma.Search, :module])

    case get_object(object_id) do
      %Pleroma.Object{} = object ->
        search_module.remove_from_index(object)

      nil ->
        # External indexes still hold their document after the SQL row is
        # pruned. Backends with a document-ID delete path can finish that work.
        remove_missing_object(search_module, object_id)

      {:error, :invalid_object_id} ->
        {:cancel, :invalid_object_id}
    end
  end

  def perform(%Job{}), do: :discard

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(5)

  defp remove_missing_object(search_module, object_id) do
    # A configured adapter may not have been called since boot. function_exported?
    # alone does not autoload its BEAM and can silently discard supported work.
    case Code.ensure_loaded(search_module) do
      {:module, _module} ->
        if function_exported?(search_module, :remove_from_index_id, 1) do
          search_module.remove_from_index_id(object_id)
        else
          {:cancel, :object_not_found}
        end

      {:error, reason} ->
        {:error, {:search_backend_unavailable, reason}}
    end
  end

  defp get_activity(activity_id) do
    Pleroma.Activity.get_by_id_with_object(activity_id)
  rescue
    _error in [Ecto.CastError, Ecto.Query.CastError] -> {:error, :invalid_activity_id}
  end

  defp get_object(object_id) do
    Pleroma.Object.get_by_id(object_id)
  rescue
    # Connection failures must reach Oban's retry handling, not the missing-row
    # deletion path. Historical index keys can be valid external document IDs
    # without fitting the current SQL primary-key type.
    _error in [Ecto.CastError, Ecto.Query.CastError] ->
      if IndexCleanupState.document_key?(to_string(object_id)),
        do: nil,
        else: {:error, :invalid_object_id}
  end
end

# end of search_indexing_worker.ex
