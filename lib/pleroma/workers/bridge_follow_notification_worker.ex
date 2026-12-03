# Unfathomably BE
# ----------------
#
# File: workers/bridge_follow_notification_worker.ex
#
# Purpose:
#   Repair missing local notifications for accepted Bluesky and Nostr follows.
#
# Responsibilities:
#   - find bounded batches of bridged relationships without a notification
#   - replay them through the idempotent bridge-follow notification helper
#   - leave ordinary ActivityPub and local relationships untouched
#
# This file intentionally does NOT discover followers, alter relationships, or
# publish events to any protocol.

defmodule Pleroma.Workers.BridgeFollowNotificationWorker do
  use Pleroma.Workers.WorkerHelper,
    queue: "background",
    max_attempts: 4,
    unique: [period: :infinity, states: :incomplete]

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.ATProto.Identity, as: ATIdentity
  alias Pleroma.ATProto.Subscription
  alias Pleroma.BridgeFollowNotification
  alias Pleroma.FollowingRelationship
  alias Pleroma.Nostr.Entity
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User

  @batch_limit 500

  @impl Oban.Worker
  def perform(%Job{args: args}) when args == %{} do
    with :ok <- notify_pairs(:atproto, missing_atproto_pairs()),
         :ok <- notify_pairs(:nostr, missing_nostr_pairs()) do
      :ok
    end
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp missing_atproto_pairs do
    Subscription
    |> join(:inner, [subscription], identity in ATIdentity,
      on: identity.id == subscription.follower_identity_id
    )
    |> join(:inner, [_subscription, identity], follower in User,
      on: follower.id == identity.user_id
    )
    |> join(:inner, [subscription, _identity, _follower], target in User,
      on: target.id == subscription.target_user_id and target.local == true
    )
    |> join(
      :inner,
      [_subscription, _identity, follower, target],
      relationship in FollowingRelationship,
      on:
        relationship.follower_id == follower.id and
          relationship.following_id == target.id and
          relationship.state == ^:follow_accept
    )
    |> join(
      :left,
      [_subscription, _identity, follower, target, _relationship],
      activity in Activity,
      on:
        activity.actor == follower.ap_id and
          fragment("?->>'object' = ?", activity.data, target.ap_id) and
          fragment("?->>'unfathomably:bridgeProtocol' = 'atproto'", activity.data)
    )
    |> join(
      :left,
      [_subscription, _identity, _follower, target, _relationship, activity],
      notification in Notification,
      on: notification.activity_id == activity.id and notification.user_id == target.id
    )
    |> where(
      [_subscription, _identity, _follower, _target, _relationship, _activity, notification],
      is_nil(notification.id)
    )
    |> order_by([subscription], asc: subscription.id)
    |> limit(^@batch_limit)
    |> select(
      [subscription, _identity, follower, target],
      {follower, target, subscription.follower_did, subscription.inserted_at}
    )
    |> Repo.all()
  end

  defp missing_nostr_pairs do
    FollowingRelationship
    |> join(:inner, [relationship], follower in User, on: follower.id == relationship.follower_id)
    |> join(:inner, [relationship, _follower], target in User,
      on:
        target.id == relationship.following_id and target.local == true and
          relationship.state == ^:follow_accept
    )
    |> join(:inner, [_relationship, follower, _target], follower_entity in Entity,
      on: follower_entity.user_id == follower.id and follower_entity.kind == "mirror_profile"
    )
    |> join(:inner, [_relationship, _follower, target, _follower_entity], target_entity in Entity,
      on: target_entity.user_id == target.id and target_entity.kind == "local_actor"
    )
    |> join(
      :left,
      [_relationship, follower, target, _follower_entity, _target_entity],
      activity in Activity,
      on:
        activity.actor == follower.ap_id and
          fragment("?->>'object' = ?", activity.data, target.ap_id) and
          fragment("?->>'unfathomably:bridgeProtocol' = 'nostr'", activity.data)
    )
    |> join(
      :left,
      [_relationship, _follower, target, _follower_entity, _target_entity, activity],
      notification in Notification,
      on: notification.activity_id == activity.id and notification.user_id == target.id
    )
    |> where(
      [
        _relationship,
        _follower,
        _target,
        _follower_entity,
        _target_entity,
        _activity,
        notification
      ],
      is_nil(notification.id)
    )
    |> order_by([relationship], asc: relationship.id)
    |> limit(^@batch_limit)
    |> select(
      [relationship, follower, target, follower_entity],
      {follower, target, follower_entity.pubkey, relationship.inserted_at}
    )
    |> Repo.all()
  end

  defp notify_pairs(protocol, pairs) do
    Enum.reduce_while(pairs, :ok, fn {follower, target, source_key, published_at}, :ok ->
      case BridgeFollowNotification.ensure(
             protocol,
             follower,
             target,
             source_key,
             published_at
           ) do
        {:ok, _notification} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end
end

# end of workers/bridge_follow_notification_worker.ex
