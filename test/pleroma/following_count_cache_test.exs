# Project: Unfathomably follow-state qualification
# File: following_count_cache_test.exs
# Purpose: Verify both account caches across pending-to-accepted transitions.
# Responsibilities: Preserve current counters and profiles with stale callers.
# Does not generate public federation traffic or change production accounts.

defmodule Pleroma.FollowingCountCacheTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User

  import Pleroma.Factory

  setup do
    clear_config([:instance, :external_user_synchronization], false)
  end

  test "acceptance refreshes both warmed account caches and the follower's actor list" do
    follower = insert(:user)
    followed = insert(:user, is_locked: true)
    assert {:ok, _, _} = FollowingRelationship.follow(follower, followed, :follow_pending)
    follower = User.get_cached_by_id(follower.id)
    followed = User.get_cached_by_id(followed.id)
    assert follower.following_count == 0
    assert followed.follower_count == 0
    assert User.get_cached_user_friends_ap_ids(follower) == []

    assert {:ok, updated_follower, updated_followed} =
             FollowingRelationship.update(follower, followed, :follow_accept)

    assert updated_follower.following_count == 1
    assert updated_followed.follower_count == 1
    assert User.get_cached_by_id(follower.id).following_count == 1
    assert User.get_cached_by_ap_id(follower.ap_id).following_count == 1
    assert User.get_cached_by_id(followed.id).follower_count == 1
    assert User.get_cached_by_ap_id(followed.ap_id).follower_count == 1
    assert User.get_cached_user_friends_ap_ids(follower) == [followed.ap_id]
  end

  test "stale acceptance inputs cannot reset the other counters in either account cache" do
    follower = insert(:user)
    followed = insert(:user, is_locked: true)
    third_user = insert(:user)
    assert {:ok, _, _} = FollowingRelationship.follow(follower, followed, :follow_pending)
    stale_follower = User.get_cached_by_id(follower.id)
    stale_followed = User.get_cached_by_id(followed.id)

    # These independent relationships advance fields that acceptance does not
    # write. The original request still carries the older actor snapshots.
    assert {:ok, _, _} = FollowingRelationship.follow(third_user, follower, :follow_accept)
    assert {:ok, _, _} = FollowingRelationship.follow(followed, third_user, :follow_accept)
    assert User.get_by_id(follower.id).follower_count == 1
    assert User.get_by_id(followed.id).following_count == 1

    assert {:ok, updated_follower, updated_followed} =
             FollowingRelationship.update(stale_follower, stale_followed, :follow_accept)

    assert {updated_follower.follower_count, updated_followed.following_count} == {1, 1}
    assert User.get_cached_by_id(follower.id).follower_count == 1
    assert User.get_cached_by_ap_id(follower.ap_id).follower_count == 1
    assert User.get_cached_by_id(followed.id).following_count == 1
    assert User.get_cached_by_ap_id(followed.ap_id).following_count == 1
  end

  test "a count refresh does not republish older profile fields into account caches" do
    follower = insert(:user, name: "Older follower name")
    followed = insert(:user, name: "Older followed name", is_locked: true)
    assert {:ok, _, _} = FollowingRelationship.follow(follower, followed, :follow_pending)
    stale_follower = User.get_cached_by_id(follower.id)
    stale_followed = User.get_cached_by_id(followed.id)

    follower |> Ecto.Changeset.change(name: "Current follower name") |> Repo.update!()
    followed |> Ecto.Changeset.change(name: "Current followed name") |> Repo.update!()

    assert {:ok, updated_follower, updated_followed} =
             FollowingRelationship.update(stale_follower, stale_followed, :follow_accept)

    assert {updated_follower.name, updated_followed.name} ==
             {"Current follower name", "Current followed name"}

    assert User.get_cached_by_id(follower.id).name == "Current follower name"
    assert User.get_cached_by_id(followed.id).name == "Current followed name"
  end

  test "an unchanged update refreshes the persisted account without forcing a write" do
    user = insert(:user, name: "Old snapshot")
    stale_user = User.get_cached_by_id(user.id)
    current_user = user |> Ecto.Changeset.change(name: "Current profile") |> Repo.update!()

    assert {:ok, updated_user} =
             User.update_and_set_cache(Ecto.Changeset.change(stale_user))

    assert updated_user.name == "Current profile"
    assert updated_user.updated_at == current_user.updated_at
    assert User.get_cached_by_id(user.id).name == "Current profile"
  end

  test "an unchanged update cannot cache a deleted account as a live identity" do
    user = insert(:user)
    stale_user = User.get_cached_by_id(user.id)
    Repo.delete!(user)

    assert {:error, %Ecto.Changeset{} = changeset} =
             User.update_and_set_cache(Ecto.Changeset.change(stale_user))

    refute changeset.valid?
    assert changeset.action == :update
    assert changeset.errors[:id] == {"is stale", [stale: true]}
    assert User.get_cached_by_id(user.id) == nil
  end

  test "a persisted deactivation survives caching an unrelated field update" do
    user = insert(:user, is_active: true)
    stale_user = User.get_cached_by_id(user.id)
    user |> Ecto.Changeset.change(is_active: false) |> Repo.update!()

    assert {:ok, updated_user} =
             User.update_and_set_cache(Ecto.Changeset.change(stale_user, note_count: 1))

    refute updated_user.is_active
    refute User.get_cached_by_id(user.id).is_active
    refute User.get_cached_by_ap_id(user.ap_id).is_active
  end
end

# end of following_count_cache_test.exs
