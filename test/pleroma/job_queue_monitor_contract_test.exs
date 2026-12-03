# Unfathomably operations
# File: job_queue_monitor_contract_test.exs
# Purpose: Prove timeout signal privacy and bounded observer accounting.
# Does not execute jobs, send administrator messages or change production state.

defmodule Pleroma.JobQueueMonitorContractTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Pleroma.JobQueueMonitor

  test "stop outcomes are not all counted as successful jobs" do
    worker = "MonitorOutcome#{System.unique_integer([:positive])}"

    for state <- [:success, :cancelled, :discard, :snoozed] do
      JobQueueMonitor.handle_event(
        [:oban, :job, :stop],
        %{duration: 1},
        %{job: %Oban.Job{worker: worker, queue: "monitor_test", args: %{}}, state: state},
        nil
      )
    end

    counters = JobQueueMonitor.stats().workers[worker][nil]
    assert counters.processed_jobs == 4
    assert counters.success == 1
    assert counters.cancelled == 1
    assert counters.discarded == 1
    assert counters.snoozed == 1
    assert counters.failure == 0
  end

  test "rich timeout metadata emits only bounded privacy-safe labels" do
    parent = self()
    handler = {__MODULE__, make_ref()}
    event = [:pleroma, :oban, :job, :timeout]
    :ok = :telemetry.attach(handler, event, fn _, _, labels, _ -> send(parent, labels) end, nil)
    on_exit(fn -> :telemetry.detach(handler) end)

    metadata = %{
      job: %Oban.Job{
        id: 42,
        attempt: 1,
        worker: "Pleroma.Workers.ReceiverWorker",
        queue: "federator_incoming",
        args: %{
          "op" => "incoming_ap_doc",
          "params" => %{
            "type" => "Create",
            "actor" => %{"id" => "https://peer.example/users/a"},
            "id" => "https://name:secret@peer.example/activities/42?token=secret#secret",
            "object" => %{"content" => "private post body"}
          }
        }
      },
      worker: "spoofed",
      error: %Oban.TimeoutError{message: "timeout", reason: :timeout}
    }

    log =
      capture_log(fn ->
        JobQueueMonitor.handle_event([:oban, :job, :exception], %{duration: 1}, metadata, nil)
      end)

    assert_receive labels
    assert labels.worker == "Pleroma.Workers.ReceiverWorker"
    assert labels.activity_id == "https://peer.example/activities/42"
    assert labels.actor_host == "peer.example"
    refute log =~ "secret"
    refute log =~ "private post body"
    refute Map.has_key?(labels, :args)
    refute Map.has_key?(labels, :job)
  end

  test "malformed metadata cannot crash accounting or retain its payload" do
    state = %{workers: %{}, queues: %{}, processed_jobs: 0}

    assert {:noreply, state} =
             JobQueueMonitor.handle_cast({:process_event, :failure, 1, %{args: 42}}, state)

    assert state.workers["unknown"][nil].failure == 1
    assert :ok == JobQueueMonitor.handle_event([:unexpected], %{}, nil, nil)

    assert :ok ==
             JobQueueMonitor.handle_event([:oban, :job, :stop], %{duration: :invalid}, %{}, nil)
  end

  test "label floods have bounded worker and queue cardinality" do
    state =
      Enum.reduce(1..300, %{workers: %{}, queues: %{}, processed_jobs: 0}, fn n, state ->
        {:noreply, next} =
          JobQueueMonitor.handle_cast(
            {:process_event, :success, 1, %{worker: "worker#{n}", queue: "queue#{n}", args: %{}}},
            state
          )

        next
      end)

    assert map_size(state.workers) <= 257
    assert map_size(state.queues) <= 65
    assert state.processed_jobs == 300
  end
end

# end of job_queue_monitor_contract_test.exs
