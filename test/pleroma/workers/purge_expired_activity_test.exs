# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: purge_expired_activity_test.exs
# Purpose: Verify activity removal and the scheduled deadlines shown to authors.

defmodule Pleroma.Workers.PurgeExpiredActivityTest do
  use Pleroma.DataCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.Workers.PurgeExpiredActivity

  test "enqueue job" do
    activity = insert(:note_activity)
    expires_at = DateTime.add(DateTime.utc_now(), 3601)

    assert {:ok, _} =
             PurgeExpiredActivity.enqueue(%{
               activity_id: activity.id,
               expires_at: expires_at
             })

    assert_enqueued(
      worker: Pleroma.Workers.PurgeExpiredActivity,
      args: %{activity_id: activity.id}
    )

    assert {:ok, _} =
             perform_job(Pleroma.Workers.PurgeExpiredActivity, %{activity_id: activity.id})

    assert %Oban.Job{} = Pleroma.Workers.PurgeExpiredActivity.get_expiration(activity.id)
  end

  test "enqueue job with explicit Oban worker args" do
    activity = insert(:note_activity)
    expires_at = DateTime.add(DateTime.utc_now(), 3601)

    assert {:ok, _} =
             PurgeExpiredActivity.enqueue(%{activity_id: activity.id}, scheduled_at: expires_at)

    assert_enqueued(
      worker: Pleroma.Workers.PurgeExpiredActivity,
      args: %{activity_id: activity.id},
      scheduled_at: expires_at
    )
  end

  test "reads scheduled deadlines in bulk and leaves duplicate jobs for the single lookup" do
    expires_at = DateTime.utc_now() |> DateTime.add(3601) |> DateTime.truncate(:second)
    ids = ~w(scheduled available duplicate missing)

    for id <- ["scheduled", "duplicate", "duplicate"] do
      %{activity_id: id}
      |> PurgeExpiredActivity.new(scheduled_at: expires_at, unique: false)
      |> Oban.insert!()
    end

    %{activity_id: "available"}
    |> PurgeExpiredActivity.new(unique: false)
    |> Oban.insert!()

    times = PurgeExpiredActivity.get_expirations(ids)

    assert DateTime.compare(times["scheduled"], expires_at) == :eq
    assert %{"available" => nil, "missing" => nil} = times
    refute Map.has_key?(times, "duplicate")

    assert_raise Ecto.MultipleResultsError, fn ->
      PurgeExpiredActivity.get_expiration("duplicate")
    end

    assert PurgeExpiredActivity.get_expirations([]) == %{}
  end

  test "cancels if user was not found" do
    activity = insert(:note_activity)

    assert {:ok, _} =
             PurgeExpiredActivity.enqueue(%{
               activity_id: activity.id,
               expires_at: DateTime.add(DateTime.utc_now(), 3601)
             })

    user = Pleroma.User.get_by_ap_id(activity.actor)
    Pleroma.Repo.delete(user)

    assert {:cancel, :user_not_found} =
             perform_job(Pleroma.Workers.PurgeExpiredActivity, %{activity_id: activity.id})
  end

  test "cancels if activity was not found" do
    assert {:ok, _} =
             PurgeExpiredActivity.enqueue(%{
               activity_id: "some_id",
               expires_at: DateTime.add(DateTime.utc_now(), 3601)
             })

    assert {:cancel, :activity_not_found} =
             perform_job(Pleroma.Workers.PurgeExpiredActivity, %{activity_id: "some_if"})
  end
end

# end of purge_expired_activity_test.exs
