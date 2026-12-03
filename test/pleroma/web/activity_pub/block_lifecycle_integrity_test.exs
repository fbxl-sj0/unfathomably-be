# Unfathomably block lifecycle integrity
# File: block_lifecycle_integrity_test.exs
# Purpose: Keep failed moderation decisions from committing partial cleanup.
# Responsibilities: Real relationship rollback and ActivityPub error contracts.
# Does not contact remote servers or assert private block-sync support.

defmodule Pleroma.Web.ActivityPub.BlockLifecycleIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Conversation.Participation
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.CommonAPI

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :external_user_synchronization], false)
    clear_config([:activitypub, :unfollow_blocked], true)
    {:ok, blocker: insert(:user), blocked: insert(:user)}
  end

  test "failed block storage restores both accepted follows and subscription", context do
    establish_relationships(context)
    before_counts = counts(context)

    with_mock UserRelationship, [:passthrough],
      create_block: fn _, _ -> {:error, :block_storage_failed} end do
      assert {:error, :block_storage_failed} = User.block(context.blocker, context.blocked)
    end

    assert_relationships(context)
    assert counts(context) == before_counts
    assert cached_counts(context) == before_counts
    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "pending follow rejection failure returns an error and preserves the request", context do
    {:ok, _, _} =
      FollowingRelationship.update(context.blocked, context.blocker, :follow_pending)

    relationship = FollowingRelationship.get(context.blocked, context.blocker)

    with_mock CommonAPI, [:passthrough],
      reject_follow_request: fn _, _ -> {:error, :reject_failed} end do
      assert {:error, :reject_failed} = User.block(context.blocker, context.blocked)
    end

    assert Repo.get!(FollowingRelationship, relationship.id).state == :follow_pending
    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "subscription deletion failure rolls back follow cleanup", context do
    establish_relationships(context)

    with_mock UserRelationship, [:passthrough],
      delete_inverse_subscription: fn _, _ -> {:error, :unsubscribe_failed} end do
      assert {:error, :unsubscribe_failed} = User.block(context.blocker, context.blocked)
    end

    assert_relationships(context)
    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "read acknowledgement failure rolls back prior subscription deletion", context do
    {:ok, _} = UserRelationship.create_inverse_subscription(context.blocker, context.blocked)

    with_mock Participation, [:passthrough],
      mark_all_as_read: fn _, _ -> {:error, :read_failed} end do
      assert {:error, :read_failed} = User.block(context.blocker, context.blocked)
    end

    assert UserRelationship.inverse_subscription_exists?(context.blocker, context.blocked)
    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "counter update failure returns an ordinary error", context do
    with_mock Repo, [:passthrough],
      update_all: fn query, options ->
        if match?(%Ecto.Query{from: %{source: {"users", User}}}, query) do
          # Counter writes use update_all, not changeset updates. Abort through
          # the actual owning transaction rather than inventing a return tuple
          # that Ecto's bulk update API cannot produce.
          Repo.rollback(:counter_failed)
        else
          :meck.passthrough([query, options])
        end
      end do
      assert {:error, :counter_failed} = User.block(context.blocker, context.blocked)
      assert_called(Repo.update_all(:_, :_))
    end

    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "successful block removes both follows and the inverse subscription", context do
    establish_relationships(context)

    assert {:ok, %UserRelationship{relationship_type: :block}} =
             User.block(context.blocker, context.blocked)

    refute User.following?(context.blocker, context.blocked)
    refute User.following?(context.blocked, context.blocker)
    refute UserRelationship.inverse_subscription_exists?(context.blocker, context.blocked)
    assert UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "reverse accepted follow obeys unfollow_blocked policy", context do
    clear_config([:activitypub, :unfollow_blocked], false)
    establish_relationships(context)

    assert {:ok, _} = User.block(context.blocker, context.blocked)

    refute User.following?(context.blocker, context.blocked)
    assert User.following?(context.blocked, context.blocker)
    refute UserRelationship.inverse_subscription_exists?(context.blocker, context.blocked)
  end

  test "reverse pending request is still rejected when accepted follows are preserved", context do
    clear_config([:activitypub, :unfollow_blocked], false)
    {:ok, _, _} = FollowingRelationship.update(context.blocked, context.blocker, :follow_pending)

    assert {:ok, _} = User.block(context.blocker, context.blocked)
    assert FollowingRelationship.get(context.blocked, context.blocker) == nil
  end

  test "repeat blocking stays idempotent", context do
    assert {:ok, first} = User.block(context.blocker, context.blocked)
    assert {:ok, second} = User.block(context.blocker, context.blocked)
    assert first.id == second.id
  end

  test "helper block lookup returns an error for an uncached target", context do
    assert {:error, :block_user_not_found} =
             User.block(context.blocker, %{ap_id: missing_actor()})
  end

  test "helper unblock lookup returns an error for an uncached target", context do
    assert {:error, :block_user_not_found} =
             User.unblock(context.blocker, %{ap_id: missing_actor()})
  end

  test "incoming block reports failed persistence", context do
    object = block_object(context)

    with_mock UserRelationship, [:passthrough],
      create_block: fn _, _ -> {:error, :block_storage_failed} end do
      assert {:error, :block_storage_failed} = SideEffects.handle(object, [])
    end

    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "incoming block reports a disappeared blocker", context do
    object = block_object(context)
    object = %{object | data: Map.put(object.data, "actor", missing_actor())}
    assert {:error, :block_user_not_found} = SideEffects.handle(object, [])
  end

  test "incoming block reports a disappeared target", context do
    object = block_object(context)
    object = %{object | data: Map.put(object.data, "object", missing_actor())}
    assert {:error, :block_user_not_found} = SideEffects.handle(object, [])
  end

  test "scoped moderation block never creates a global user block", context do
    object = block_object(context)
    object = %{object | data: Map.put(object.data, "target", "https://group.example/collection")}

    with_mock User, [:passthrough], block: fn _, _ -> raise "global block called" end do
      assert {:ok, ^object, []} = SideEffects.handle(object, [])
    end
  end

  test "local block pipeline does not commit an envelope after failed storage", context do
    activities = Repo.aggregate(Activity, :count, :id)

    with_mock UserRelationship, [:passthrough],
      create_block: fn _, _ -> {:error, :block_storage_failed} end do
      assert {:error, _} = CommonAPI.block(context.blocker, context.blocked)
    end

    assert Repo.aggregate(Activity, :count, :id) == activities
    refute UserRelationship.block_exists?(context.blocker, context.blocked)
  end

  test "undo block reports disappeared actors rather than returning nil", context do
    object = block_object(context)
    object = %{object | data: Map.put(object.data, "actor", missing_actor())}
    assert {:error, :block_user_not_found} = SideEffects.handle_undoing(object)
  end

  defp establish_relationships(context) do
    {:ok, _, _} = FollowingRelationship.update(context.blocker, context.blocked, :follow_accept)
    {:ok, _, _} = FollowingRelationship.update(context.blocked, context.blocker, :follow_accept)
    {:ok, _} = UserRelationship.create_inverse_subscription(context.blocker, context.blocked)
  end

  defp assert_relationships(context) do
    assert User.following?(context.blocker, context.blocked)
    assert User.following?(context.blocked, context.blocker)
    assert UserRelationship.inverse_subscription_exists?(context.blocker, context.blocked)
  end

  defp counts(context) do
    Enum.map([context.blocker, context.blocked], fn user ->
      persisted = Repo.get!(User, user.id)
      {persisted.follower_count, persisted.following_count}
    end)
  end

  defp cached_counts(context) do
    Enum.map([context.blocker, context.blocked], fn user ->
      cached = User.get_cached_by_ap_id(user.ap_id)
      {cached.follower_count, cached.following_count}
    end)
  end

  defp block_object(context) do
    %Activity{
      data: %{
        "type" => "Block",
        "actor" => context.blocker.ap_id,
        "object" => context.blocked.ap_id
      }
    }
  end

  defp missing_actor, do: "https://missing-block.example/actors/#{Ecto.UUID.generate()}"
end

# end of block_lifecycle_integrity_test.exs
