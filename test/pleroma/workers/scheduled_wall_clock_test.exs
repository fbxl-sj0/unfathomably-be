# Unfathomably scheduled_wall_clock_test.exs
# Qualify the real minimum scheduling interval without replacing the clock.
# Releases SQL connections while waiting; no external peers or production data.
defmodule Pleroma.Workers.ScheduledWallClockTest do
  use Pleroma.DataCase, async: false
  @moduletag :ha_qualification

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.ScheduledActivity
  alias Pleroma.Workers.ScheduledActivityWorker, as: Worker
  import Pleroma.Factory

  setup do
    clear_config([ScheduledActivity, :enabled], true)
    clear_config([:instance, :federating], false)
    clear_config([:mrf, :policies], [Pleroma.Web.ActivityPub.MRF.NoOpPolicy])
    :ok
  end

  @tag timeout: 400_000
  test "the real clock keeps a future draft pending and publishes it once when due" do
    # This serial integration case commits owned fixtures. Automatic checkout
    # lets ordinary cache refreshes use their own short connections while the
    # test sleeps, rather than tying background services to a sandbox owner.
    Sandbox.checkin(Repo)
    Sandbox.mode(Repo, :auto)
    on_exit(fn -> Sandbox.mode(Repo, :manual) end)
    started = System.monotonic_time(:millisecond)

    {user, draft, job} =
      Sandbox.unboxed_run(Repo, fn ->
        user = insert(:user)
        # Two seconds cover truncation and fixture work beyond the five-minute
        # public minimum; no shortened test-only production timeout is introduced.
        at = NaiveDateTime.utc_now() |> NaiveDateTime.add(302) |> NaiveDateTime.truncate(:second)

        {:ok, draft} =
          ScheduledActivity.create(user, %{
            scheduled_at: at,
            params: %{"status" => "Scheduled real clock fixture"}
          })

        job = Repo.one!(ScheduledActivity.job_query(draft.id))
        assert {:snooze, seconds} = Worker.perform(job)
        assert seconds > 0
        assert Repo.get(ScheduledActivity, draft.id)

        assert Repo.aggregate(
                 from(a in Activity,
                   where: a.actor == ^user.ap_id and fragment("?->>'type' = 'Create'", a.data)
                 ),
                 :count
               ) == 0

        {user, draft, job}
      end)

    try do
      # unboxed_run has checked the connection back in. This wait consumes no
      # database checkout or SQL transaction and does not fake scheduler time.
      wait = NaiveDateTime.diff(draft.scheduled_at, NaiveDateTime.utc_now(), :millisecond)
      Process.sleep(max(wait + 50, 0))
      assert System.monotonic_time(:millisecond) - started >= 300_000

      Sandbox.unboxed_run(Repo, fn ->
        assert {:ok, %Activity{} = published} = Worker.perform(job)
        assert Object.normalize(published).data["content"] == "Scheduled real clock fixture"
        refute Repo.get(ScheduledActivity, draft.id)
        assert {:cancel, :scheduled_activity_not_found} = Worker.perform(job)

        assert Repo.aggregate(
                 from(a in Activity,
                   where: a.actor == ^user.ap_id and fragment("?->>'type' = 'Create'", a.data)
                 ),
                 :count
               ) == 1
      end)
    after
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete_all(ScheduledActivity.job_query(draft.id))
        Repo.delete_all(from(s in ScheduledActivity, where: s.id == ^draft.id))
        Repo.delete_all(from(a in Activity, where: a.actor == ^user.ap_id))

        Repo.delete_all(
          from(o in Object, where: fragment("?->>'actor' = ?", o.data, ^user.ap_id))
        )

        Repo.delete!(user)
      end)
    end
  end
end

# end of scheduled_wall_clock_test.exs
