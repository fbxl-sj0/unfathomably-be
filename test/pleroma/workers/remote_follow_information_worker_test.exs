# Unfathomably BE - remote_follow_information_worker_test.exs
# Verifies delayed, coalesced remote follow metadata refresh behavior.

defmodule Pleroma.Workers.RemoteFollowInformationWorkerTest do
  use Pleroma.DataCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Workers.RemoteFollowInformationWorker

  setup do
    clear_config([:instance, :external_user_synchronization], true)
    Code.ensure_loaded!(ActivityPub)
    :ok
  end

  test "schedules one delayed refresh per actor" do
    ap_id = "https://remote.example/users/follow-info"

    assert {:ok, first} = RemoteFollowInformationWorker.schedule(ap_id)
    assert {:ok, repeated} = RemoteFollowInformationWorker.schedule(ap_id)

    assert first.id == repeated.id
    assert DateTime.compare(first.scheduled_at, DateTime.utc_now()) == :gt
  end

  test "relationship updates enqueue without fetching collections inline" do
    user =
      Pleroma.Factory.insert(:user,
        local: false,
        ap_id: "https://remote.example/users/follow-info-user",
        following_address: "https://remote.example/users/follow-info-user/following",
        follower_address: "https://remote.example/users/follow-info-user/followers"
      )

    assert ^user = User.maybe_fetch_follow_information(user)

    assert_enqueued(
      worker: RemoteFollowInformationWorker,
      args: %{"op" => "refresh", "ap_id" => user.ap_id}
    )
  end

  test "worker refreshes and persists cached follow counts" do
    user =
      Pleroma.Factory.insert(:user,
        local: false,
        ap_id: "https://remote.example/users/follow-info-counts",
        following_address: "https://remote.example/users/follow-info-counts/following",
        follower_address: "https://remote.example/users/follow-info-counts/followers"
      )

    info = %{
      hide_followers: false,
      hide_follows: false,
      follower_count: 7,
      following_count: 9
    }

    with_mock ActivityPub, [:passthrough],
      fetch_follow_information_for_user: fn _user -> {:ok, info} end do
      assert :ok =
               RemoteFollowInformationWorker.perform(%Oban.Job{
                 args: %{"op" => "refresh", "ap_id" => user.ap_id}
               })
    end

    refreshed_user = Repo.get!(User, user.id)
    assert refreshed_user.follower_count == 7
    assert refreshed_user.following_count == 9
  end

  test "peer rate limits remain retryable" do
    user =
      Pleroma.Factory.insert(:user,
        local: false,
        ap_id: "https://remote.example/users/follow-info-limited",
        following_address: "https://remote.example/users/follow-info-limited/following",
        follower_address: "https://remote.example/users/follow-info-limited/followers"
      )

    with_mock ActivityPub, [:passthrough],
      fetch_follow_information_for_user: fn _user -> {:error, {:http, 429}} end do
      assert {:error, {:http, 429}} =
               RemoteFollowInformationWorker.perform(%Oban.Job{
                 args: %{"op" => "refresh", "ap_id" => user.ap_id}
               })
    end
  end

  test "an origin mismatch logs the failure and cancels the current refresh job" do
    user =
      Pleroma.Factory.insert(:user,
        local: false,
        ap_id: "https://remote.example/users/wrong-origin",
        following_address: "https://remote.example/users/wrong-origin/following",
        follower_address: "https://remote.example/users/wrong-origin/followers",
        follower_count: 11,
        following_count: 12
      )

    with_mock ActivityPub, [:passthrough],
      fetch_follow_information_for_user: fn _user -> {:error, :collection_origin_mismatch} end do
      log =
        capture_log(fn ->
          assert {:cancel, :collection_origin_mismatch} =
                   RemoteFollowInformationWorker.perform(%Oban.Job{
                     args: %{"op" => "refresh", "ap_id" => user.ap_id}
                   })
        end)

      assert log =~
               "Follower/Following counter update for #{user.ap_id} failed: :collection_origin_mismatch"
    end

    unchanged = Repo.get!(User, user.id)
    assert unchanged.follower_count == 11
    assert unchanged.following_count == 12
  end
end

# end of remote_follow_information_worker_test.exs
