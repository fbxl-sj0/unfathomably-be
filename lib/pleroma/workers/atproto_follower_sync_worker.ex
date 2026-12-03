# Unfathomably BE
# ----------------
#
# File: workers/atproto_follower_sync_worker.ex
#
# Purpose:
#   Reconcile Bluesky followers of managed local AT Protocol identities.
#
# Responsibilities:
#   - poll only the bounded follower collections of managed local accounts
#   - project follower profiles through the normal AT identity store
#   - maintain local relationships without emitting federated ActivityPub activities
#   - notify local users through an internal, idempotent follow record
#   - remove only relationships previously created by this bridge
#
# This file intentionally does NOT consume the AT Protocol firehose, publish
# posts or crawl unrelated social graphs.

defmodule Pleroma.Workers.ATProtoFollowerSyncWorker do
  use Pleroma.Workers.WorkerHelper,
    queue: "atproto",
    max_attempts: 4,
    unique: [period: :infinity, states: :incomplete]

  import Ecto.Query

  alias Pleroma.ATProto
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Identities
  alias Pleroma.ATProto.Identity
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Subscription
  alias Pleroma.BridgeFollowNotification
  alias Pleroma.Config
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User

  @page_size 100
  @default_max_pages 20
  @orphan_cleanup_limit 500

  @impl Oban.Worker
  def perform(%Job{args: %{"link_id" => link_id}}) do
    case Link |> Repo.get(link_id) |> Repo.preload(:user) do
      %Link{managed: true, user: %User{} = target} = link ->
        refresh(link, target)

      %Link{} ->
        {:cancel, :not_managed}

      nil ->
        {:cancel, :not_found}
    end
  end

  def perform(%Job{args: args}) when args == %{} do
    if ATProto.enabled?() do
      prune_orphaned_subscriptions()

      Link
      |> where(managed: true)
      |> order_by([link], asc: link.id)
      |> select([link], link.id)
      |> Repo.all()
      |> Enum.each(fn link_id ->
        __MODULE__.new(%{"link_id" => link_id}) |> Oban.insert()
      end)
    end

    :ok
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp refresh(link, target) do
    observed_at = DateTime.utc_now()

    with {:ok, seen_dids} <-
           fetch_pages(link, target, nil, observed_at, 0, MapSet.new(), MapSet.new()),
         :ok <- prune_missing(target, seen_dids) do
      :ok
    end
  end

  defp fetch_pages(link, target, cursor, observed_at, page, cursors, seen_dids) do
    with true <- page < max_pages(),
         {:ok, %{"followers" => followers} = response} when is_list(followers) <-
           Client.get_followers(link.did, cursor, @page_size),
         {:ok, seen_dids} <- sync_followers(target, followers, observed_at, seen_dids) do
      case response["cursor"] do
        nil ->
          {:ok, seen_dids}

        "" ->
          {:ok, seen_dids}

        next_cursor when is_binary(next_cursor) ->
          if MapSet.member?(cursors, next_cursor) do
            {:error, :repeated_follower_cursor}
          else
            fetch_pages(
              link,
              target,
              next_cursor,
              observed_at,
              page + 1,
              MapSet.put(cursors, next_cursor),
              seen_dids
            )
          end

        _ ->
          {:error, :invalid_follower_cursor}
      end
    else
      false -> {:error, :follower_page_limit}
      error -> error
    end
  end

  defp sync_followers(target, followers, observed_at, seen_dids) do
    Enum.reduce_while(followers, {:ok, seen_dids}, fn profile, {:ok, seen_dids} ->
      case sync_follower(target, profile, observed_at) do
        :ok -> {:cont, {:ok, MapSet.put(seen_dids, profile["did"])}}
        error -> {:halt, error}
      end
    end)
  end

  defp sync_follower(target, %{"did" => did} = profile, observed_at)
       when is_binary(did) do
    existing = Repo.get_by(Subscription, target_user_id: target.id, follower_did: did)

    with {:ok, follower} <- Identities.upsert_profile(profile),
         %Identity{} = identity <- Identities.get_by_did(did),
         {:ok, owns_relationship} <- ensure_relationship(target, follower, existing),
         {:ok, _subscription} <-
           touch_subscription(existing, target, identity, did, owns_relationship, observed_at),
         {:ok, _notification} <-
           BridgeFollowNotification.ensure(:atproto, follower, target, did, observed_at) do
      :ok
    else
      nil -> {:error, :identity_not_found}
      error -> error
    end
  end

  defp sync_follower(_target, _profile, _observed_at), do: {:error, :invalid_follower}

  defp ensure_relationship(target, follower, existing) do
    existing_ownership =
      match?(%Subscription{owns_relationship: true}, existing)

    if User.blocks?(target, follower) do
      if existing_ownership do
        with {:ok, _follower, _target} <- FollowingRelationship.unfollow(follower, target) do
          {:ok, false}
        end
      else
        {:ok, false}
      end
    else
      case FollowingRelationship.get(follower, target) do
        nil ->
          with {:ok, _follower, _target} <- FollowingRelationship.follow(follower, target) do
            {:ok, true}
          end

        %FollowingRelationship{state: :follow_accept} ->
          {:ok, existing_ownership}

        %FollowingRelationship{} ->
          with {:ok, _follower, _target} <-
                 FollowingRelationship.update(follower, target, :follow_accept) do
            {:ok, existing_ownership}
          end
      end
    end
  end

  defp touch_subscription(nil, target, identity, did, owns_relationship, observed_at) do
    %Subscription{}
    |> Subscription.changeset(%{
      target_user_id: target.id,
      follower_identity_id: identity.id,
      follower_did: did,
      owns_relationship: owns_relationship,
      last_seen_at: observed_at
    })
    |> Repo.insert()
  end

  defp touch_subscription(
         %Subscription{} = subscription,
         _target,
         identity,
         _did,
         owns_relationship,
         observed_at
       ) do
    subscription
    |> Subscription.changeset(%{
      follower_identity_id: identity.id,
      owns_relationship: subscription.owns_relationship or owns_relationship,
      last_seen_at: observed_at
    })
    |> Repo.update()
  end

  defp prune_missing(target, seen_dids) do
    Subscription
    |> where([subscription], subscription.target_user_id == ^target.id)
    |> preload(follower_identity: :user)
    |> Repo.all()
    |> Enum.reject(&MapSet.member?(seen_dids, &1.follower_did))
    |> Enum.reduce_while(:ok, fn subscription, :ok ->
      case remove_subscription(subscription, target) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp prune_orphaned_subscriptions do
    Subscription
    |> join(:left, [subscription], link in Link,
      on: link.user_id == subscription.target_user_id and link.managed == true
    )
    |> where([_subscription, link], is_nil(link.id))
    |> limit(^@orphan_cleanup_limit)
    |> preload([subscription], follower_identity: :user, target_user: [])
    |> Repo.all()
    |> Enum.each(fn subscription ->
      _ = remove_subscription(subscription, subscription.target_user)
    end)

    :ok
  end

  defp remove_subscription(
         %Subscription{
           owns_relationship: true,
           follower_identity: %Identity{user: %User{} = follower}
         } = subscription,
         %User{} = target
       ) do
    with {:ok, _follower, _target} <- FollowingRelationship.unfollow(follower, target),
         {:ok, _subscription} <- Repo.delete(subscription) do
      :ok
    end
  end

  defp remove_subscription(%Subscription{} = subscription, _target) do
    case Repo.delete(subscription) do
      {:ok, _subscription} -> :ok
      error -> error
    end
  end

  defp max_pages do
    case Config.get([ATProto, :follower_sync_max_pages], @default_max_pages) do
      pages when is_integer(pages) and pages in 1..100 -> pages
      _ -> @default_max_pages
    end
  end
end

# end of workers/atproto_follower_sync_worker.ex
