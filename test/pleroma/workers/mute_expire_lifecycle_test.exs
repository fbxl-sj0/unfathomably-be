# Project: Unfathomably timed-mute ownership
# File: mute_expire_lifecycle_test.exs
# Purpose: Keep stale timers from undoing later account or conversation choices.
# Responsibilities: Real SQL state, deadlines, row generations and rollback.
# Does not create production content or claim cross-node deployment acceptance.

defmodule Pleroma.Workers.MuteExpireLifecycleTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.ThreadMute
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.MuteExpireWorker

  setup do
    %{source: insert(:user), target: insert(:user)}
  end

  defp account_job(source, target) do
    %Job{args: %{"op" => "unmute_user", "muter_id" => source.id, "mutee_id" => target.id}}
  end

  defp expire(relationship) do
    relationship
    |> Ecto.Changeset.change(expires_at: past())
    |> Repo.update!()
  end

  defp past, do: DateTime.utc_now() |> DateTime.add(-1) |> DateTime.truncate(:second)

  defp conversation(source, target) do
    {:ok, activity} =
      CommonAPI.post(target, %{status: "@#{source.nickname} private mute fixture"})

    activity
  end

  defp timer do
    [job] = Oban.Testing.all_enqueued(repo: Repo, worker: MuteExpireWorker)
    %Job{args: job.args}
  end

  defp due(%Job{} = job),
    do: %{job | args: Map.put(job.args, "expires_at", DateTime.to_iso8601(past()))}

  test "an account timer does not remove a renewed mute", %{source: source, target: target} do
    assert {:ok, _} = User.mute(source, target, %{duration: 60})
    old_job = account_job(source, target)
    assert {:ok, _} = User.mute(source, target, %{duration: 3_600})
    assert :ok = MuteExpireWorker.perform(old_job)
    assert User.mutes?(source, target)
    assert User.muted_notifications?(source, target)
  end

  test "a timed account mute changed to permanent survives its timer", context do
    assert {:ok, _} = User.mute(context.source, context.target, %{duration: 60})
    assert {:ok, _} = User.mute(context.source, context.target)
    assert :ok = MuteExpireWorker.perform(account_job(context.source, context.target))
    assert User.mutes?(context.source, context.target)
    assert User.muted_notifications?(context.source, context.target)
  end

  test "expiry removes only the relationship whose own deadline passed", context do
    {:ok, relationship} = UserRelationship.create_mute(context.source, context.target, past())
    assert {:ok, _} = UserRelationship.create_notification_mute(context.source, context.target)
    assert :ok = MuteExpireWorker.perform(account_job(context.source, context.target))
    assert Repo.get(UserRelationship, relationship.id) == nil
    refute User.mutes?(context.source, context.target)
    assert User.muted_notifications?(context.source, context.target)
  end

  test "notification expiry leaves a permanent content mute intact", context do
    assert {:ok, _} = UserRelationship.create_mute(context.source, context.target)

    assert {:ok, _} =
             UserRelationship.create_notification_mute(context.source, context.target, past())

    assert :ok = MuteExpireWorker.perform(account_job(context.source, context.target))
    assert User.mutes?(context.source, context.target)
    refute User.muted_notifications?(context.source, context.target)
  end

  test "due account timers are duplicate-safe and invalidate warm projections", context do
    {:ok, relationships} = User.mute(context.source, context.target, %{duration: 60})
    assert User.mutes?(context.source, context.target)
    Enum.each(relationships, &expire/1)
    assert :ok = MuteExpireWorker.perform(account_job(context.source, context.target))
    assert :ok = MuteExpireWorker.perform(account_job(context.source, context.target))
    refute User.mutes?(context.source, context.target)
    refute User.muted_notifications?(context.source, context.target)
  end

  test "changing notification preference clears the previous notification mute", context do
    assert {:ok, _} = User.mute(context.source, context.target)
    assert {:ok, [_]} = User.mute(context.source, context.target, %{notifications: false})
    assert User.mutes?(context.source, context.target)
    refute User.muted_notifications?(context.source, context.target)
  end

  test "failed account scheduling rolls back both policies", context do
    with_mock MuteExpireWorker, [:passthrough],
      schedule_user: fn _, _, _ -> {:error, :fixture_enqueue} end do
      assert {:error, :fixture_enqueue} =
               User.mute(context.source, context.target, %{duration: 60})
    end

    refute User.mutes?(context.source, context.target)
    refute User.muted_notifications?(context.source, context.target)
  end

  test "outer rollback retains neither account policy nor its timer", context do
    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, _} = User.mute(context.source, context.target, %{duration: 60})
               Repo.rollback(:fixture_rollback)
             end)

    refute User.mutes?(context.source, context.target)
    assert Oban.Testing.all_enqueued(repo: Repo, worker: MuteExpireWorker) == []
  end

  test "invalid durations are client failures without changing account policy", context do
    for duration <- [-1, nil, "60", 1.5, 9_999_999_999_999_999_999] do
      assert {:error, "Invalid mute duration"} =
               User.mute(context.source, context.target, %{duration: duration})
    end

    refute User.mutes?(context.source, context.target)
    assert Oban.Testing.all_enqueued(repo: Repo, worker: MuteExpireWorker) == []
  end

  test "deadline rounding never shortens the requested interval" do
    before = DateTime.utc_now()
    assert {:ok, deadline} = MuteExpireWorker.expiration_at(60)
    after_call = DateTime.utc_now()
    refute DateTime.compare(deadline, DateTime.add(before, 60)) == :lt
    refute DateTime.compare(deadline, DateTime.add(after_call, 61)) == :gt
    assert deadline.microsecond == {0, 0}
    assert {:ok, nil} = MuteExpireWorker.expiration_at(0)
  end

  test "a conversation timer retains the mute before its deadline", context do
    activity = conversation(context.source, context.target)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity, %{expires_in: 60})
    assert {:snooze, remaining} = MuteExpireWorker.perform(timer())
    assert remaining > 0
    assert CommonAPI.thread_muted?(context.source, activity)
  end

  test "a due conversation timer expires its exact instance idempotently", context do
    activity = conversation(context.source, context.target)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity, %{expires_in: 60})
    job = timer() |> due()
    assert :ok = MuteExpireWorker.perform(job)
    assert :ok = MuteExpireWorker.perform(job)
    refute CommonAPI.thread_muted?(context.source, activity)
  end

  test "a recreated permanent conversation mute survives an old timer", context do
    activity = conversation(context.source, context.target)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity, %{expires_in: 60})
    old_job = timer() |> due()
    assert {:ok, _} = CommonAPI.remove_mute(context.source, activity)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity)
    assert :ok = MuteExpireWorker.perform(old_job)
    assert CommonAPI.thread_muted?(context.source, activity)
  end

  test "a timer cannot remove another owner's conversation mute", context do
    activity = conversation(context.source, context.target)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity, %{expires_in: 60})
    job = timer() |> due()
    forged = %{job | args: Map.put(job.args, "user_id", context.target.id)}
    assert :ok = MuteExpireWorker.perform(forged)
    assert CommonAPI.thread_muted?(context.source, activity)
  end

  test "legacy conversation timers cannot claim a current mute", context do
    activity = conversation(context.source, context.target)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity)

    assert {:cancel, :unversioned_conversation_mute} =
             MuteExpireWorker.perform(%Job{
               args: %{
                 "op" => "unmute_conversation",
                 "user_id" => context.source.id,
                 "activity_id" => activity.id
               }
             })

    assert CommonAPI.thread_muted?(context.source, activity)
  end

  test "failed conversation scheduling retains neither mute nor read acknowledgement", context do
    activity = conversation(context.source, context.target)

    with_mock MuteExpireWorker, [:passthrough],
      schedule_conversation: fn _, _, _, _ -> {:error, :fixture_enqueue} end do
      assert {:error, :fixture_enqueue} =
               CommonAPI.add_mute(context.source, activity, %{expires_in: 60})
    end

    refute ThreadMute.exists?(context.source.id, activity.data["context"])
  end

  test "invalid conversation duration leaves the thread unmuted", context do
    activity = conversation(context.source, context.target)
    assert {:error, _} = CommonAPI.add_mute(context.source, activity, %{expires_in: -1})
    refute CommonAPI.thread_muted?(context.source, activity)
  end

  test "malformed timer identities and deadlines discard cleanly", context do
    activity = conversation(context.source, context.target)
    assert {:ok, _} = CommonAPI.add_mute(context.source, activity, %{expires_in: 60})
    job = timer()

    for {key, value} <- [
          {"thread_mute_id", "bad"},
          {"thread_mute_id", nil},
          {"thread_mute_id", -1},
          {"thread_mute_id", 9_223_372_036_854_775_808},
          {"thread_mute_id", "9223372036854775808"},
          {"expires_at", "bad"},
          {"user_id", "bad"}
        ] do
      assert :discard = MuteExpireWorker.perform(%{job | args: Map.put(job.args, key, value)})
    end

    assert CommonAPI.thread_muted?(context.source, activity)
  end
end

# end of mute_expire_lifecycle_test.exs
