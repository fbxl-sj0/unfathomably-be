# Unfathomably remote-object scheduling
# File: remote_fetch_scheduler.ex
# Purpose: Reuse pending fetches without permanently suppressing later recovery.
# Owns transactional enqueue deduplication and bounded terminal-job cooldowns.
# Does not fetch objects, relax signature/SSRF checks or delete job history.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteFetchScheduler do
  @moduledoc "Race-aware scheduling for remote-object and quote fetch jobs."

  import Ecto.Query

  alias Oban.Job
  alias Pleroma.Config
  alias Pleroma.Repo
  alias Pleroma.Workers.RemoteFetchPlanWorker
  alias Pleroma.Workers.WorkerHelper

  require Logger

  @operations ["fetch_remote", "fetch_quote"]
  @pending_states ~w[available scheduled executing retryable suspended]
  @terminal_states ~w[completed cancelled discarded]
  @incomplete_unique [
    period: :infinity,
    states: [:available, :scheduled, :executing, :retryable, :suspended],
    keys: [:op, :id, :thread]
  ]
  # Five minutes prevents hot retries but allows a later request to recover.
  @default_cooldown_seconds 300
  @maximum_cooldown_seconds 86_400
  # Bound database waits inside incoming federation transactions.
  @query_timeout 5_000
  # Cover long protocol identifiers without accepting oversized job keys.
  @maximum_identifier_bytes 16_384

  def enqueue(worker, operation, parameters, options \\ []) do
    case enqueue_many(worker, [{operation, parameters, options}]) do
      {:ok, [job]} -> {:ok, job}
      {:error, _reason} = error -> error
    end
  end

  @doc """
  Schedule related requests atomically, returning jobs in request order.

  Each request is `{operation, parameters}` or `{operation, parameters, options}`.
  Inside an outer transaction, this returns one durable plan job instead of
  acquiring fetch-target locks. The plan creates actual fetch jobs after commit.
  """
  def enqueue_many(worker, []) when is_atom(worker), do: {:ok, []}

  def enqueue_many(worker, requests) when is_atom(worker) and is_list(requests) do
    with {:ok, prepared} <- prepare_requests(worker, requests) do
      schedule_prepared(prepared)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      # SQL exceptions can contain private target URLs or connection details.
      Logger.warning("Remote fetch scheduling failed (#{inspect(error.__struct__)})")
      {:error, :database_unavailable}
  end

  def enqueue_many(_worker, _requests),
    do: {:error, :invalid_fetch_request}

  @doc false
  def execute_plan(worker, requests) do
    if Repo.in_transaction?(),
      do: {:error, :nested_fetch_plan_transaction},
      else: enqueue_many(worker, requests)
  end

  defp schedule_prepared(prepared) do
    if Repo.in_transaction?() do
      # Reference discovery may occur several times inside one incoming
      # transaction. A durable plan avoids holding its target locks across
      # actor lookup, nested object creation or further reference discovery.
      RemoteFetchPlanWorker.enqueue_prepared(prepared)
    else
      Repo.transaction(fn ->
        lock_requests(prepared)
        Enum.map(prepared, &enqueue_locked/1)
      end)
    end
  end

  defp prepare_requests(worker, requests) do
    requests
    |> Enum.reduce_while({:ok, []}, fn request, {:ok, prepared} ->
      case prepare_request(worker, request) do
        {:ok, entry} -> {:cont, {:ok, [entry | prepared]}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> restore_request_order()
  end

  defp restore_request_order({:ok, prepared}), do: {:ok, Enum.reverse(prepared)}
  defp restore_request_order({:error, _reason} = error), do: error

  defp prepare_request(worker, {operation, parameters}),
    do: prepare_request(worker, {operation, parameters, []})

  defp prepare_request(worker, {operation, parameters, options})
       when operation in [:fetch_remote, :fetch_quote],
       do: prepare_request(worker, {Atom.to_string(operation), parameters, options})

  defp prepare_request(worker, {operation, parameters, options})
       when operation in @operations and is_map(parameters) and is_list(options) do
    with {:ok, parameters} <- normalize_parameters(parameters),
         true <-
           valid_identifier?(parameters["id"]) and valid_thread?(parameters) and
             Keyword.keyword?(options) do
      build_request(worker, operation, parameters, options)
    else
      _invalid -> {:error, :invalid_fetch_request}
    end
  end

  defp prepare_request(_worker, _request), do: {:error, :invalid_fetch_request}

  # WorkerHelper callers traditionally use atom keys, while stored Oban args
  # use JSON strings. Convert only existing keys, never create atoms, and reject
  # aliases such as :id plus "id" instead of making map order select a target.
  defp normalize_parameters(parameters) do
    Enum.reduce_while(parameters, {:ok, %{}}, &normalize_parameter/2)
  end

  defp normalize_parameter({key, value}, {:ok, parameters})
       when is_atom(key) or is_binary(key) do
    key = to_string(key)

    if Map.has_key?(parameters, key) do
      {:halt, {:error, :invalid_fetch_request}}
    else
      {:cont, {:ok, Map.put(parameters, key, value)}}
    end
  end

  defp normalize_parameter(_parameter, _parameters),
    do: {:halt, {:error, :invalid_fetch_request}}

  @doc false
  def valid_identifier?(id) when is_binary(id) do
    byte_size(id) > 0 and byte_size(id) <= @maximum_identifier_bytes and String.valid?(id)
  end

  def valid_identifier?(_id), do: false

  defp valid_thread?(parameters), do: parameters["thread"] in [nil, false, true]

  defp build_request(worker, operation, parameters, options) do
    options =
      (options ++ WorkerHelper.worker_args(:remote_fetcher))
      |> Keyword.put(:unique, @incomplete_unique)

    changeset = worker.new(Map.put(parameters, "op", operation), options)

    case changeset do
      %Ecto.Changeset{valid?: true} -> {:ok, prepared_request(changeset)}
      _invalid -> {:error, changeset}
    end
  end

  defp prepared_request(changeset) do
    args = Ecto.Changeset.get_field(changeset, :args)

    identity = %{
      worker: Ecto.Changeset.get_field(changeset, :worker),
      queue: Ecto.Changeset.get_field(changeset, :queue),
      operation: args["op"],
      id: args["id"],
      thread: args["thread"] == true
    }

    %{identity: identity, changeset: changeset, lock: identity_lock(identity)}
  end

  defp enqueue_locked(%{identity: identity, changeset: changeset}) do
    case matching_job(identity) do
      %Job{} = job -> %{job | conflict?: true}
      nil -> insert_job(changeset)
    end
  end

  defp insert_job(changeset) do
    case Oban.insert(changeset) do
      {:ok, %Job{id: id} = job} when is_integer(id) -> job
      # Oban Basic can return an unsaved conflict job when its own advisory
      # lock is busy. It is not durable work; callers must retry the batch.
      {:ok, %Job{}} -> Repo.rollback(:enqueue_busy)
      {:error, reason} -> Repo.rollback(reason)
    end
  end

  defp identity_lock(identity) do
    # Both HA nodes share this signed 64-bit PostgreSQL lock namespace. Depth
    # and discovery source are not identities. Ownership lasts through commit.
    key = {identity.worker, identity.queue, identity.operation, identity.id, identity.thread}
    <<lock::signed-big-64, _rest::binary>> = :crypto.hash(:sha256, :erlang.term_to_binary(key))
    lock
  end

  defp lock_requests(prepared) do
    # Lock order is independent of reply order, quote position and discovery
    # source. Lock once per identity, then insert in the caller's original order
    # so delays and quote-result diagnostics retain their existing semantics.
    prepared
    |> Enum.map(& &1.lock)
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.each(&Repo.query!("SELECT pg_advisory_xact_lock($1)", [&1], timeout: @query_timeout))
  end

  defp matching_job(identity) do
    cutoff = DateTime.add(DateTime.utc_now(), -cooldown_seconds(), :second)
    target = %{"op" => identity.operation, "id" => identity.id}

    Job
    |> where([job], job.worker == ^identity.worker and job.queue == ^identity.queue)
    # Containment can use the existing Oban args GIN index. Extracting each
    # JSONB field for equality would scan much more retained job history.
    |> where([job], fragment("? @> ?", job.args, type(^target, :map)))
    # Legacy absent/null flags are ordinary fetches, not boolean true. A JSON
    # string "true" does not select the worker's thread resolver.
    |> where(
      [job],
      fragment("COALESCE(?->'thread' = 'true'::jsonb, false)", job.args) == ^identity.thread
    )
    |> where(
      [job],
      job.state in ^@pending_states or
        (job.state in ^@terminal_states and
           fragment(
             "GREATEST(?, ?, ?, ?, ?)",
             job.completed_at,
             job.cancelled_at,
             job.discarded_at,
             job.attempted_at,
             job.inserted_at
           ) >= type(^cutoff, :utc_datetime_usec))
    )
    |> order_by([job], desc: job.id)
    |> limit(1)
    |> Repo.one(timeout: @query_timeout)
  end

  defp cooldown_seconds do
    case Config.get([__MODULE__, :terminal_cooldown_seconds], @default_cooldown_seconds) do
      value when is_integer(value) and value > 0 -> min(value, @maximum_cooldown_seconds)
      _invalid -> @default_cooldown_seconds
    end
  end
end

# end of remote_fetch_scheduler.ex
