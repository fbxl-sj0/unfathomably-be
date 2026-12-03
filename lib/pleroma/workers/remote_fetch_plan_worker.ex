# Unfathomably durable remote-fetch plans
# File: remote_fetch_plan_worker.ex
# Purpose: Persist transactional fetch intentions and schedule them after commit.
# Owns typed job descriptors, atomic handoff and transient retry propagation.
# Does not fetch peers, render statuses, authorize objects or publish activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteFetchPlanWorker do
  use Pleroma.Workers.WorkerHelper, queue: "remote_fetcher", max_attempts: 3

  alias Ecto.Changeset
  alias Pleroma.Workers.RemoteFetcherWorker
  alias Pleroma.Workers.RemoteFetchScheduler
  alias Pleroma.Workers.WorkerHelper

  # Effective attributes, not relative schedule_in values, survive handoff.
  # The fixed field list also avoids turning persisted strings into atoms.
  @option_fields [:queue, :max_attempts, :priority, :scheduled_at, :tags, :meta]
  @timeout_ms 60_000

  @doc false
  def enqueue_prepared(prepared) do
    if Enum.all?(prepared, &(&1.identity.worker == inspect(RemoteFetcherWorker))) do
      persist_plan(prepared)
    else
      {:error, :unsupported_fetch_plan_worker}
    end
  end

  defp persist_plan(prepared) do
    descriptors = Enum.map(prepared, &encode_job(&1.changeset))
    options = Keyword.put(WorkerHelper.worker_args(:remote_fetcher), :unique, false)

    # Do not contend on plan uniqueness inside the parent transaction. Distinct
    # committed plans are cheap intentions; the actual fetch scheduler coalesces
    # their targets after commit without losing a parent's promised work.
    %{"jobs" => descriptors}
    |> new(options)
    |> Oban.insert()
    |> case do
      {:ok, %Oban.Job{id: id} = job} when is_integer(id) -> {:ok, [job]}
      {:ok, %Oban.Job{}} -> Pleroma.Repo.rollback(:enqueue_busy)
      {:error, reason} -> Pleroma.Repo.rollback(reason)
    end
  end

  defp encode_job(changeset) do
    Map.new([:args | @option_fields], fn field ->
      {Atom.to_string(field), encode_value(Changeset.get_field(changeset, field))}
    end)
  end

  defp encode_value(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)
  defp encode_value(value), do: value

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"jobs" => descriptors}}) when is_list(descriptors) do
    with {:ok, requests} <- decode_jobs(descriptors) do
      plan_result(RemoteFetchScheduler.execute_plan(RemoteFetcherWorker, requests))
    else
      :error -> {:cancel, :bad_fetch_plan}
    end
  end

  def perform(%Oban.Job{}), do: {:cancel, :bad_fetch_plan}

  defp decode_jobs(descriptors) do
    descriptors
    |> Enum.reduce_while({:ok, []}, fn descriptor, {:ok, requests} ->
      case decode_job(descriptor) do
        {:ok, request} -> {:cont, {:ok, [request | requests]}}
        :error -> {:halt, :error}
      end
    end)
    |> restore_order()
  end

  defp restore_order({:ok, requests}), do: {:ok, Enum.reverse(requests)}
  defp restore_order(:error), do: :error

  defp decode_job(%{"args" => %{"op" => operation} = args} = descriptor) do
    if Enum.all?(@option_fields, &Map.has_key?(descriptor, Atom.to_string(&1))) do
      options = Enum.map(@option_fields, &{&1, descriptor[Atom.to_string(&1)]})
      {:ok, {operation, Map.delete(args, "op"), options}}
    else
      :error
    end
  end

  defp decode_job(_invalid), do: :error

  defp plan_result({:ok, _jobs}), do: :ok
  defp plan_result({:error, :invalid_fetch_request}), do: {:cancel, :bad_fetch_plan}
  defp plan_result({:error, %Changeset{}}), do: {:cancel, :bad_fetch_plan}
  defp plan_result({:error, _reason} = error), do: error

  @impl Oban.Worker
  def timeout(_job), do: @timeout_ms
end

# end of remote_fetch_plan_worker.ex
