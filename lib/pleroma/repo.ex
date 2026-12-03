# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: lib/pleroma/repo.ex
# Purpose: Provide the PostgreSQL repository and bounded query helpers.
# Responsibilities: Stable cursors and commit-aligned cache/local stream effects.
# This file does not choose retention policy or perform federation side effects.

defmodule Pleroma.Repo do
  use Ecto.Repo,
    otp_app: :pleroma,
    adapter: Ecto.Adapters.Postgres,
    migration_timestamps: [type: :naive_datetime_usec]

  import Ecto.Query

  require Logger

  @cache_callbacks_key {__MODULE__, :after_commit_cache}

  # Ecto's legacy transaction/2 delegates to transact/2. Wrapping that common
  # entry point preserves function/Multi results and avoids flushing callbacks
  # when only an inner transaction has returned.
  defoverridable transact: 2

  def transact(fun_or_multi, opts) do
    if in_transaction?() do
      super(fun_or_multi, opts)
    else
      previous = Process.get(@cache_callbacks_key)
      Process.put(@cache_callbacks_key, %{repo: get_dynamic_repo(), callbacks: %{}, streams: %{}})

      try do
        result = super(fun_or_multi, opts)
        journal = Process.delete(@cache_callbacks_key)

        if match?({:ok, _}, result) do
          Enum.each(journal.callbacks, fn {key, callback} ->
            run_cache_callback(key, callback)
          end)

          # Clients may reload as soon as they receive a stream event. Finish
          # the committed cache effects before announcing the final state.
          Enum.each(journal.streams, fn {key, callback} ->
            run_commit_callback(:stream, key, callback)
          end)
        end

        result
      after
        if is_nil(previous) do
          Process.delete(@cache_callbacks_key)
        else
          Process.put(@cache_callbacks_key, previous)
        end
      end
    end
  end

  @doc """
  Runs an idempotent cache effect after the owning transaction commits.

  Outside a transaction the effect runs immediately. Inside one, repeated keys
  replace the earlier callback. Callbacks have no ordering contract and should
  capture identifiers, not object bodies. This is not a federation/event outbox.
  Exceptions, rollbacks and failed Multi steps discard the entire journal.
  Cache failures are logged; they cannot roll back data already committed.
  """
  @spec after_commit_cache(term(), (-> term())) :: term()
  def after_commit_cache(key, callback) when is_function(callback, 0) do
    if in_transaction?() do
      case Process.get(@cache_callbacks_key) do
        %{repo: repo, callbacks: callbacks} = journal ->
          if repo != get_dynamic_repo() do
            raise ArgumentError, "cache callback belongs to a different repository transaction"
          end

          Process.put(@cache_callbacks_key, %{
            journal
            | callbacks: Map.put(callbacks, key, callback)
          })

          {:ok, :deferred}

        nil ->
          raise ArgumentError, "cache callbacks require a transaction owned by Pleroma.Repo"
      end
    else
      run_cache_callback(key, callback)
    end
  end

  defp run_cache_callback(key, callback) do
    run_commit_callback(:cache, key, callback)
  end

  @doc """
  Publishes a best-effort local stream effect after the owning outer commit.

  Cache effects run first. Repeated stream keys retain the final callback, so
  intermediate states inside one transaction do not appear as committed events.
  Capture identifiers and reload current state rather than retaining profiles.
  Rollback, exception and failed Multi steps discard these effects.

  This is not a durable protocol/event outbox. A process death after SQL commit
  can lose transient WebSocket delivery; clients must still recover by reloading.
  Federation and durable repair work belong in transactional background jobs.
  """
  @spec after_commit_stream(term(), (-> term())) :: term()
  def after_commit_stream(key, callback) when is_function(callback, 0) do
    if in_transaction?() do
      case Process.get(@cache_callbacks_key) do
        %{repo: repo, streams: streams} = journal ->
          if repo != get_dynamic_repo() do
            raise ArgumentError, "stream callback belongs to a different repository transaction"
          end

          Process.put(@cache_callbacks_key, %{journal | streams: Map.put(streams, key, callback)})
          {:ok, :deferred}

        nil ->
          raise ArgumentError, "stream callbacks require a transaction owned by Pleroma.Repo"
      end
    else
      run_commit_callback(:stream, key, callback)
    end
  end

  defp run_commit_callback(kind, key, callback) do
    case callback.() do
      {:error, reason} = error ->
        log_commit_callback_failure(kind, key, reason)
        error

      result ->
        result
    end
  rescue
    exception ->
      log_commit_callback_failure(kind, key, exception)
      {:error, callback_failure_reason(kind)}
  catch
    failure_kind, reason ->
      log_commit_callback_failure(kind, key, {failure_kind, reason})
      {:error, callback_failure_reason(kind)}
  end

  defp callback_failure_reason(:cache), do: :cache_callback_failed
  defp callback_failure_reason(:stream), do: :stream_callback_failed

  defp log_commit_callback_failure(kind, key, reason) do
    label = if kind == :cache, do: "Cache", else: "Stream"

    Logger.warning(
      label <>
        " callback failed after commit for " <>
        inspect(key, limit: 4, printable_limit: 200) <>
        ": " <> inspect(reason, limit: 5, printable_limit: 200)
    )
  end

  @doc """
  Dynamically loads the repository url from the
  DATABASE_URL environment variable.
  """
  def init(_, opts) do
    {:ok, Keyword.put(opts, :url, System.get_env("DATABASE_URL"))}
  end

  @doc "find resource based on prepared query"
  @spec find_resource(Ecto.Query.t()) :: {:ok, struct()} | {:error, :not_found}
  def find_resource(%Ecto.Query{} = query) do
    case __MODULE__.one(query) do
      nil -> {:error, :not_found}
      resource -> {:ok, resource}
    end
  end

  def find_resource(_query), do: {:error, :not_found}

  @doc """
  Gets association from cache or loads if need

  ## Examples

    iex> Repo.get_assoc(token, :user)
    %User{}

  """
  @spec get_assoc(struct(), atom()) :: {:ok, struct()} | {:error, :not_found}
  def get_assoc(resource, association) do
    case __MODULE__.preload(resource, association) do
      %{^association => assoc} when not is_nil(assoc) -> {:ok, assoc}
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Returns a lazy enumerable that emits all entries from the data store matching the given query.

  `returns_as` use to group records. use the `batches` option to fetch records in bulk.

  The stream owns ascending primary-key order. Existing query ordering is removed
  because an ID cursor cannot safely advance through a different sort order.
  The first batch has no ID boundary; imported zero or negative IDs are valid.
  An initial offset is applied once, not reapplied after every cursor advance.

  ## Examples

  # fetch records one-by-one
  iex> Pleroma.Repo.chunk_stream(Pleroma.Activity.Queries.by_actor(ap_id), 500)

  # fetch records in bulk
  iex> Pleroma.Repo.chunk_stream(Pleroma.Activity.Queries.by_actor(ap_id), 500, :batches)
  """
  @spec chunk_stream(Ecto.Query.t(), pos_integer(), :one | :batches, keyword()) :: Enumerable.t()
  def chunk_stream(query, chunk_size, returns_as \\ :one, query_options \\ [])

  def chunk_stream(query, chunk_size, returns_as, query_options)
      when is_integer(chunk_size) and chunk_size > 0 and returns_as in [:one, :batches] and
             is_list(query_options) do
    query =
      query
      |> exclude(:order_by)
      |> order_by(asc: :id)
      |> limit(^chunk_size)

    # We don't actually need start and end functions of resource streaming,
    # but it seems to be the only way to not fetch records one-by-one and
    # have individual records be the elements of the stream, instead of
    # lists of records
    Stream.resource(
      fn -> nil end,
      fn
        last_id ->
          batch_query =
            if is_nil(last_id) do
              query
            else
              query
              |> exclude(:offset)
              |> where([record], record.id > ^last_id)
            end

          batch_query
          |> all(query_options)
          |> case do
            [] ->
              {:halt, last_id}

            records ->
              last_id = List.last(records).id

              if returns_as == :one do
                {records, last_id}
              else
                {[records], last_id}
              end
          end
      end,
      fn _ -> :ok end
    )
  end

  def chunk_stream(_query, _chunk_size, _returns_as, _query_options) do
    raise ArgumentError,
          "chunk_stream requires a positive integer batch size, :one or :batches, and query options"
  end
end

# end of lib/pleroma/repo.ex
