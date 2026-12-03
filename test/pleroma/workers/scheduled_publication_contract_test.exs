# Project: Unfathomably scheduled publication
# File: scheduled_publication_contract_test.exs
# Purpose: Preserve draft, timer and owner authority across publication races.
# Responsibilities: Exercise rollback, current state, obsolete jobs and HA claims.
# Does not contact federation peers or create production content.

defmodule Pleroma.Workers.ScheduledPublicationContractTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Activity
  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.ScheduledActivityWorker, as: Worker

  setup do
    clear_config([ScheduledActivity, :enabled], true)
    :ok
  end

  defp at(seconds),
    do: NaiveDateTime.utc_now() |> NaiveDateTime.add(seconds) |> NaiveDateTime.truncate(:second)

  defp draft(user, params \\ %{"status" => "Private scheduled fixture"}) do
    insert(:scheduled_activity, user: user, scheduled_at: at(-60), params: params)
  end

  defp job(activity, extra \\ %{}),
    do: %Oban.Job{args: Map.merge(%{"activity_id" => activity.id}, extra)}

  defp with_post(callback, run) do
    with_mock CommonAPI, [:passthrough], post: callback do
      run.()
    end
  end

  defp no_post, do: fn _, _ -> flunk("Unexpected scheduled publication") end

  test "a superseded job cannot publish its draft" do
    user = insert(:user)
    activity = draft(user)

    with_post(no_post(), fn ->
      assert Worker.perform(
               job(activity, %{"scheduled_at" => NaiveDateTime.to_iso8601(at(-120))})
             ) ==
               {:cancel, :scheduled_activity_superseded}
    end)

    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "a legacy job waits for the current deadline" do
    activity = insert(:scheduled_activity, user: insert(:user), scheduled_at: at(600))

    with_post(no_post(), fn ->
      assert {:snooze, seconds} = Worker.perform(job(activity))
      assert seconds > 0
      assert seconds <= 600
    end)

    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "repeated jobs publish once" do
    user = insert(:user)
    activity = draft(user)
    parent = self()

    with_post(
      fn _, _ ->
        send(parent, :published_once)
        {:ok, %Activity{id: user.id}}
      end,
      fn ->
        assert {:ok, %Activity{}} = Worker.perform(job(activity))
        assert {:cancel, :scheduled_activity_not_found} = Worker.perform(job(activity))
      end
    )

    assert_received :published_once
    refute_received :published_once
    refute Repo.get(ScheduledActivity, activity.id)
  end

  test "a disabled database owner overrides a stale active cache" do
    user = insert(:user)
    activity = draft(user)
    assert %User{is_active: true} = User.get_cached_by_id(user.id)
    Repo.update!(Ecto.Changeset.change(user, is_active: false))

    with_post(no_post(), fn ->
      assert Worker.perform(job(activity)) == {:cancel, :scheduled_user_inactive}
    end)

    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "a remote owner cannot publish a local scheduled draft" do
    activity = draft(insert(:user, local: false))

    with_post(no_post(), fn ->
      assert Worker.perform(job(activity)) == {:cancel, :scheduled_user_not_local}
    end)
  end

  test "malformed status data retains the draft without publication" do
    activity = draft(insert(:user), %{"status" => nil})

    with_post(no_post(), fn ->
      assert Worker.perform(job(activity)) == {:cancel, :invalid_scheduled_parameters}
    end)

    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "unknown keys do not allocate atoms or consume the draft" do
    key = "scheduled-unknown-" <> Ecto.UUID.generate()
    activity = draft(insert(:user), %{"status" => "fixture", key => true})

    with_post(no_post(), fn ->
      assert Worker.perform(job(activity)) == {:cancel, :invalid_scheduled_parameters}
    end)

    assert_raise ArgumentError, fn -> String.to_existing_atom(key) end
    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "publication errors remain ordinary retriable errors" do
    activity = draft(insert(:user))

    with_post(fn _, _ -> {:error, :publication_refused} end, fn ->
      assert Worker.perform(job(activity)) == {:error, :publication_refused}
    end)

    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "failed publication rolls back earlier SQL and deferred streams" do
    user = insert(:user)
    activity = draft(user)
    parent = self()

    with_post(
      fn owner, _ ->
        post = Fixture.note(owner, :public)
        send(parent, {:attempted_id, post.id})

        Repo.after_commit_stream(:scheduled_failure_fixture, fn ->
          send(parent, :failed_stream)
        end)

        {:error, :publication_refused}
      end,
      fn ->
        assert Worker.perform(job(activity)) == {:error, :publication_refused}
      end
    )

    assert_received {:attempted_id, id}
    refute Repo.get(Activity, id)
    refute_received :failed_stream
    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "failed schedule deletion rolls back the post and its live effects" do
    user = insert(:user)
    activity = draft(user)
    parent = self()

    with_mocks [
      {CommonAPI, [:passthrough],
       post: fn owner, _ ->
         post = Fixture.note(owner, :public)
         send(parent, {:attempted_id, post.id})

         Repo.after_commit_stream(:scheduled_delete_fixture, fn ->
           send(parent, :failed_stream)
         end)

         {:ok, post}
       end},
      {ScheduledActivity, [:passthrough], delete: fn _ -> {:error, :deletion_refused} end}
    ] do
      assert Worker.perform(job(activity)) == {:error, :deletion_refused}
    end

    assert_received {:attempted_id, id}
    refute Repo.get(Activity, id)
    refute_received :failed_stream
    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "database exceptions are not disguised as missing drafts" do
    activity = draft(insert(:user))

    with_mock Repo, [:passthrough], one: fn _ -> raise "private database lookup failed" end do
      assert_raise RuntimeError, "private database lookup failed", fn ->
        Worker.perform(job(activity))
      end
    end

    assert Repo.get(ScheduledActivity, activity.id)
  end

  test "malformed and out-of-range job identifiers do not reach an Ecto cast" do
    for id <- ["undefined", "999999999999999999999999", -1, 0, 9_223_372_036_854_775_808] do
      assert Worker.perform(%Oban.Job{args: %{"activity_id" => id}}) ==
               {:cancel, :scheduled_activity_not_found}
    end
  end

  test "the current job generation publishes normally" do
    user = insert(:user)
    activity = draft(user)
    args = %{"scheduled_at" => NaiveDateTime.to_iso8601(activity.scheduled_at)}

    with_post(fn _, _ -> {:ok, %Activity{id: user.id}} end, fn ->
      assert {:ok, %Activity{}} = Worker.perform(job(activity, args))
    end)

    refute Repo.get(ScheduledActivity, activity.id)
  end

  test "rescheduling replaces pending jobs without rewriting an executing generation" do
    user = insert(:user)

    {:ok, activity} =
      ScheduledActivity.create(user, %{params: %{status: "fixture"}, scheduled_at: at(600)})

    old_job = Repo.one!(ScheduledActivity.job_query(activity.id))
    old_job = Repo.update!(Ecto.Changeset.change(old_job, state: "executing"))
    {:ok, updated} = ScheduledActivity.update(activity, %{scheduled_at: at(1_200)})
    jobs = Repo.all(ScheduledActivity.job_query(activity.id))

    assert length(jobs) == 2

    assert Enum.any?(
             jobs,
             &(&1.id != old_job.id and
                 &1.args["scheduled_at"] == NaiveDateTime.to_iso8601(updated.scheduled_at))
           )

    assert Repo.get(Oban.Job, old_job.id).args == old_job.args

    with_post(no_post(), fn ->
      assert Worker.perform(old_job) == {:cancel, :scheduled_activity_superseded}
    end)
  end

  test "a stale reschedule receives a changeset instead of raising" do
    activity = draft(insert(:user))
    Repo.delete!(activity)

    assert {:error, %Ecto.Changeset{} = changeset} =
             ScheduledActivity.update(activity, %{scheduled_at: at(600)})

    assert Keyword.has_key?(changeset.errors, :id)
  end

  test "a rejected reschedule preserves both the draft and its timer" do
    user = insert(:user)

    {:ok, activity} =
      ScheduledActivity.create(user, %{params: %{status: "fixture"}, scheduled_at: at(600)})

    original_job = Repo.one!(ScheduledActivity.job_query(activity.id))

    assert {:error, %Ecto.Changeset{}} =
             ScheduledActivity.update(activity, %{scheduled_at: at(1)})

    assert Repo.get(ScheduledActivity, activity.id).scheduled_at == activity.scheduled_at
    assert Repo.get(Oban.Job, original_job.id).args == original_job.args
  end

  test "rescheduling does not count the same draft against its own quotas" do
    clear_config([ScheduledActivity, :daily_user_limit], 1)
    clear_config([ScheduledActivity, :total_user_limit], 1)
    user = insert(:user)

    {:ok, activity} =
      ScheduledActivity.create(user, %{params: %{status: "fixture"}, scheduled_at: at(600)})

    assert {:ok, _} = ScheduledActivity.update(activity, %{scheduled_at: at(1_200)})
    assert length(Repo.all(ScheduledActivity.job_query(activity.id))) == 1
  end

  test "rescheduling uses current draft data rather than a stale caller snapshot" do
    activity = draft(insert(:user))
    Repo.update!(Ecto.Changeset.change(activity, params: %{"status" => "current fixture"}))
    assert {:ok, updated} = ScheduledActivity.update(activity, %{scheduled_at: at(600)})
    assert updated.params["status"] == "current fixture"
  end

  test "transient recovery has a bounded nonzero retry budget" do
    changeset = Worker.new(%{activity_id: 1})
    assert Ecto.Changeset.get_field(changeset, :max_attempts) == 5
  end

  test "independent database workers serialize publication of the same draft" do
    Sandbox.unboxed_run(Repo, fn ->
      user = insert(:user)
      activity = draft(user)
      parent = self()

      try do
        with_post(
          fn _, _ ->
            send(parent, {:publication_claimed, self()})

            receive do
              :release_publication -> {:ok, %Activity{id: user.id}}
            after
              5_000 -> {:error, :fixture_claim_timeout}
            end
          end,
          fn ->
            first =
              Task.async(fn ->
                Sandbox.unboxed_run(Repo, fn -> Worker.perform(job(activity)) end)
              end)

            try do
              assert_receive {:publication_claimed, publisher}, 2_000

              second =
                Task.async(fn ->
                  Sandbox.unboxed_run(Repo, fn ->
                    send(parent, :second_worker_started)
                    Worker.perform(job(activity))
                  end)
                end)

              try do
                assert_receive :second_worker_started, 2_000
                refute_receive {:publication_claimed, _}, 100
                send(publisher, :release_publication)
                assert {:ok, %Activity{}} = Task.await(first, 5_000)
                assert {:cancel, :scheduled_activity_not_found} = Task.await(second, 5_000)
                refute_received {:publication_claimed, _}
              after
                send(second.pid, :release_publication)
                Task.shutdown(second, :brutal_kill)
              end
            after
              send(first.pid, :release_publication)
              Task.shutdown(first, :brutal_kill)
            end
          end
        )
      after
        Repo.delete_all(ScheduledActivity.job_query(activity.id))
        Repo.delete_all(from(sa in ScheduledActivity, where: sa.id == ^activity.id))
        Repo.delete!(user)
      end
    end)
  end

  test "publication claims require an owning repository transaction" do
    assert_raise ArgumentError, fn -> ScheduledActivity.get_for_publication(1) end
  end
end

# end of scheduled_publication_contract_test.exs
