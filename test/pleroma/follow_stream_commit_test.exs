# Project: Unfathomably follow stream contracts
# File: follow_stream_commit_test.exs
# Purpose: Prove relationship events reflect committed account and SQL state.
# Responsibilities: Original controls, duplicates, rollback and real user streams.
# This file does not create production accounts, follows or protocol deliveries.

defmodule Pleroma.FollowStreamCommitTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Streamer
  alias Pleroma.Workers.InstanceMetadataWorker

  @moduletag needs_streamer: true

  setup do
    %{source: insert(:user), target: insert(:user)}
  end

  @tag native_149_baseline: true
  test "an outer transaction cannot announce a follow that may still roll back", context do
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _, _} = FollowingRelationship.follow(context.source, context.target)
                 assert observed_events() == []
                 Repo.rollback(:fixture_rollback)
               end)

      assert observed_events() == []
    end
  end

  @tag native_149_baseline: true
  test "a duplicate accepted request does not advertise an unchanged pending row", context do
    FollowingRelationship.follow(context.source, context.target, :follow_pending)
    drain_real_events()
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      assert {:ok, _, _} =
               FollowingRelationship.follow(context.source, context.target, :follow_accept)

      assert [%{state: :follow_pending}] = observed_events()
      assert FollowingRelationship.get(context.source, context.target).state == :follow_pending
    end
  end

  @tag native_149_baseline: true
  test "a duplicate pending inbound row does not enqueue accepted-peer discovery", context do
    remote =
      insert(:user,
        local: false,
        ap_id: "https://pending-native149.invalid/users/reader",
        nickname: "reader@pending-native149.invalid"
      )

    FollowingRelationship.follow(remote, context.target, :follow_pending)
    refute_enqueued(worker: InstanceMetadataWorker)
    FollowingRelationship.follow(remote, context.target, :follow_accept)
    assert FollowingRelationship.get(remote, context.target).state == :follow_pending
    refute_enqueued(worker: InstanceMetadataWorker)
  end

  test "committed follows publish current counters after cache effects", context do
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      assert {:ok, :done} =
               Repo.transaction(fn ->
                 FollowingRelationship.follow(context.source, context.target)
                 assert observed_events() == []
                 :done
               end)

      assert [%{state: :follow_accept, following_count: 1, follower_count: 1}] = observed_events()
      assert User.get_cached_by_id(context.source.id).following_count == 1
      assert User.get_cached_by_id(context.target.id).follower_count == 1
    end
  end

  test "nested follow saves wait for the outer commit", context do
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      assert {:ok, :done} =
               Repo.transaction(fn ->
                 Repo.transaction(fn ->
                   FollowingRelationship.follow(context.source, context.target)
                 end)

                 assert observed_events() == []
                 :done
               end)

      assert [%{state: :follow_accept}] = observed_events()
    end
  end

  test "follow then unfollow in one transaction publishes only the final state", context do
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      Repo.transaction(fn ->
        FollowingRelationship.follow(context.source, context.target)
        FollowingRelationship.unfollow(context.source, context.target)
      end)

      assert [%{state: :unfollow, following_count: 0, follower_count: 0}] = observed_events()
    end
  end

  test "an explicit pending acceptance publishes the state actually stored", context do
    FollowingRelationship.follow(context.source, context.target, :follow_pending)
    drain_real_events()
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      assert {:ok, _, _} =
               FollowingRelationship.update(context.source, context.target, :follow_accept)

      assert [%{state: :follow_accept}] = observed_events()
    end
  end

  test "an unchanged accepted row does not become a pending stream event", context do
    FollowingRelationship.follow(context.source, context.target, :follow_accept)
    drain_real_events()
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      FollowingRelationship.follow(context.source, context.target, :follow_pending)
      assert [%{state: :follow_accept}] = observed_events()
    end
  end

  test "a target deleted before commit does not become a phantom stream profile", context do
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      Repo.transaction(fn ->
        FollowingRelationship.follow(context.source, context.target)
        Repo.delete!(context.target)
      end)

      assert observed_events() == []
    end
  end

  test "profiles changed later in the transaction are reloaded for the event", context do
    parent = self()

    with_mock Streamer, [:passthrough], stream: capture_stream(parent) do
      Repo.transaction(fn ->
        FollowingRelationship.follow(context.source, context.target)
        Repo.update!(Ecto.Changeset.change(context.source, name: "current source"))
        Repo.update!(Ecto.Changeset.change(context.target, name: "current target"))
      end)

      assert [%{source_name: "current source", target_name: "current target"}] = observed_events()
    end
  end

  test "stream failure is diagnostic and does not falsely reject a committed follow", context do
    with_mock Streamer, [:passthrough],
      stream: fn _topic, _item -> {:error, :fixture_disconnected} end do
      log =
        capture_log(fn ->
          assert {:ok, _, _} = FollowingRelationship.follow(context.source, context.target)
        end)

      assert log =~ "Stream callback failed after commit"
      assert FollowingRelationship.following?(context.source, context.target)
    end
  end

  test "real authenticated user stream receives committed relationship JSON", context do
    connect_user_stream(context.source)

    Repo.transaction(fn ->
      FollowingRelationship.follow(context.source, context.target)
      refute_received {:text, _event}
    end)

    assert_receive {:text, event}, 1_000

    assert %{"event" => "pleroma:follow_relationships_update", "payload" => payload} =
             Jason.decode!(event)

    assert %{
             "state" => "follow_accept",
             "follower" => %{"following_count" => 1},
             "following" => %{"follower_count" => 1}
           } = Jason.decode!(payload)
  end

  test "real authenticated user stream receives no rolled-back follow", context do
    connect_user_stream(context.source)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               FollowingRelationship.follow(context.source, context.target)
               Repo.rollback(:fixture_rollback)
             end)

    refute_received {:text, _event}
  end

  test "real user stream reports pending state for a no-op accepted request", context do
    FollowingRelationship.follow(context.source, context.target, :follow_pending)
    connect_user_stream(context.source)
    FollowingRelationship.follow(context.source, context.target, :follow_accept)
    assert_receive {:text, event}, 1_000
    payload = event |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
    assert payload["state"] == "follow_pending"
  end

  test "real follow stream retains hidden-counter privacy for the target", context do
    target =
      Repo.update!(
        Ecto.Changeset.change(context.target,
          hide_followers: true,
          hide_follows: true,
          hide_followers_count: true,
          hide_follows_count: true
        )
      )

    connect_user_stream(context.source)
    FollowingRelationship.follow(context.source, target)
    assert_receive {:text, event}, 1_000
    payload = event |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
    assert payload["follower"]["following_count"] == 1
    assert payload["following"]["follower_count"] == 0
    assert payload["following"]["following_count"] == 0
  end

  defp connect_user_stream(user) do
    token = insert(:oauth_token, user: user, scopes: ["read"])
    assert {:ok, _topic} = Streamer.get_topic_and_add_socket("user", user, token)
  end

  @tag native_149_counter_baseline: true
  test "follower refresh repairs SQL even when the computed count equals a stale profile", %{
    target: target
  } do
    assert {1, _} =
             Repo.update_all(from(user in User, where: user.id == ^target.id),
               set: [follower_count: 1]
             )

    assert {:ok, refreshed} = User.update_follower_count(target)
    assert refreshed.follower_count == 0
    assert User.get_by_id(target.id).follower_count == 0
  end

  @tag native_149_counter_baseline: true
  test "following refresh repairs SQL even when the computed count equals a stale profile", %{
    source: source
  } do
    assert {1, _} =
             Repo.update_all(from(user in User, where: user.id == ^source.id),
               set: [following_count: 1]
             )

    assert {:ok, refreshed} = User.update_following_count(source)
    assert refreshed.following_count == 0
    assert User.get_by_id(source.id).following_count == 0
  end

  defp capture_stream(parent) do
    fn "follow_relationship", item ->
      send(
        parent,
        {:native149_follow_event,
         %{
           state: item.state,
           source_id: item.follower.id,
           target_id: item.following.id,
           following_count: item.follower.following_count,
           follower_count: item.following.follower_count,
           source_name: item.follower.name,
           target_name: item.following.name
         }}
      )

      :ok
    end
  end

  defp observed_events(acc \\ []) do
    receive do
      {:native149_follow_event, event} -> observed_events([event | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp drain_real_events do
    receive do
      {:text, _event} -> drain_real_events()
    after
      0 -> :ok
    end
  end
end

# end of follow_stream_commit_test.exs
