# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Tracks Oban queue counters and records bounded context for rare timeouts.
# Does not retain job payloads or decide whether a job should be retried.
defmodule Pleroma.JobQueueMonitor do
  use GenServer

  require Logger

  @initial_state %{workers: %{}, queues: %{}, processed_jobs: 0}
  @queue %{processed_jobs: 0, success: 0, failure: 0}
  @operation %{processed_jobs: 0, success: 0, failure: 0}
  @max_logged_activity_id_length 256
  @max_workers 256
  @max_queues 64
  @max_operations 128

  def start_link(_) do
    GenServer.start_link(__MODULE__, @initial_state, name: __MODULE__)
  end

  @impl true
  def init(state) do
    :telemetry.attach(
      "oban-monitor-failure",
      [:oban, :job, :exception],
      &__MODULE__.handle_event/4,
      nil
    )

    :telemetry.attach(
      "oban-monitor-success",
      [:oban, :job, :stop],
      &__MODULE__.handle_event/4,
      nil
    )

    {:ok, state}
  end

  def stats do
    GenServer.call(__MODULE__, :stats)
  end

  def handle_event([:oban, :job, event], %{duration: duration}, meta, _)
      when event in [:stop, :exception] and is_integer(duration) and duration >= 0 and
             is_map(meta) do
    metadata = job_metadata(meta)
    if event == :exception, do: maybe_log_timeout(metadata, duration)

    # A job can hold a private ActivityPub document. Queue only the bounded
    # counter labels, not that document or its exception/stacktrace payload.
    GenServer.cast(
      __MODULE__,
      {:process_event, mapping_status(event, metadata), duration, counter_metadata(metadata)}
    )
  end

  def handle_event(_event, _measurements, _metadata, _config), do: :ok

  @impl true
  def handle_call(:stats, _from, state) do
    {:reply, state, state}
  end

  @impl true
  def handle_cast({:process_event, status, duration, metadata}, state)
      when status in [:success, :failure, :cancelled, :discarded, :snoozed] do
    meta = counter_metadata(job_metadata(metadata))
    worker = counter_key(state.workers, meta.worker, @max_workers)
    queue = counter_key(state.queues, meta.queue, @max_queues)

    state =
      state
      |> Map.update!(:workers, fn workers ->
        workers
        |> Map.put_new(worker, %{})
        |> Map.update!(worker, &update_worker(&1, status, meta, duration))
      end)
      |> Map.update!(:queues, fn workers ->
        workers
        |> Map.put_new(queue, @queue)
        |> Map.update!(queue, &update_queue(&1, status, meta, duration))
      end)
      |> Map.update!(:processed_jobs, &(&1 + 1))

    {:noreply, state}
  end

  def handle_cast(_message, state), do: {:noreply, state}

  defp update_worker(worker, status, meta, duration) do
    operation = counter_key(worker, meta.args["op"], @max_operations)

    worker
    |> Map.put_new(operation, @operation)
    |> Map.update!(operation, &update_op(&1, status, meta, duration))
  end

  defp update_op(op, status, _meta, _duration) do
    op
    |> Map.update!(:processed_jobs, &(&1 + 1))
    |> Map.update(status, 1, &(&1 + 1))
  end

  defp update_queue(queue, status, _meta, _duration) do
    queue
    |> Map.update!(:processed_jobs, &(&1 + 1))
    |> Map.update(status, 1, &(&1 + 1))
  end

  defp mapping_status(:stop, %{state: :cancelled}), do: :cancelled
  defp mapping_status(:stop, %{state: :discard}), do: :discarded
  defp mapping_status(:stop, %{state: :snoozed}), do: :snoozed
  defp mapping_status(:stop, _metadata), do: :success
  defp mapping_status(:exception, _metadata), do: :failure

  defp maybe_log_timeout(%{error: %Oban.TimeoutError{}} = meta, duration),
    do: log_timeout(meta, duration)

  defp maybe_log_timeout(%{reason: %Oban.TimeoutError{}} = meta, duration),
    do: log_timeout(meta, duration)

  defp maybe_log_timeout(_meta, _duration), do: :ok

  defp log_timeout(meta, duration) do
    args = if is_map(meta[:args]), do: meta[:args], else: %{}
    params = if is_map(args["params"]), do: args["params"], else: %{}

    # ActivityPub documents can contain private post content. Keep only the
    # identity needed to correlate a timeout after Oban prunes its job row.
    labels = %{
      worker: bounded_label(meta[:worker], 256),
      job_id: non_negative_integer(meta[:id]),
      attempt: non_negative_integer(meta[:attempt]),
      op: bounded_label(args["op"], 64),
      activity_type: bounded_label(params["type"], 64),
      actor_host: bounded_label(actor_host(params["actor"]), 160),
      activity_id: bounded_activity_id(params["id"])
    }

    Logger.warning(
      "Oban job timed out " <>
        Enum.map_join(labels, " ", fn {key, value} ->
          "#{key}=#{inspect(value)}"
        end)
    )

    # Consumers may alert or correlate timeouts without receiving post content.
    # Telemetry isolates a failing subscriber; it must not affect the job itself.
    :telemetry.execute([:pleroma, :oban, :job, :timeout], %{duration: duration}, labels)
  end

  defp actor_host(%{"id" => id}) when is_binary(id), do: actor_host(id)

  defp actor_host(id) when is_binary(id) and byte_size(id) <= 1_024 do
    case URI.parse(id) do
      %URI{host: host} when is_binary(host) -> host
      _ -> nil
    end
  rescue
    URI.Error -> nil
  end

  defp actor_host(_), do: nil

  defp bounded_activity_id(id) when is_binary(id) and byte_size(id) <= 1_024 do
    case URI.parse(id) do
      %URI{scheme: scheme, host: host} = uri
      when scheme in ["http", "https"] and is_binary(host) ->
        # Signed URLs can carry credentials. The path still provides useful
        # correlation without publishing userinfo, tokens or fragments.
        uri
        |> Map.merge(%{userinfo: nil, query: nil, fragment: nil})
        |> URI.to_string()
        |> String.slice(0, @max_logged_activity_id_length)

      _ ->
        nil
    end
  rescue
    URI.Error -> nil
  end

  defp bounded_activity_id(_), do: nil

  defp job_metadata(%{job: %Oban.Job{} = job} = metadata),
    do: Map.merge(metadata, Map.take(job, [:worker, :queue, :args, :id, :attempt]))

  defp job_metadata(metadata) when is_map(metadata), do: metadata
  defp job_metadata(_metadata), do: %{}

  defp counter_metadata(metadata) do
    args = if is_map(metadata[:args]), do: metadata[:args], else: %{}

    %{
      worker: bounded_label(metadata[:worker], 256) || "unknown",
      queue: bounded_label(metadata[:queue], 64) || "unknown",
      args: %{"op" => bounded_label(args["op"], 64)}
    }
  end

  defp bounded_label(value, limit) when is_binary(value) and byte_size(value) <= limit do
    if String.valid?(value), do: value, else: nil
  end

  defp bounded_label(_value, _limit), do: nil

  defp non_negative_integer(value) when is_integer(value) and value >= 0, do: value
  defp non_negative_integer(_value), do: nil

  # Built-in labels are finite. Legacy/plugin floods share one extra bucket
  # rather than growing this long-lived process without a memory bound.
  defp counter_key(counters, key, limit) do
    if Map.has_key?(counters, key) or map_size(counters) < limit, do: key, else: "__other__"
  end
end

# end of job_queue_monitor.ex
