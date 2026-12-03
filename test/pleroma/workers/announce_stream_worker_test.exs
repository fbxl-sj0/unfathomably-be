# Unfathomably BE
# File: test/pleroma/workers/announce_stream_worker_test.exs
# Purpose: Prove boost delivery respects outer transactions and rollback.
# Responsibilities: Exercise deferred delivery, hydration, deduplication and deletion.
# This file does not publish production posts or contact remote servers.

defmodule Pleroma.Workers.AnnounceStreamWorkerTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Streamer
  alias Pleroma.Workers.AnnounceStreamWorker

  test "nested boosts enqueue once and stream only after the outer commit" do
    activity = insert(:note_activity)
    booster = insert(:user)
    owner = self()

    with_mock Streamer, [:passthrough], stream: stream_recorder(owner) do
      assert {:ok, announce} =
               Repo.transaction(fn ->
                 {:ok, announce} = CommonAPI.repeat(activity.id, booster)
                 ActivityPub.stream_out(announce)
                 assert_enqueued(worker: AnnounceStreamWorker, args: %{activity_id: announce.id})
                 refute_received {:streamed_announce, _}
                 announce
               end)

      assert [%Oban.Job{}] = all_enqueued(worker: AnnounceStreamWorker)
      assert :ok = perform_job(AnnounceStreamWorker, %{activity_id: announce.id})
      assert_received {:streamed_announce, %Activity{object: %Object{} = object}}
      assert object.data["id"] == activity.data["object"]
    end
  end

  test "rolling back the outer post transaction also removes boost delivery" do
    activity = insert(:note_activity)
    booster = insert(:user)
    owner = self()

    with_mock Streamer, [:passthrough], stream: stream_recorder(owner) do
      assert {:error, :abort_post} =
               Repo.transaction(fn ->
                 assert {:ok, _announce} = CommonAPI.repeat(activity.id, booster)
                 assert_enqueued(worker: AnnounceStreamWorker)
                 Repo.rollback(:abort_post)
               end)

      refute_enqueued(worker: AnnounceStreamWorker)
      refute_received {:streamed_announce, _}
    end
  end

  test "a boost deleted before delivery is not resurrected" do
    activity = insert(:note_activity)
    {:ok, announce} = CommonAPI.repeat(activity.id, insert(:user))
    Repo.delete!(announce)

    assert {:cancel, :announce_no_longer_available} =
             perform_job(AnnounceStreamWorker, %{activity_id: announce.id})
  end

  defp stream_recorder(owner) do
    fn _topics, item ->
      case item do
        %Activity{data: %{"type" => "Announce"}} -> send(owner, {:streamed_announce, item})
        _ -> :ok
      end
    end
  end
end

# end of test/pleroma/workers/announce_stream_worker_test.exs
