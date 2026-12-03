# Unfathomably scheduled_queue_dispatch_test.exs
# Exercise real Oban fetch/execution/acknowledgement, not only direct worker calls.
# Uses private SQL fixtures and existing queues; never starts a production queue.
defmodule Pleroma.Workers.ScheduledQueueDispatchTest do
  use Pleroma.DataCase, async: false
  alias Pleroma.Activity
  alias Pleroma.ScheduledActivity
  alias Pleroma.Workers.ScheduledActivityWorker, as: Worker
  import Pleroma.Factory

  setup do
    clear_config([ScheduledActivity, :enabled], true)
    clear_config([:instance, :federating], false)
    clear_config([:mrf, :policies], [Pleroma.Web.ActivityPub.MRF.NoOpPolicy])
    :ok
  end

  test "real queue execution publishes and acknowledges a due draft once" do
    user = insert(:user)
    at = NaiveDateTime.utc_now() |> NaiveDateTime.add(-60) |> NaiveDateTime.truncate(:second)

    draft =
      insert(:scheduled_activity,
        user: user,
        scheduled_at: at,
        params: %{"status" => "Queued scheduled fixture"}
      )

    {:ok, job} =
      Oban.insert(
        Worker.new(%{activity_id: draft.id, scheduled_at: NaiveDateTime.to_iso8601(at)},
          scheduled_at: at
        )
      )

    assert %{failure: 0, success: 1} =
             Oban.drain_queue(queue: "scheduled_activities", with_scheduled: true, with_limit: 1)

    refute Repo.get(ScheduledActivity, draft.id)
    refute Repo.get(Oban.Job, job.id)

    assert Repo.aggregate(
             from(a in Activity,
               where: a.actor == ^user.ap_id and fragment("?->>'type' = 'Create'", a.data)
             ),
             :count
           ) == 1

    assert %{failure: 0, success: 0} =
             Oban.drain_queue(queue: "scheduled_activities", with_scheduled: true, with_limit: 1)
  end

  test "an early queue execution is snoozed without consuming its draft" do
    user = insert(:user)
    at = NaiveDateTime.utc_now() |> NaiveDateTime.add(600) |> NaiveDateTime.truncate(:second)

    {:ok, draft} =
      ScheduledActivity.create(user, %{
        scheduled_at: at,
        params: %{"status" => "Queued future fixture"}
      })

    job = Repo.one!(ScheduledActivity.job_query(draft.id))

    assert %{failure: 0, success: 0, snoozed: 1} =
             Oban.drain_queue(queue: "scheduled_activities", with_scheduled: true, with_limit: 1)

    assert Repo.get(ScheduledActivity, draft.id)
    retained = Repo.get!(Oban.Job, job.id)
    assert retained.state == "scheduled"
    assert retained.args == job.args

    assert DateTime.compare(retained.scheduled_at, DateTime.from_naive!(at, "Etc/UTC")) in [
             :eq,
             :gt
           ]
  end
end

# end of scheduled_queue_dispatch_test.exs
