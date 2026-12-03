# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: following_relationship_test.exs
# Qualify follow state, counters and discovery without live federation traffic.

defmodule Pleroma.FollowingRelationshipTest do
  use Oban.Testing, repo: Pleroma.Repo
  use Pleroma.DataCase, async: true

  alias Pleroma.FollowingRelationship
  alias Pleroma.Instances
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.InternalFetchActor
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Workers.InstanceMetadataWorker

  import Ecto.Query
  import Pleroma.Factory

  test "domain-block exceptions remain correct with a materialized followed-actor lookup" do
    user = insert(:user, domain_blocks: ["blocked.example"])
    followed = insert(:user, ap_id: "https://blocked.example/users/followed", local: false)
    stranger = insert(:user, ap_id: "https://blocked.example/users/stranger", local: false)
    {:ok, _, _} = FollowingRelationship.follow(user, followed)

    query =
      from(actor in User, as: :user_actor, select: actor.ap_id)
      |> FollowingRelationship.keep_following_or_not_domain_blocked(user)

    {sql, _params} = Ecto.Adapters.SQL.to_sql(:all, Repo, query)
    assert sql =~ "ANY(ARRAY(SELECT"
    actors = Repo.all(query)
    assert followed.ap_id in actors
    refute stranger.ap_id in actors
  end

  describe "follower_count/1" do
    test "returns zero for a transient user without a database id" do
      assert FollowingRelationship.follower_count(%User{}) == 0
    end
  end

  describe "following/1" do
    test "repeated unfollow preserves other follows and their counters" do
      follower = insert(:user)
      followed = insert(:user)
      other = insert(:user)
      assert {:ok, _, _} = FollowingRelationship.follow(follower, followed)
      assert {:ok, _, _} = FollowingRelationship.follow(follower, other)

      assert {:ok, _, _} = FollowingRelationship.unfollow(follower, followed)
      assert {:ok, nil} = FollowingRelationship.unfollow(follower, followed)
      assert FollowingRelationship.get(follower, followed) == nil
      assert FollowingRelationship.get(follower, other)
      assert User.get_by_id(follower.id).following_count == 1
      assert User.get_by_id(followed.id).follower_count == 0
      assert User.get_by_id(other.id).follower_count == 1
    end

    test "removing a pending follow does not decrement accepted follow counters" do
      follower = insert(:user)
      followed = insert(:user)
      assert {:ok, _, _} = FollowingRelationship.follow(follower, followed, :follow_pending)

      assert {:ok, _, _} = FollowingRelationship.unfollow(follower, followed)
      assert {:ok, nil} = FollowingRelationship.unfollow(follower, followed)
      assert User.get_by_id(follower.id).following_count == 0
      assert User.get_by_id(followed.id).follower_count == 0
    end

    test "unfollowing a missing relationship returns the existing no-op shape" do
      follower = insert(:user)
      followed = insert(:user)

      assert {:ok, nil} = FollowingRelationship.unfollow(follower, followed)
    end

    test "following the same account twice leaves one relationship row" do
      user = insert(:user)
      followed = insert(:user)

      assert {:ok, _, _} = FollowingRelationship.follow(user, followed, :follow_accept)
      assert {:ok, _, _} = FollowingRelationship.follow(user, followed, :follow_accept)

      count =
        FollowingRelationship
        |> where(follower_id: ^user.id, following_id: ^followed.id)
        |> Repo.aggregate(:count, :id)

      assert count == 1
      assert FollowingRelationship.following?(user, followed)
    end

    test "returns following addresses without internal.fetch" do
      user = insert(:user)
      fetch_actor = InternalFetchActor.get_actor()
      FollowingRelationship.follow(fetch_actor, user, :follow_accept)
      assert FollowingRelationship.following(fetch_actor) == [user.follower_address]
    end

    test "returns following addresses without relay" do
      user = insert(:user)
      relay_actor = Relay.get_actor()
      FollowingRelationship.follow(relay_actor, user, :follow_accept)
      assert FollowingRelationship.following(relay_actor) == [user.follower_address]
    end

    test "returns following addresses without remote user" do
      user = insert(:user)
      actor = insert(:user, local: false)
      FollowingRelationship.follow(actor, user, :follow_accept)
      assert FollowingRelationship.following(actor) == [user.follower_address]
    end

    test "returns following addresses with local user" do
      user = insert(:user)
      actor = insert(:user, local: true)
      FollowingRelationship.follow(actor, user, :follow_accept)

      assert FollowingRelationship.following(actor) == [
               actor.follower_address,
               user.follower_address
             ]
    end

    test "refreshes cached following AP IDs after relationship changes" do
      user = insert(:user)
      followed = insert(:user)

      assert User.get_cached_user_friends_ap_ids(user) == []

      FollowingRelationship.follow(user, followed, :follow_accept)
      assert User.get_cached_user_friends_ap_ids(user) == [followed.ap_id]

      FollowingRelationship.unfollow(user, followed)
      assert User.get_cached_user_friends_ap_ids(user) == []
    end
  end

  describe "remote instance discovery" do
    test "accepted inbound follows enqueue one host metadata refresh" do
      local_user = insert(:user)

      remote_follower =
        insert(:user,
          local: false,
          nickname: "visitor@new-peer.example",
          ap_id: "https://new-peer.example/users/visitor"
        )

      pending_follower =
        insert(:user,
          local: false,
          nickname: "pending@pending-peer.example",
          ap_id: "https://pending-peer.example/users/pending"
        )

      outbound_target =
        insert(:user,
          local: false,
          nickname: "outbound@outbound-peer.example",
          ap_id: "https://outbound-peer.example/users/outbound"
        )

      assert {:ok, _, _} =
               FollowingRelationship.follow(remote_follower, local_user, :follow_accept)

      assert {:ok, _, _} =
               FollowingRelationship.follow(pending_follower, local_user, :follow_pending)

      assert {:ok, _, _} =
               FollowingRelationship.follow(local_user, outbound_target, :follow_accept)

      assert_enqueued(
        worker: InstanceMetadataWorker,
        args: %{
          "url" => "https://new-peer.example/users/visitor",
          "host" => "new-peer.example"
        }
      )

      assert [%Oban.Job{}] = all_enqueued(worker: InstanceMetadataWorker)
    end
  end

  describe "dormant instance filtering" do
    setup do
      clear_config([:instance, :dormant_instance_timeout_days], 1)
    end

    test "hides followers and following entries from dormant remote instances" do
      user = insert(:user)

      active_remote =
        insert(:user,
          local: false,
          nickname: "active@active.example",
          ap_id: "https://active.example/users/active",
          follower_address: "https://active.example/users/active/followers"
        )

      dormant_remote =
        insert(:user,
          local: false,
          nickname: "dormant@dormant.example",
          ap_id: "https://dormant.example/users/dormant",
          follower_address: "https://dormant.example/users/dormant/followers"
        )

      FollowingRelationship.follow(active_remote, user, :follow_accept)
      FollowingRelationship.follow(dormant_remote, user, :follow_accept)
      FollowingRelationship.follow(user, active_remote, :follow_accept)
      FollowingRelationship.follow(user, dormant_remote, :follow_accept)

      Instances.set_unreachable("dormant.example", Instances.dormant_datetime_threshold())

      assert FollowingRelationship.follower_count(user) == 1
      assert FollowingRelationship.following_count(user) == 1
      assert FollowingRelationship.followers_ap_ids(user) == [active_remote.ap_id]

      assert Enum.sort(FollowingRelationship.following(user)) ==
               Enum.sort([user.follower_address, active_remote.follower_address])
    end
  end
end

# end of following_relationship_test.exs
