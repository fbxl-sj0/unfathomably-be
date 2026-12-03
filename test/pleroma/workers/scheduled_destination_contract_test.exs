# Unfathomably scheduled publication
# File: scheduled_destination_contract_test.exs
# Purpose: Preserve draft and timer state when real publication policy refuses a post.
# Responsibilities: Exercise policy failure and ordinary successful publication.
# Does not contact peers or change production moderation policy.

defmodule Pleroma.Workers.ScheduledDestinationContractTest do
  use Pleroma.DataCase, async: false

  defmodule RefusalPolicy do
    @behaviour Pleroma.Web.ActivityPub.MRF.Policy

    @impl true
    def filter(%{"type" => "Create"}), do: {:reject, "scheduled destination refused"}
    def filter(activity), do: {:ok, activity}

    @impl true
    def describe, do: {:ok, %{}}
  end

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.Workers.ScheduledActivityWorker

  import Ecto.Query
  import Pleroma.Factory

  setup do
    clear_config([ScheduledActivity, :enabled], true)
    :ok
  end

  defp draft(user) do
    insert(:scheduled_activity,
      user: user,
      scheduled_at:
        NaiveDateTime.utc_now() |> NaiveDateTime.add(-60) |> NaiveDateTime.truncate(:second),
      params: %{"status" => "Scheduled policy fixture", "visibility" => "public"}
    )
  end

  test "a real moderation refusal preserves exact draft, timestamps and pending work" do
    user = insert(:user)
    draft = draft(user)
    job = Repo.insert!(ScheduledActivityWorker.new(%{activity_id: draft.id})) |> Repo.reload!()
    before_activities = Repo.aggregate(Activity, :count, :id)
    before_jobs = Repo.aggregate(Oban.Job, :count, :id)
    clear_config([:mrf, :policies], [RefusalPolicy])

    assert {:error, _reason} = ScheduledActivityWorker.perform(job)
    fields = ScheduledActivity.__schema__(:fields)
    assert Map.take(Repo.get!(ScheduledActivity, draft.id), fields) == Map.take(draft, fields)
    assert Repo.get!(Oban.Job, job.id).args == job.args
    assert Repo.aggregate(Activity, :count, :id) == before_activities
    assert Repo.aggregate(Oban.Job, :count, :id) == before_jobs
  end

  test "an unchanged publication destination completes with the real post pipeline" do
    clear_config([:mrf, :policies], [Pleroma.Web.ActivityPub.MRF.NoOpPolicy])
    user = insert(:user)
    draft = draft(user)
    job = %Oban.Job{args: %{"activity_id" => draft.id}}

    assert {:ok, %Activity{} = activity} = ScheduledActivityWorker.perform(job)
    assert activity.actor == user.ap_id
    assert activity.data["type"] == "Create"
    refute Repo.get(ScheduledActivity, draft.id)
    assert Repo.exists?(from(a in Activity, where: a.id == ^activity.id))
  end
end

# end of scheduled_destination_contract_test.exs
