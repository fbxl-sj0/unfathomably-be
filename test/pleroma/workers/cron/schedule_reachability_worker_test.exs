# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: schedule_reachability_worker_test.exs
# Purpose: Verify that the scheduler queues due probes and trims dormant work.
# Responsibilities: Use isolated instance and job records to check scheduling.
# Remote probe behavior is covered by ReachabilityWorkerTest.

defmodule Pleroma.Workers.Cron.ScheduleReachabilityWorkerTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Ecto.Query

  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.Workers.BackgroundWorker
  alias Pleroma.Workers.Cron.ScheduleReachabilityWorker
  alias Pleroma.Workers.PublisherWorker
  alias Pleroma.Workers.ReachabilityWorker

  setup do
    clear_config([:instance, :federation_reachability_timeout_days], 1)
    clear_config([:instance, :dormant_instance_timeout_days], 183)
  end

  test "schedules reachability checks and discards outgoing deliveries to dormant hosts" do
    Instances.set_unreachable("maybe-back.example", Instances.reachability_datetime_threshold())
    Instances.set_unreachable("dead.example", Instances.dormant_datetime_threshold())

    dormant_job = insert_delivery_job("https://dead.example/inbox", state: "retryable")

    legacy_dormant_job =
      insert_legacy_delivery_job("https://dead.example/legacy-inbox", state: "retryable")

    active_job = insert_delivery_job("https://active.example/inbox", state: "retryable")
    wakeup_job = insert_delivery_job("https://maybe-back.example/inbox", state: "retryable")

    unrelated_job =
      BackgroundWorker.new(%{"op" => "noop"})
      |> insert_job(state: "retryable")

    assert {:ok,
            %{
              scheduled_reachability_checks: 2,
              discarded_dormant_deliveries: 2
            }} = ScheduleReachabilityWorker.perform(%Oban.Job{})

    assert %Oban.Job{state: "discarded", discarded_at: %DateTime{}} =
             Repo.get(Oban.Job, dormant_job.id)

    assert %Oban.Job{state: "discarded", discarded_at: %DateTime{}} =
             Repo.get(Oban.Job, legacy_dormant_job.id)

    assert %Oban.Job{state: "retryable", discarded_at: nil} = Repo.get(Oban.Job, active_job.id)
    assert %Oban.Job{state: "retryable", discarded_at: nil} = Repo.get(Oban.Job, wakeup_job.id)
    assert %Oban.Job{state: "retryable", discarded_at: nil} = Repo.get(Oban.Job, unrelated_job.id)

    assert reachability_job_exists?("dead.example")
    assert reachability_job_exists?("maybe-back.example")
  end

  test "preserves a suspended reachability probe without scheduling a duplicate" do
    domain = "suspended-probe.example"
    Instances.set_unreachable(domain, Instances.reachability_datetime_threshold())

    existing_job =
      ReachabilityWorker.new(%{"domain" => domain})
      |> insert_job(state: "suspended")

    assert 0 = ScheduleReachabilityWorker.schedule_reachability_checks()

    assert [existing_job.id] ==
             Repo.all(
               from(job in Oban.Job,
                 where: job.worker == "Pleroma.Workers.ReachabilityWorker",
                 where: fragment("?->>'domain' = ?", job.args, ^domain),
                 select: job.id
               )
             )
  end

  test "does not schedule reachability checks while a host is still backed off" do
    Instances.set_unreachable("backed-off.example", Instances.reachability_datetime_threshold())
    Instances.record_failure("backed-off.example", :timeout, source: "test")

    assert 0 = ScheduleReachabilityWorker.schedule_reachability_checks()
    refute reachability_job_exists?("backed-off.example")
  end

  test "throttles only recent failed probes for dormant peers without recorded success" do
    dormant_since = NaiveDateTime.add(Instances.dormant_datetime_threshold(), -86_400, :second)
    recently_unreachable = NaiveDateTime.add(Instances.reachability_datetime_threshold(), -60)
    probe_failed = "reachability:probe_failed"
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    recent_failure = DateTime.add(now, -2 * 86_400, :second)
    older_failure = DateTime.add(now, -8 * 86_400, :second)

    dormant = [
      {"recent-probe.example", recent_failure, nil, probe_failed},
      {"overdue-probe.example", older_failure, nil, probe_failed},
      {"previously-healthy.example", recent_failure, older_failure, probe_failed},
      {"unprobed.example", recent_failure, nil, "publisher:timeout"}
    ]

    Enum.each(dormant, fn {host, failed_at, success_at, reason} ->
      insert_probe_state(host, dormant_since, failed_at, success_at, reason)
    end)

    insert_probe_state(
      "recent-outage.example",
      recently_unreachable,
      recent_failure,
      nil,
      probe_failed
    )

    assert Enum.any?(
             Instances.get_consistently_unreachable(),
             fn {host, _} -> host == "recent-probe.example" end
           )

    assert 4 = ScheduleReachabilityWorker.schedule_reachability_checks()
    refute reachability_job_exists?("recent-probe.example")

    for host <-
          ~w(overdue-probe.example previously-healthy.example unprobed.example recent-outage.example) do
      assert reachability_job_exists?(host)
    end
  end

  test "only discards incomplete publish_one jobs" do
    Instances.set_unreachable("dead.example", Instances.dormant_datetime_threshold())

    available_job = insert_delivery_job("https://dead.example/inbox", state: "available")
    scheduled_job = insert_delivery_job("https://dead.example/inbox", state: "scheduled")
    completed_job = insert_delivery_job("https://dead.example/inbox", state: "completed")

    publish_job =
      PublisherWorker.new(%{"op" => "publish", "activity_id" => "123"})
      |> insert_job(state: "retryable")

    assert 2 = ScheduleReachabilityWorker.discard_dormant_delivery_jobs()

    assert %Oban.Job{state: "discarded"} = Repo.get(Oban.Job, available_job.id)
    assert %Oban.Job{state: "discarded"} = Repo.get(Oban.Job, scheduled_job.id)
    assert %Oban.Job{state: "completed"} = Repo.get(Oban.Job, completed_job.id)
    assert %Oban.Job{state: "retryable"} = Repo.get(Oban.Job, publish_job.id)
  end

  test "does nothing when no dormant hosts have queued deliveries" do
    Instances.set_unreachable(
      "recently-down.example",
      Instances.reachability_datetime_threshold()
    )

    delivery_job = insert_delivery_job("https://recently-down.example/inbox", state: "retryable")

    assert 0 = ScheduleReachabilityWorker.discard_dormant_delivery_jobs()
    assert %Oban.Job{state: "retryable", discarded_at: nil} = Repo.get(Oban.Job, delivery_job.id)
  end

  defp insert_probe_state(host, unreachable_since, failed_at, success_at, reason) do
    %Instance{}
    |> Instance.changeset(%{
      host: host,
      unreachable_since: unreachable_since,
      metadata: %{
        last_failure_at: failed_at,
        last_success_at: success_at,
        last_failure_reason: reason
      }
    })
    |> Repo.insert!()
  end

  defp insert_delivery_job(inbox, opts) do
    state = Keyword.fetch!(opts, :state)

    PublisherWorker.new(%{
      "op" => "publish_one",
      "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
      "params" => %{
        "inbox" => inbox,
        "json" => "{}",
        "id" => "https://local.example/activity"
      }
    })
    |> insert_job(state: state)
  end

  defp insert_legacy_delivery_job(inbox, opts) do
    state = Keyword.fetch!(opts, :state)

    PublisherWorker.new(%{
      "op" => "publish_one",
      "module" => "Elixir.Pleroma.Web.ActivityPub.Publisher",
      "inbox" => inbox,
      "json" => "{}",
      "id" => "https://local.example/activity"
    })
    |> insert_job(state: state)
  end

  defp insert_job(changeset, opts) do
    state = Keyword.fetch!(opts, :state)

    {:ok, job} =
      changeset
      |> Ecto.Changeset.put_change(:state, state)
      |> Oban.insert()

    job
  end

  defp reachability_job_exists?(domain) do
    Repo.exists?(
      from(job in Oban.Job,
        where: job.worker == "Pleroma.Workers.ReachabilityWorker",
        where: fragment("?->>'domain' = ?", job.args, ^domain)
      )
    )
  end
end

# end of schedule_reachability_worker_test.exs
