# Unfathomably backend actor relationship retention
#
# File: actor_deletion_relationship_retention_test.exs
# Purpose: Preserve moderation policy for purged actors without ghost cache entries.
# Responsibilities: Exercise warm block/mute caches on soft and physical deletion.
# This file does not send follows, blocks or posts to production protocols.

defmodule Pleroma.ActorDeletionRelationshipRetentionTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Workers.DeleteWorker

  setup do
    clear_config([:external_user_sync], false)
    :ok
  end

  test "purging a remote actor preserves warm block and mute policy" do
    source = insert(:user)
    target = insert(:user, local: false)
    assert {:ok, _} = UserRelationship.create_block(source, target)
    assert {:ok, _} = UserRelationship.create_mute(source, target)
    assert target.ap_id in User.cached_blocked_users_ap_ids(source)
    assert target.ap_id in User.cached_muted_users_ap_ids(source)
    assert {:ok, _} = User.perform(:delete, target)
    assert %User{is_active: false} = Repo.get(User, target.id)
    assert UserRelationship.block_exists?(source, target)
    assert UserRelationship.mute_exists?(source, target)
    assert target.ap_id in User.cached_blocked_users_ap_ids(source)
    assert target.ap_id in User.cached_muted_users_ap_ids(source)
  end

  test "physical deletion removes cascaded relationships from warm source caches" do
    source = insert(:user)
    target = insert(:user, is_confirmed: false)
    assert {:ok, _} = UserRelationship.create_block(source, target)
    assert {:ok, _} = UserRelationship.create_mute(source, target)
    assert target.ap_id in User.cached_blocked_users_ap_ids(source)
    assert target.ap_id in User.cached_muted_users_ap_ids(source)
    assert {:ok, _} = User.perform(:delete, target)
    refute Repo.get(User, target.id)
    refute UserRelationship.block_exists?(source, target)
    refute UserRelationship.mute_exists?(source, target)
    refute target.ap_id in User.cached_blocked_users_ap_ids(source)
    refute target.ap_id in User.cached_muted_users_ap_ids(source)
  end

  test "physical deletion also clears warm projections belonging to remote sources" do
    source = insert(:user, local: false)
    target = insert(:user, is_confirmed: false)
    assert {:ok, _} = UserRelationship.create_block(source, target)
    assert {:ok, _} = UserRelationship.create_mute(source, target)
    assert target.ap_id in User.cached_blocked_users_ap_ids(source)
    assert target.ap_id in User.cached_muted_users_ap_ids(source)
    assert {:ok, _} = User.perform(:delete, target)
    refute target.ap_id in User.cached_blocked_users_ap_ids(source)
    refute target.ap_id in User.cached_muted_users_ap_ids(source)
  end

  test "a missing-user retry finishes policy cache cleanup without clearing unrelated entries" do
    source = insert(:user)
    target = insert(:user, is_confirmed: false)
    retained = insert(:user)
    assert {:ok, _} = UserRelationship.create_block(source, target)
    assert {:ok, _} = UserRelationship.create_block(source, retained)
    assert {:ok, _} = UserRelationship.create_mute(source, target)
    assert target.ap_id in User.cached_blocked_users_ap_ids(source)
    assert target.ap_id in User.cached_muted_users_ap_ids(source)
    marker = "unrelated-delete-cache-fixture:#{source.id}"
    assert {:ok, _} = Cachex.put(:user_cache, marker, [target.ap_id])

    # Simulate a process stopping after PostgreSQL committed the FK cascade.
    assert {:ok, _} = Repo.delete(target)

    assert {:cancel, :user_not_found} =
             DeleteWorker.perform(%Oban.Job{
               args: %{
                 "op" => "delete_user",
                 "user_id" => target.id,
                 "actor_id" => target.ap_id
               }
             })

    refute target.ap_id in User.cached_blocked_users_ap_ids(source)
    refute target.ap_id in User.cached_muted_users_ap_ids(source)
    assert retained.ap_id in User.cached_blocked_users_ap_ids(source)
    assert {:ok, [actor_id]} = Cachex.get(:user_cache, marker)
    assert actor_id == target.ap_id
  end
end

# end of actor_deletion_relationship_retention_test.exs
