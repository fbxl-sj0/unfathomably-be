# Project: Unfathomably ActivityPub processing
# File: side_effects.ex
# Purpose: Apply local effects of validated, persisted activities.
# Responsibilities: Update relationships, objects, counters and delivery events.
# Signature verification and remote transport do not belong in this module.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.SideEffects do
  @moduledoc """
  This module looks at an inserted object and executes the side effects that it
  implies. For example, a `Like` activity will increase the like count on the
  liked object, a `Follow` activity will add the user to the follower
  collection, and so on.
  """
  import Ecto.Query, only: [from: 2]

  alias Pleroma.Activity
  alias Pleroma.Chat
  alias Pleroma.Chat.MessageReference
  alias Pleroma.FeatureAuthorization
  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.QuoteAuthorization
  alias Pleroma.RemoteObjectFetchRequests
  alias Pleroma.Repo
  alias Pleroma.Search
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ActorExtensions
  alias Pleroma.Web.ActivityPub.AggregateFeedMembership
  alias Pleroma.Web.ActivityPub.AppendableCollection
  alias Pleroma.Web.ActivityPub.BookCatalogueStream
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.ForgeFedOffer
  alias Pleroma.Web.ActivityPub.NativeModelActor
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.ReadingCollectionMembership
  alias Pleroma.Web.ActivityPub.RemoteLikeState
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.Federator
  alias Pleroma.Web.Push
  alias Pleroma.Web.RichMedia.Card
  alias Pleroma.Web.Streamer
  alias Pleroma.Workers.ActorOutboxBackfillWorker
  alias Pleroma.Workers.EventReminderWorker
  alias Pleroma.Workers.PollWorker
  alias Pleroma.Workers.RemoteRepliesFetcherWorker

  require Pleroma.Constants
  require Logger

  defp cache_provider, do: Pleroma.Config.get([:cachex, :provider], Cachex)
  @logger Pleroma.Config.get([:side_effects, :logger], Logger)

  @behaviour Pleroma.Web.ActivityPub.SideEffects.Handling

  defp ap_streamer, do: Pleroma.Config.get([:side_effects, :ap_streamer], ActivityPub)

  defp apply_accept_response(
         %Activity{data: %{"type" => "QuoteRequest"}} = activity,
         actor,
         response
       ) do
    {:quote_response,
     QuoteAuthorization.accept_from_activity(activity, actor, response.data["result"])}
  end

  defp apply_accept_response(activity, actor, response) do
    case activity.data["type"] do
      "FeatureRequest" ->
        :ok

      "Offer" ->
        case ForgeFedOffer.accept(activity, actor, response.data["result"]) do
          {:error, reason} ->
            @logger.error("Could not apply ForgeFed Offer accept: #{inspect(reason)}")

          _result ->
            :ok
        end

      _ ->
        handle_accepted(activity, actor)

        if activity.data["type"] === "Join" do
          Notification.create_notifications(response)
        end
    end
  end

  defp apply_reject_response(%Activity{data: %{"type" => "QuoteRequest"}} = activity, actor) do
    {:quote_response, QuoteAuthorization.reject_from_activity(activity, actor)}
  end

  defp apply_reject_response(activity, actor) do
    case activity.data["type"] do
      "FeatureRequest" ->
        :ok

      "Offer" ->
        case ForgeFedOffer.reject(activity, actor) do
          {:error, reason} ->
            @logger.error("Could not apply ForgeFed Offer reject: #{inspect(reason)}")

          _result ->
            :ok
        end

      _type ->
        handle_rejected(activity, actor)
    end
  end

  @impl true
  def handle(object, meta \\ [])

  # Task this handles
  # - Follows
  # - Sends a notification
  @impl true
  def handle(
        %{data: %{"actor" => actor, "type" => "Accept", "object" => activity_id}} = object,
        meta
      ) do
    result =
      with %Activity{} = activity <-
             Activity.get_by_ap_id(activity_id) do
        apply_accept_response(activity, actor, object)
      end

    # Consent errors must reach the inbox transaction rather than acknowledge
    # an Accept whose verification job was never durably stored.
    case result do
      {:quote_response, {:error, reason}} -> {:error, reason}
      _ -> {:ok, object, meta}
    end
  end

  # Task this handles
  # - Rejects all existing follow activities for this person
  # - Updates the follow state
  # - Dismisses notification
  @impl true
  def handle(
        %{
          data: %{
            "actor" => actor,
            "type" => "Reject",
            "object" => activity_id
          }
        } = object,
        meta
      ) do
    result =
      with %Activity{} = activity <-
             Activity.get_by_ap_id(activity_id) do
        apply_reject_response(activity, actor)
      end

    case result do
      {:quote_response, {:error, reason}} -> {:error, reason}
      _ -> {:ok, object, meta}
    end
  end

  @impl true
  def handle(%{data: %{"type" => "QuoteRequest"}} = object, meta) do
    case QuoteAuthorization.handle_request(object) do
      {:ok, _quote_object} -> {:ok, object, meta}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def handle(%{data: %{"type" => "FeatureRequest"}} = object, meta) do
    case FeatureAuthorization.handle_request(object) do
      {:ok, _result} -> {:ok, object, meta}
      {:error, reason} -> {:error, reason}
    end
  end

  # Tasks this handle
  # - Follows if possible
  # - Sends a notification
  # - Generates accept or reject if appropriate
  @impl true
  def handle(
        %{
          data: %{
            "id" => follow_id,
            "type" => "Follow",
            "object" => followed_user,
            "actor" => following_user
          }
        } = object,
        meta
      ) do
    response_result =
      with %User{} = follower <- User.get_cached_by_ap_id(following_user),
           %User{} = followed <- User.get_cached_by_ap_id(followed_user),
           {_, {:ok, _, _}, _, _} <-
             {:following, follow_with_group_membership(follower, followed), follower, followed} do
        if followed.local && !followed.is_locked do
          ensure_accept_or_reject(follow_response_actor(followed), object, "Accept")
        else
          :ok
        end
      else
        {:following, {:error, _}, _follower, %User{} = followed} ->
          ensure_accept_or_reject(follow_response_actor(followed), object, "Reject")

        _ ->
          :ok
      end

    case response_result do
      :ok -> finish_follow_side_effects(object, follow_id, meta)
      {:ok, %Activity{}} -> finish_follow_side_effects(object, follow_id, meta)
      {:error, _reason} = error -> error
      result -> {:error, {:invalid_follow_response_result, result}}
    end
  end

  # Tasks this handles:
  # - Unfollow and block
  @impl true
  def handle(
        %{data: %{"type" => "Block", "object" => blocked_user, "actor" => blocking_user}} =
          object,
        meta
      ) do
    if scoped_block?(object) do
      {:ok, object, meta}
    else
      with %User{} = blocker <- User.get_cached_by_ap_id(blocking_user),
           %User{} = blocked <- User.get_cached_by_ap_id(blocked_user),
           {:ok, _} <- User.block(blocker, blocked) do
        {:ok, object, meta}
      else
        nil -> {:error, :block_user_not_found}
        {:error, _} = error -> error
      end
    end
  end

  # Tasks this handles:
  # - Update the user
  # - Update a non-user object (Note, Question, etc.)
  #
  # For a local user, we also get a changeset with the full information, so we
  # can update non-federating, non-activitypub settings as well.
  @impl true
  def handle(%{data: %{"type" => "Update", "object" => updated_object}} = object, meta) do
    updated_object_id = updated_object["id"]

    with {_, true} <- {:has_id, is_binary(updated_object_id)} do
      if Pleroma.Web.ActivityPub.ActorProfile.profile?(updated_object) do
        # Keep the identity check at the mutation boundary as well. Internal
        # callers must not bypass it by providing a prepared user changeset.
        if Pleroma.Web.ActivityPub.ActorProfile.owned_by?(updated_object, object.data["actor"]) do
          handle_update_user(object, meta)
        else
          {:error, :invalid_actor_profile_update}
        end
      else
        handle_update_object(object, meta)
      end
    else
      _ ->
        {:ok, object, meta}
    end
  end

  # Tasks this handles:
  # - Add like to object
  # - Set up notification
  @impl true
  def handle(%{data: %{"type" => "Like"}} = object, meta) do
    if activity_already_undone?(object) and RemoteLikeState.lookup(object) != :liked do
      delete_object(object)
    else
      liked_object = object.data["object"] |> object_ap_id() |> Object.get_by_ap_id()

      if liked_object do
        Utils.add_like_to_object(object, liked_object)
        Notification.create_notifications(object)
      end
    end

    {:ok, object, meta}
  end

  # Tasks this handles
  # - Actually create object
  # - Rollback if we couldn't create it
  # - Increase the user note count
  # - Increase the reply count
  # - Increase replies count
  # - Set up ActivityExpiration
  # - Set up notifications
  # - Index incoming posts for search (if needed)
  @impl true
  def handle(%{data: %{"type" => "Create"}} = activity, meta) do
    # Inner object pipelines remove private caller metadata on return. Keep
    # only the enclosing creation owner until its companion is prepared;
    # the preparer still requires an active local owner and matching actor.
    creation_owner = Keyword.take(meta, [:native_creation_owner])

    with {:ok, object, meta} <- handle_object_creation(meta[:object_data], activity, meta),
         {:ok, object, meta} <-
           NativeModelActor.prepare_for_creation(
             activity,
             object,
             Keyword.merge(meta, creation_owner)
           ) do
      _ =
        AppendableCollection.maybe_enqueue_confirmation(activity, object)

      if CustomObject.timeline_object?(object.data) do
        handle_timeline_object_creation(activity, object, meta)
      else
        {:ok, activity, BookCatalogueStream.queue(meta, object)}
      end
    else
      e -> Repo.rollback(e)
    end
  end

  @impl true
  def handle(
        %{data: %{"type" => "Delete", "object" => %{"type" => "QuoteAuthorization"} = auth}} =
          object,
        meta
      ) do
    complete_quote_revocation(object, meta, auth)
  end

  # Tasks this handles:
  # - Add announce to object
  # - Set up notification
  # - Stream out the announce
  @impl true
  def handle(%{data: %{"type" => "Announce"}} = activity, meta) do
    announced_object = activity.data["object"] |> object_ap_id() |> Object.get_by_ap_id()
    user = User.get_cached_by_ap_id(activity.data["actor"])
    prior_group_announce? = prior_group_announcement?(activity, announced_object, user)
    apply_announcement_counters(activity, announced_object, user)
    stream_announcement(activity, announced_object, user, prior_group_announce?)
    {:ok, activity, meta}
  end

  @impl true
  def handle(%{data: %{"type" => "Undo", "object" => undone_object}} = object, meta) do
    case Keyword.fetch(meta, :embedded_block_undo) do
      {:ok, binding} ->
        undo_uncached_user_block(object, meta, binding)

      :error ->
        with undone_object_id when is_binary(undone_object_id) <- object_ap_id(undone_object),
             %Activity{} = undone_object <- Activity.get_by_ap_id(undone_object_id),
             :ok <- handle_undoing_generation(undone_object, object) do
          {:ok, object, meta}
        else
          _ -> {:ok, object, meta}
        end
    end
  end

  # Tasks this handles:
  # - Add reaction to object
  # - Set up notification
  @impl true
  def handle(%{data: %{"type" => "EmojiReact"}} = object, meta) do
    reacted_object = object.data["object"] |> object_ap_id() |> Object.get_by_ap_id()

    case reacted_object do
      %Object{} ->
        with {:ok, _reacted_object} <-
               Utils.add_emoji_reaction_to_object(object, reacted_object) do
          Notification.create_notifications(object)
          {:ok, object, meta}
        end

      _ ->
        {:ok, object, meta}
    end
  end

  # Tasks this handles:
  # - Delete and unpins the create activity
  # - Replace object with Tombstone
  # - Reduce the user note count
  # - Reduce the reply count
  # - Stream out the activity
  # - Removes posts from search index (if needed)
  @impl true
  def handle(
        %{
          data: %{
            "type" => "Delete",
            "object" => %{"id" => deleted_ap_id, "type" => "Tombstone"}
          }
        } = object,
        meta
      ) do
    Activity.delete_all_by_object_ap_id(deleted_ap_id)
    maybe_stream_tombstone_delete(object)
    {:ok, object, meta}
  end

  @impl true
  def handle(%{data: %{"type" => "Delete", "object" => deleted_object}} = object, meta) do
    if document = Keyword.get(meta, :quote_revocation_document) do
      complete_quote_revocation(object, meta, document)
    else
      deleted_object =
        fresh_deleted_object(deleted_object) ||
          User.get_cached_by_ap_id(deleted_object)

      result =
        case deleted_object do
          %Object{data: %{"type" => "Tombstone"}} ->
            Activity.delete_all_by_object_ap_id(deleted_object.data["id"])
            :ok

          %Object{} ->
            if CustomObject.direct_resource?(deleted_object.data) do
              delete_custom_resource(deleted_object, object)
            else
              delete_timeline_object(deleted_object, object)
            end

          %User{} ->
            with :ok <- delete_native_resource_statuses(deleted_object, object),
                 {:ok, _} <- User.delete(deleted_object) do
              :ok
            end

          nil ->
            handle_missing_delete_target(meta)
        end

      if result == :ok do
        # Only remove from index when deleting actual objects, not users or anything else
        with %Pleroma.Object{} <- deleted_object do
          Search.remove_from_index(deleted_object)
        end

        {:ok, object, BookCatalogueStream.queue(meta, deleted_object)}
      else
        {:error, result}
      end
    end
  end

  # Tasks this handles:
  # - adds pin to user
  # - removes expiration job for pinned activity, if was set for expiration
  @impl true
  def handle(%{data: %{"type" => "Add"} = data} = object, meta) do
    with {:ok, result} <- add_collection_object(data) do
      # if pinned activity was scheduled for deletion, we remove job
      maybe_cancel_pinned_expiration(result, meta)

      {:ok, object, meta}
    else
      {:ignore, reason} ->
        ignored_mutation_result(reason, object, meta)

      {:error, %Ecto.Changeset{} = changeset} ->
        if changeset.errors[:pinned_objects] do
          {:error, :pinned_statuses_limit_reached}
        else
          changeset.errors
        end

      error ->
        error
    end
  end

  # Tasks this handles:
  # - removes pin from user
  # - removes corresponding Add activity
  # - if activity had expiration, recreates activity expiration job
  @impl true
  def handle(%{data: %{"type" => "Remove"} = data} = object, meta) do
    with {:ok, result} <- remove_collection_object(data) do
      maybe_remove_pinned_add(result, data)
      maybe_restore_pinned_expiration(result, meta)

      {:ok, object, meta}
    else
      {:ignore, reason} -> ignored_mutation_result(reason, object, meta)
      error -> error
    end
  end

  @impl true
  def handle(%{data: %{"type" => "Lock"} = data} = object, meta) do
    case set_comments_enabled(data, false) do
      :ok -> {:ok, object, meta}
      {:ignore, reason} -> ignored_mutation_result(reason, object, meta)
      error -> error
    end
  end

  # Tasks this handles:
  # - accepts join if event is local and public
  @impl true
  def handle(%{data: %{"type" => "Join"}} = object, meta) do
    case User.get_cached_by_ap_id(object.data["object"]) do
      %User{} = group ->
        handle_local_group_join(object, group)

      _ ->
        handle_event_join(object)
    end

    Notification.create_notifications(object)

    {:ok, object, meta}
  end

  @impl true
  def handle(%{actor: actor_id, data: %{"type" => "Leave", "object" => event_id}} = object, meta) do
    with undone_object <- Utils.get_existing_join(actor_id, event_id),
         :ok <- handle_undoing(undone_object) do
      maybe_update_leave_count(Object.get_by_ap_id(event_id))

      {:ok, object, meta}
    end
  end

  # Nothing to do
  @impl true
  def handle(object, meta) do
    {:ok, object, meta}
  end

  # A remote compatibility acknowledgement is not a local permission grant.
  # Mark denied C2S mutations distinctly so Pipeline rolls back their envelope
  # before any post-commit streaming, protocol export, or inbox delivery.
  defp ignored_mutation_result(reason, object, meta) do
    if meta[:local] == true and
         reason in [
           :unauthorized_group_collection_actor,
           :unauthorized_lock_actor,
           :unsupported_collection
         ] do
      {:error, {:client_mutation_denied, reason}}
    else
      {:ok, object, meta}
    end
  end

  defp prior_group_announcement?(activity, target, user) do
    case {user, target, Map.get(activity, :id)} do
      {%User{actor_type: "Group", local: false, ap_id: actor}, %Object{} = target, id}
      when is_binary(id) ->
        not is_nil(Utils.get_existing_announce(actor, target, id))

      _ ->
        false
    end
  end

  defp apply_announcement_counters(_activity, nil, _user), do: nil

  defp apply_announcement_counters(activity, target, user) do
    if group_actor?(user) do
      ensure_announce_counters(reconcile_group_announcement(activity, target, user))
    else
      Utils.add_announce_to_object(activity, target)
    end
  end

  defp reconcile_group_announcement(activity, target, user) do
    case Utils.reconcile_remote_group_announce(activity, target, user) do
      {:ok, reconciled} ->
        reconciled

      {:error, reason} ->
        Logger.warning(
          "Could not reconcile late group Announce #{activity.data["id"]}: #{inspect(reason)}"
        )

        target
    end
  end

  defp stream_announcement(_activity, nil, _user, _prior), do: :ok

  defp stream_announcement(activity, _target, user, prior) do
    cond do
      group_actor?(user) ->
        unless prior, do: ap_streamer().stream_out(activity)

      User.is_internal_user?(user) ->
        :ok

      true ->
        Notification.create_notifications(activity)
        ap_streamer().stream_out(activity)
    end
  end

  defp maybe_update_leave_count(%Object{} = event) do
    if Object.local?(event) and event.data["joinMode"] != "free" do
      Utils.update_participation_request_count_in_object(event)
    end
  end

  defp maybe_update_leave_count(_event), do: :ok

  defp handle_local_group_join(object, group) do
    with true <- GroupMembership.local_group?(group),
         %User{} = account <- User.get_cached_by_ap_id(object.data["actor"]),
         :ok <- GroupMembership.validate_federated_follow(group, account),
         {:ok, _account, _group} <- User.follow(account, group, :follow_pending),
         {:ok, _membership} <-
           GroupMembership.sync_federated_follow(group, account, "pending") do
      if group.is_locked do
        :ok
      else
        accept_local_group_join(object, group, account)
      end
    else
      _ -> :ok
    end
  end

  defp accept_local_group_join(object, group, account) do
    with {:ok, object} <- Utils.update_join_state(object, "accept"),
         {:ok, _account, _group} <-
           FollowingRelationship.update(account, group, :follow_accept),
         {:ok, _membership} <-
           GroupMembership.sync_federated_follow(group, account, "active"),
         {:ok, accept_data, _} <- Builder.accept(group, object),
         {:ok, _activity, _} <- Pipeline.common_pipeline(accept_data, local: true) do
      :ok
    end
  end

  defp finish_follow_side_effects(object, follow_id, meta) do
    with {:ok, notifications} <- Notification.create_notifications(object, do_send: false),
         %Activity{} = updated_object <- Activity.get_by_ap_id(follow_id) do
      {:ok, updated_object, add_notifications(meta, notifications)}
    else
      nil -> {:error, :follow_activity_not_found}
      {:error, _reason} = error -> error
      result -> {:error, {:invalid_follow_notification_result, result}}
    end
  end

  defp ensure_accept_or_reject(responder, source_activity, type) do
    with {:ok, response_data, _meta} <-
           Builder.accept_or_reject(responder, source_activity, type) do
      case Activity.get_by_ap_id(response_data["id"]) do
        %Activity{} = response_activity ->
          recover_stored_response(response_activity, response_data)

        nil ->
          insert_or_recover_response(response_data)
      end
    end
  end

  # Funkwhale models a Library as a collection owned by an actor. Follow
  # responses therefore come from attributedTo so stock peers can authenticate
  # the signer through their ordinary Person/Application actor path.
  defp follow_response_actor(
         %User{
           actor_type: "Library",
           attributed_to_address: owner_ap_id
         } = library
       )
       when is_binary(owner_ap_id) do
    User.get_cached_by_ap_id(owner_ap_id) || library
  end

  defp follow_response_actor(%User{} = user), do: user

  defp insert_or_recover_response(response_data) do
    case Pipeline.common_pipeline(response_data, local: true) do
      {:ok, %Activity{} = response_activity, _meta} ->
        {:ok, response_activity}

      error ->
        case Activity.get_by_ap_id(response_data["id"]) do
          %Activity{} = response_activity ->
            recover_stored_response(response_activity, response_data)

          nil ->
            error
        end
    end
  end

  defp recover_stored_response(%Activity{} = response_activity, response_data) do
    if response_matches?(response_activity, response_data) do
      case Federator.publish(response_activity) do
        :ok -> {:ok, response_activity}
        {:ok, _job} -> {:ok, response_activity}
        {:error, reason} -> {:error, {:follow_response_enqueue_failed, reason}}
        result -> {:error, {:invalid_follow_response_enqueue_result, result}}
      end
    else
      {:error, :follow_response_id_collision}
    end
  end

  defp response_matches?(%Activity{data: stored}, expected) do
    Enum.all?(["id", "type", "actor", "object"], fn key ->
      stored[key] == expected[key]
    end)
  end

  defp handle_event_join(object) do
    case Object.get_by_ap_id(object.data["object"]) do
      %Object{} = joined_event ->
        if Object.local?(joined_event) and
             (joined_event.data["joinMode"] == "free" or
                object.data["actor"] == joined_event.data["actor"]) do
          {:ok, accept_data, _} = Builder.accept(joined_event, object)
          {:ok, _activity, _} = Pipeline.common_pipeline(accept_data, local: true)
        end

        if Object.local?(joined_event) and joined_event.data["joinMode"] != "free" and
             object.data["actor"] != joined_event.data["actor"] do
          Utils.update_participation_request_count_in_object(joined_event)
        end

      _ ->
        :ok
    end
  end

  defp follow_with_group_membership(%User{} = follower, %User{} = followed) do
    with :ok <- reject_follow_to_moved_account(followed),
         :ok <- GroupMembership.validate_federated_follow(followed, follower),
         {:ok, follower, followed} <- User.follow(follower, followed, :follow_pending),
         {:ok, _membership} <-
           GroupMembership.sync_federated_follow(followed, follower, "pending") do
      {:ok, follower, followed}
    else
      error ->
        # Do not leave a generic relationship behind when local group policy or
        # membership persistence rejects the corresponding group membership.
        FollowingRelationship.unfollow(follower, followed)
        error
    end
  end

  defp reject_follow_to_moved_account(%User{local: true} = followed) do
    if Pleroma.Web.ActivityPub.ActivityPub.latest_move(followed) do
      {:error, :account_moved}
    else
      :ok
    end
  end

  defp reject_follow_to_moved_account(%User{}), do: :ok

  # Custom resources and process objects do not participate in status counts,
  # pins, or conversations. Their authority can be expressed through owner or
  # attributedTo without an actor field. When the API exposed one as a status,
  # however, its trusted status ID must still leave connected clients.
  defp complete_quote_revocation(activity, meta, document) do
    with {:ok, quote} <- QuoteAuthorization.revoke_from_document(document),
         :ok <-
           Pleroma.Web.ActivityPub.Forwarder.maybe_forward_quote_revocation(
             Keyword.get(meta, :quote_revocation_wire, activity.data),
             activity,
             quote
           ) do
      {:ok, activity, meta}
    else
      {:error, {:forward_enqueue_failed, _} = reason} -> Repo.rollback(reason)
      {:error, {:invalid_forward_enqueue_result, _} = reason} -> Repo.rollback(reason)
      {:error, reason} -> {:error, reason}
    end
  end

  defp fresh_deleted_object(target) do
    # The pipeline serializes mutations, but another HA node can still have a
    # pre-Delete cache entry. Re-read after acquiring the pipeline's object lock
    # so the winning Delete cannot decrement counters a second time.
    cached = Object.normalize(target, fetch: false)
    id = if cached, do: cached.data["id"], else: target

    case is_binary(id) && Object.get_by_ap_id(id) do
      %Object{data: %{"type" => "Tombstone"}} = tombstone ->
        Object.set_cache(tombstone)
        tombstone

      %Object{} = object ->
        object

      _ ->
        nil
    end
  end

  defp delete_custom_resource(deleted_object, delete_activity) do
    case Object.delete(deleted_object) do
      {:ok, _tombstone, _activity} ->
        maybe_stream_tombstone_delete(delete_activity)
        :ok

      _error ->
        @logger.error("The custom resource could not be deleted: #{inspect(deleted_object)}")
        {:error, delete_activity}
    end
  end

  defp delete_timeline_object(deleted_object, delete_activity) do
    # Object.delete/1 removes the original Announce rows. Undo group relays
    # while those rows still exist; nested pipelines share this transaction,
    # so a failed deletion rolls back the group activities as well.
    with {_, actor} when is_binary(actor) <- {:actor, timeline_object_actor(deleted_object.data)},
         {_, %User{} = user} <- {:user, User.get_cached_by_ap_id(actor)},
         {:groups, :ok} <- {:groups, Utils.maybe_handle_group_deletes(delete_activity)},
         {_, {:ok, _tombstone, _activity}} <- {:object, Object.delete(deleted_object)} do
      User.remove_pinned_object_id(user, deleted_object.data["id"])

      {:ok, user} = ActivityPub.decrease_note_count_if_public(user, deleted_object)

      in_reply_to = deleted_object.data["inReplyTo"]

      if in_reply_to do
        Object.decrease_replies_count(in_reply_to)
      end

      decrease_deleted_quote_count(deleted_object.data)

      MessageReference.delete_for_object(deleted_object)

      ap_streamer().stream_out(delete_activity)
      ap_streamer().stream_out_participations(deleted_object, user)
      :ok
    else
      {:groups, {:error, _reason} = error} ->
        error

      {:groups, result} ->
        {:error, {:invalid_group_delete_result, result}}

      {:actor, _} ->
        @logger.error("The object doesn't have an actor: #{inspect(deleted_object)}")
        :no_object_actor

      {:user, _} ->
        @logger.error(
          "The object's actor could not be resolved to a user: #{inspect(deleted_object)}"
        )

        :no_object_user

      {:object, _} ->
        @logger.error("The object could not be deleted: #{inspect(deleted_object)}")
        {:error, delete_activity}
    end
  end

  # && returns its right-hand operand. Bind the URI separately from the
  # visibility decision so the counter receives the post ID, never true.
  defp decrease_deleted_quote_count(%{"quoteUrl" => quote_url} = data)
       when is_binary(quote_url) do
    if QuoteAuthorization.visible_state?(data), do: Object.decrease_quotes_count(quote_url)
  end

  defp decrease_deleted_quote_count(_data), do: :ok

  # Manyfold publishes a 3D model as an actor and mirrors it as a status Note
  # authored by the model's Creator. A valid model actor Delete therefore also
  # owns cleanup of Notes bound to the cached canonical model URL. Exact URL
  # matching and same-origin checks prevent an actor from deleting unrelated
  # compatibility statuses.
  defp delete_native_resource_statuses(
         %User{local: false, ap_id: ap_id, uri: uri, actor_extensions: extensions},
         delete_activity
       )
       when is_binary(uri) do
    with "3DModel" <- ActorExtensions.concrete_type(extensions),
         true <- same_origin?(ap_id, uri) do
      query =
        from(object in Object,
          where: fragment("?->>'type' = 'Note'", object.data),
          where: fragment("?->>'context' = ?", object.data, ^uri),
          where: fragment("?->>'url' = ?", object.data, ^uri)
        )

      query
      |> Repo.all()
      |> Enum.filter(fn %Object{data: data} ->
        same_origin?(ap_id, data["id"]) and
          same_origin?(ap_id, timeline_object_actor(data))
      end)
      |> Enum.reduce_while(:ok, fn compatibility_object, :ok ->
        delete_compatibility_status(compatibility_object, delete_activity)
      end)
    else
      _other -> :ok
    end
  end

  defp delete_native_resource_statuses(_user, _delete_activity), do: :ok

  defp delete_compatibility_status(object, activity) do
    case delete_timeline_object(object, activity) do
      :ok -> {:cont, :ok}
      error -> {:halt, error}
    end
  end

  defp timeline_object_actor(%{} = object) do
    object["actor"] || List.first(CustomObject.authorities(object))
  end

  defp handle_timeline_object_creation(activity, object, meta) do
    # Reuse the object created by this pipeline instead of resolving it again
    # in notification, RichMedia, and search side effects.
    activity = Map.put(activity, :object, object)

    with %User{} = user <- User.get_cached_by_ap_id(activity.data["actor"]) do
      surface_as_new? = surface_fetched_activity_as_new?(activity, object, meta)
      notifications = creation_notifications(activity, surface_as_new?)
      {:ok, _user} = ActivityPub.increase_note_count_if_public(user, object)
      {:ok, _user} = ActivityPub.update_last_status_at_if_public(user, object)
      increase_created_reply_count(object.data)
      {object, quote_counted?} = create_quote_bookkeeping(activity, object)
      queue_creation_backfills(activity, object, quote_counted?, meta)
      Card.get_by_activity(activity)
      Search.add_to_index(activity)
      Utils.maybe_handle_group_posts(activity)
      meta = add_notifications(meta, notifications)
      meta = defer_creation_stream(meta, activity, object, surface_as_new?)
      {:ok, activity, meta}
    else
      error -> Repo.rollback(error)
    end
  end

  defp creation_notifications(activity, true) do
    {:ok, notifications} = Notification.create_notifications(activity, do_send: false)
    notifications
  end

  defp creation_notifications(_activity, false), do: []

  defp increase_created_reply_count(%{"type" => "Answer"}), do: :ok

  defp increase_created_reply_count(%{"inReplyTo" => in_reply_to}) when is_binary(in_reply_to),
    do: Object.increase_replies_count(in_reply_to)

  defp increase_created_reply_count(_data), do: :ok

  defp create_quote_bookkeeping(activity, object) do
    {object, counted?} =
      case QuoteAuthorization.register(object, activity.local) do
        {:ok, object, counted?} -> {object, counted?}
        _ -> {object, false}
      end

    if counted?, do: Object.increase_quotes_count(object.data["quoteUrl"])
    if activity.local, do: QuoteAuthorization.maybe_request(object, true)
    {object, counted?}
  end

  defp queue_creation_backfills(activity, object, counted?, meta) do
    reply_depth = (meta[:depth] || 0) + 1

    # Plan quote and replies together. Their locks must not follow wire order
    # when overlapping incoming activities acquire the same object locks.
    case RemoteObjectFetchRequests.enqueue(object, counted?, reply_depth) do
      {:ok, _jobs} -> :ok
      {:error, _reason} = error -> Repo.rollback(error)
    end

    queue_remote_creation_backfills(activity, object, reply_depth, meta)
  end

  defp queue_remote_creation_backfills(%{local: false}, object, reply_depth, meta) do
    RemoteRepliesFetcherWorker.enqueue_for_object(object, reply_depth)
    RemoteRepliesFetcherWorker.enqueue_for_reply_ancestors(object, meta[:depth] || 1)
  end

  defp queue_remote_creation_backfills(_activity, _object, _reply_depth, _meta), do: :ok

  defp defer_creation_stream(meta, activity, object, surface_as_new?) do
    # ChatMessages stream through their own object-creation path. Other objects
    # retain a loaded snapshot and stream only after the transaction commits.
    if surface_as_new? and object.data["type"] != "ChatMessage" do
      add_activitypub_streamable(meta, Map.put(activity, :object, object))
    else
      meta
    end
  end

  # A fetched thread ancestor or search result still belongs in storage,
  # search, counters, and group association. It should not look like a new
  # delivery to websocket clients or notification recipients months later.
  # GoToSocial uses a 25-hour window here, leaving room for ordinary delivery
  # delays and timezone/calendar boundaries without resurfacing old history.
  @remote_backfill_surface_window_seconds 25 * 60 * 60
  defp surface_fetched_activity_as_new?(%Activity{local: false} = activity, object, meta) do
    if Keyword.has_key?(meta, :fetched_from) do
      publication = object.data["published"] || activity.data["published"]
      recent_publication?(publication)
    else
      true
    end
  end

  defp surface_fetched_activity_as_new?(_activity, _object, _meta), do: true

  defp recent_publication?(publication) when is_binary(publication) do
    with {:ok, normalized} <-
           Pleroma.EctoType.ActivityPub.ObjectValidators.DateTime.cast(publication),
         {:ok, published_at, _offset} <- DateTime.from_iso8601(normalized) do
      DateTime.diff(DateTime.utc_now(), published_at, :second) <=
        @remote_backfill_surface_window_seconds
    else
      _invalid_or_missing_timestamp -> true
    end
  end

  defp recent_publication?(_publication), do: true

  defp ensure_announce_counters(%Object{data: data} = object) do
    announcements =
      case data["announcements"] do
        announcements when is_list(announcements) -> announcements
        _ -> []
      end

    count = length(announcements)

    if data["announcement_count"] == count do
      {:ok, object}
    else
      Utils.update_element_in_object("announcement", announcements, object, count)
    end
  end

  defp handle_missing_delete_target(meta) do
    case Keyword.get(meta, :delete_target) do
      %{state: :remote_tombstone} ->
        :ok

      %{state: :pruned_object_with_create, create_activity: %Activity{} = create_activity} ->
        with {:ok, _activity} <- Repo.delete(create_activity) do
          :ok
        end

      _ ->
        :missing_delete_target
    end
  end

  defp add_collection_object(data), do: change_collection_object(data, "Add")
  defp remove_collection_object(data), do: change_collection_object(data, "Remove")

  defp change_collection_object(data, operation) do
    with %User{} = actor <- User.get_cached_by_ap_id(data["actor"]) do
      case collection_handler(data, actor) do
        nil -> change_group_collection(data, operation, actor)
        handler -> apply_collection_change(handler, data, operation, actor)
      end
    else
      nil -> {:error, :user_not_found}
    end
  end

  defp collection_handler(data, actor) do
    # Collection kinds can overlap. Keep the existing specificity order and
    # never try another handler after the first owner reports a write failure.
    handlers = [
      {AggregateFeedMembership, :aggregate_feed},
      {AppendableCollection, :appendable_collection},
      {ReadingCollectionMembership, :reading}
    ]

    Enum.find(handlers, fn {module, _kind} ->
      module.authorized?(data["target"], actor, data["object"])
    end)
  end

  defp apply_collection_change({module, kind}, data, operation, actor) do
    case module.apply_change(operation, data["target"], actor, data["object"]) do
      {:ok, membership} -> {:ok, {kind, membership}}
      result -> result
    end
  end

  defp change_group_collection(data, operation, actor) do
    with {kind, %User{} = group} when kind in [:featured, :moderators] <-
           collection_target(data["target"], actor),
         true <- collection_actor_allowed?(actor, group) do
      apply_group_collection_change(kind, operation, group, actor, data["object"])
    else
      false -> {:ignore, :unauthorized_group_collection_actor}
      :unsupported -> {:ignore, :unsupported_collection}
    end
  end

  defp apply_group_collection_change(:featured, "Add", group, _actor, object),
    do: add_pinned_object(group, collection_object_id(object))

  defp apply_group_collection_change(:featured, "Remove", group, _actor, object),
    do: User.remove_pinned_object_id(group, collection_object_id(object))

  defp apply_group_collection_change(:moderators, "Add", group, actor, object),
    do: add_group_moderator(group, actor, object)

  defp apply_group_collection_change(:moderators, "Remove", group, actor, object),
    do: remove_group_moderator(group, actor, object)

  defp maybe_cancel_pinned_expiration(%User{}, meta) do
    if expiration = Pleroma.Workers.PurgeExpiredActivity.get_expiration(meta[:activity_id]) do
      Oban.cancel_job(expiration.id)
    end
  end

  defp maybe_cancel_pinned_expiration(_result, _meta), do: :ok

  defp maybe_remove_pinned_add(%User{} = user, data) do
    data["object"]
    |> Activity.add_by_params_query(user.ap_id, user.featured_address)
    |> Repo.delete_all()
  end

  defp maybe_remove_pinned_add(_result, _data), do: :ok

  defp maybe_restore_pinned_expiration(%User{}, meta) when is_list(meta) or is_map(meta) do
    case meta[:expires_at] do
      nil ->
        :ok

      expires_at ->
        # MRF.ActivityExpirationPolicy used UTC timestamps for expires_at in
        # the original implementation.
        {:ok, expires_at} =
          Pleroma.EctoType.ActivityPub.ObjectValidators.DateTime.cast(expires_at)

        Pleroma.Workers.PurgeExpiredActivity.enqueue(%{
          activity_id: meta[:activity_id],
          expires_at: expires_at
        })
    end
  end

  defp maybe_restore_pinned_expiration(_result, _meta), do: :ok

  defp add_pinned_object(%User{local: false, id: user_id}, object_id) do
    # Remote actors are allowed to publish collections larger than this
    # instance's local authoring limit. Check the committed collection under a
    # row lock before calling User.add_pinned_object_id/2: that helper opens a
    # nested transaction, and a predictable limit error there would otherwise
    # mark the surrounding ActivityPub pipeline transaction as rollback-only.
    current_user =
      Repo.one(from(user in User, where: user.id == ^user_id, lock: "FOR UPDATE"))

    case current_user do
      %User{} = user -> maybe_add_remote_pinned_object(user, object_id)
      nil -> {:ignore, :missing_collection_actor}
    end
  end

  defp add_pinned_object(%User{id: user_id}, object_id) do
    # The user helper opens a nested transaction. Reject a predictable local
    # limit failure before entering it so the outer ActivityPub transaction is
    # not marked rollback-only and the caller receives the useful limit error.
    current_user =
      Repo.one(from(user in User, where: user.id == ^user_id, lock: "FOR UPDATE"))

    case current_user do
      %User{} = user -> maybe_add_local_pinned_object(user, object_id)
      nil -> {:error, :user_not_found}
    end
  end

  defp maybe_add_local_pinned_object(%User{} = user, object_id) do
    pinned_objects = if is_map(user.pinned_objects), do: user.pinned_objects, else: %{}
    maximum = Pleroma.Config.get([:instance, :max_pinned_statuses], 0)

    cond do
      Map.has_key?(pinned_objects, object_id) ->
        {:ok, user}

      not is_integer(maximum) or maximum <= map_size(pinned_objects) ->
        {:error, :pinned_statuses_limit_reached}

      true ->
        User.add_pinned_object_id(user, object_id)
    end
  end

  defp maybe_add_remote_pinned_object(%User{} = user, object_id) do
    pinned_objects = if is_map(user.pinned_objects), do: user.pinned_objects, else: %{}
    maximum = Pleroma.Config.get([:instance, :max_pinned_statuses], 0)

    cond do
      Map.has_key?(pinned_objects, object_id) ->
        {:ok, user}

      not is_integer(maximum) or maximum <= map_size(pinned_objects) ->
        {:ignore, :remote_pinned_statuses_limit_reached}

      true ->
        User.add_pinned_object_id(user, object_id)
    end
  end

  defp collection_target(target, %User{} = actor) do
    cond do
      target == actor.featured_address ->
        {:featured, actor}

      group = featured_collection_owner(target) ->
        {:featured, group}

      group = moderator_collection_owner(target) ->
        {:moderators, group}

      true ->
        :unsupported
    end
  end

  defp featured_collection_owner(target) when is_binary(target) do
    Repo.one(from(user in User, where: user.featured_address == ^target, limit: 1))
  end

  defp featured_collection_owner(_), do: nil

  defp moderator_collection_owner(target) when is_binary(target) do
    Repo.one(from(user in User, where: user.attributed_to_address == ^target, limit: 1))
  end

  defp moderator_collection_owner(_), do: nil

  defp add_group_moderator(%User{local: false}, _actor, _object) do
    {:ignore, :remote_moderator_collection}
  end

  defp add_group_moderator(%User{} = group, %User{} = actor, object) do
    with %User{} = account <- collection_object_user(object),
         {:ok, _memberships} <- GroupMembership.promote(actor, group, [account], "moderator") do
      {:ok, group}
    else
      nil -> {:ignore, :missing_moderator_actor}
      {:error, reason} -> {:ignore, reason}
    end
  end

  defp remove_group_moderator(%User{local: false}, _actor, _object) do
    {:ignore, :remote_moderator_collection}
  end

  defp remove_group_moderator(%User{} = group, %User{} = actor, object) do
    with %User{} = account <- collection_object_user(object),
         {:ok, _memberships} <- GroupMembership.demote(actor, group, [account], "user") do
      {:ok, group}
    else
      nil -> {:ignore, :missing_moderator_actor}
      {:error, reason} -> {:ignore, reason}
    end
  end

  defp collection_object_user(object) do
    object
    |> collection_object_id()
    |> User.get_cached_by_ap_id()
  end

  defp collection_actor_allowed?(
         %User{} = actor,
         %User{
           actor_type: "Group",
           local: true
         } = collection_owner
       ) do
    # Local accounts share a hostname, not ownership. Reload the persisted
    # principal before consulting privileges; membership roles come from SQL.
    with %User{} = current <- current_effect_actor(actor),
         %User{actor_type: "Group", local: true} = group <-
           User.get_by_id(collection_owner.id) do
      same_effect_actor?(current, group) or
        (current.is_active and GroupMembership.manager?(current, group))
    else
      _ -> false
    end
  end

  defp collection_actor_allowed?(%User{} = actor, %User{} = collection_owner) do
    if collection_owner.local do
      with %User{} = current <- current_effect_actor(actor),
           %User{local: true} = owner <- User.get_by_id(collection_owner.id) do
        same_effect_actor?(current, owner)
      else
        _ -> false
      end
    else
      # Keep the existing remote-origin compatibility policy separate. It must
      # never be used to authorize one local user's personal collection edits.
      actor.ap_id == collection_owner.ap_id or
        same_origin?(actor.ap_id, collection_owner.ap_id)
    end
  end

  defp collection_actor_allowed?(_, _), do: false

  defp group_actor?(%User{actor_type: "Group"}), do: true
  defp group_actor?(_), do: false

  defp collection_object_id(%{"id" => id}) when is_binary(id), do: id
  defp collection_object_id(object_id), do: object_id

  defp set_comments_enabled(data, enabled) do
    with object_id when is_binary(object_id) <- collection_object_id(data["object"]),
         %Object{} = target <- Object.get_by_ap_id(object_id),
         %User{} = actor <- User.get_cached_by_ap_id(data["actor"]),
         true <- lock_actor_allowed?(actor, target, enabled),
         {:ok, _object} <- Object.update_data(target, %{"commentsEnabled" => enabled}) do
      :ok
    else
      nil -> {:ignore, :missing_lock_target}
      false -> {:ignore, :unauthorized_lock_actor}
      error -> error
    end
  end

  defp lock_actor_allowed?(%User{} = actor, %Object{} = target, enabled) do
    # Revocation stops new local Locks, including cached-owner requests that
    # reach side effects after deactivation. Withdrawal of an existing Lock
    # remains possible; do not turn account cleanup into a permanent lock.
    with %User{} = current <- current_effect_actor(actor),
         true <- enabled or not current.local or current.is_active do
      author_id = collection_object_id(target.data["actor"] || target.data["attributedTo"])
      author = if is_binary(author_id), do: User.get_cached_by_ap_id(author_id)

      groups =
        target
        |> object_group_candidates()
        |> Enum.map(&User.get_cached_by_ap_id/1)
        |> Enum.filter(&match?(%User{}, &1))

      local_scope? =
        current.local or match?(%User{local: true}, author) or
          Enum.any?(groups, & &1.local)

      if local_scope? do
        # Check the stored root and its groups, never the request's audience
        # or the ownership of a child reply. Sharing this server is no grant.
        current.ap_id == author_id or same_effect_actor?(current, author) or
          (current.local and current.is_active and User.privileged?(current, :messages_delete)) or
          Enum.any?(groups, fn group ->
            group.local and
              (same_effect_actor?(current, group) or
                 (current.is_active and GroupMembership.manager?(current, group)))
          end)
      else
        current.ap_id == author_id or same_origin?(current.ap_id, author_id) or
          Enum.any?(groups, fn group ->
            current.ap_id == group.ap_id or same_origin?(current.ap_id, group.ap_id)
          end)
      end
    else
      _ -> false
    end
  end

  defp current_effect_actor(%User{id: id}) when not is_nil(id), do: User.get_by_id(id)
  defp current_effect_actor(_actor), do: nil

  defp same_effect_actor?(%User{id: left}, %User{id: right})
       when not is_nil(left) and left == right,
       do: true

  defp same_effect_actor?(_left, _right), do: false

  defp object_group_candidates(%Object{data: data}) do
    ["audience", "to", "cc"]
    |> Enum.flat_map(&data_ap_ids(Map.get(data, &1)))
    |> Enum.uniq()
  end

  defp data_ap_ids(values) when is_list(values), do: Enum.flat_map(values, &data_ap_ids/1)
  defp data_ap_ids(value) when is_binary(value), do: [value]
  defp data_ap_ids(_), do: []

  defp same_origin?(left, right) when is_binary(left) and is_binary(right) do
    case {URI.parse(left), URI.parse(right)} do
      {%URI{host: left_host}, %URI{host: right_host}}
      when is_binary(left_host) and is_binary(right_host) ->
        String.downcase(left_host) == String.downcase(right_host)

      _ ->
        false
    end
  rescue
    URI.Error -> false
  end

  defp same_origin?(_, _), do: false

  defp handle_accepted(
         %Activity{actor: follower_id, data: %{"type" => "Follow", "object" => followed_id}} =
           follow_activity,
         _actor
       ) do
    # A Library owner may sign the response, but the Follow still targets the
    # Library actor. Keep relationship side effects on that original target.
    with %User{} = followed <- User.get_cached_by_ap_id(followed_id),
         %User{} = follower <- User.get_cached_by_ap_id(follower_id),
         {:ok, follow_activity} <- Utils.update_follow_state_for_all(follow_activity, "accept"),
         {:ok, _follower, followed} <-
           FollowingRelationship.update(follower, followed, :follow_accept),
         {:ok, _membership} <-
           GroupMembership.sync_federated_follow(followed, follower, "active") do
      result = Notification.update_notification_type(followed, follow_activity)
      ActorOutboxBackfillWorker.maybe_enqueue(follower, followed)
      result
    end
  end

  defp handle_accepted(
         %Activity{data: %{"type" => "Join", "object" => event_id}} = join_activity,
         actor
       ) do
    with %Object{data: %{"actor" => ^actor}} = joined_event <- Object.get_by_ap_id(event_id),
         {:ok, join_activity} <- Utils.update_join_state(join_activity, "accept") do
      Utils.add_participation_to_object(join_activity, joined_event)
    end
  end

  defp handle_rejected(
         %Activity{actor: follower_id, data: %{"type" => "Follow", "object" => followed_id}} =
           follow_activity,
         _actor
       ) do
    with %User{} = followed <- User.get_cached_by_ap_id(followed_id),
         %User{} = follower <- User.get_cached_by_ap_id(follower_id),
         {:ok, _follow_activity} <- Utils.update_follow_state_for_all(follow_activity, "reject") do
      FollowingRelationship.update(follower, followed, :follow_reject)

      with {:ok, _membership} <-
             GroupMembership.sync_federated_unfollow(followed, follower) do
        Notification.dismiss(follow_activity)
      end
    end
  end

  defp handle_rejected(
         %Activity{data: %{"type" => "Join", "object" => event_id}} = join_activity,
         actor
       ) do
    with %Object{data: %{"actor" => ^actor}} = joined_event <- Object.get_by_ap_id(event_id),
         {:ok, join_activity} <- Utils.update_join_state(join_activity, "reject") do
      Utils.remove_participation_from_object(join_activity, joined_event)
      Notification.dismiss(join_activity)
    end
  end

  defp handle_rejected(%Activity{data: %{"type" => type}}, _actor) do
    Logger.debug("Ignoring Reject for unsupported ActivityPub request type #{inspect(type)}")
    :ok
  end

  defp handle_update_user(
         %{data: %{"type" => "Update", "object" => updated_object}} = object,
         meta
       ) do
    if changeset = Keyword.get(meta, :user_update_changeset) do
      changeset
      |> User.update_and_set_cache()
    else
      {:ok, new_user_data} =
        updated_object
        |> Pleroma.Web.ActivityPub.ActorProfile.normalize_type()
        |> ActivityPub.user_data_from_user_object()

      user = User.get_by_ap_id(updated_object["id"])

      user
      |> User.remote_user_changeset(new_user_data)
      |> User.update_and_set_cache()
    end

    {:ok, object, meta}
  end

  defp handle_update_object(
         %{data: %{"type" => "Update", "object" => updated_object}} = object,
         meta
       ) do
    orig_object_ap_id = updated_object["id"]
    orig_object = Object.get_by_ap_id(orig_object_ap_id)

    updated_object =
      if meta[:local] do
        # If this is a local Update, we don't process it by transmogrifier,
        # so we use the embedded object as-is.
        updated_object
      else
        preserve_attachments_on_invalid_remote_update(
          orig_object,
          updated_object,
          meta[:object_data]
        )
      end

    case orig_object do
      %Object{} = original -> update_existing_object(original, updated_object, object, meta)
      nil -> import_missing_update(updated_object, object, meta)
      _ -> {:ok, object, meta}
    end
  end

  defp update_existing_object(
         %Object{data: %{"type" => type}} = original,
         updated,
         activity,
         meta
       ) do
    cond do
      # Native worlds can use ordinary Audio/Video types. Their native marker
      # must retain precedence so extension data is not lost to the status path.
      CustomObject.native_object?(original.data) or CustomObject.custom_object?(original.data) ->
        handle_custom_update_object(original, updated, activity, meta, updated["id"])

      type in Pleroma.Constants.updatable_object_types() ->
        update_standard_object(original, updated, activity, meta)

      true ->
        {:ok, activity, meta}
    end
  end

  defp update_existing_object(original, updated, activity, meta) do
    if CustomObject.custom_object?(original.data) do
      handle_custom_update_object(original, updated, activity, meta, updated["id"])
    else
      {:ok, activity, meta}
    end
  end

  defp update_standard_object(original, updated_object, activity, meta) do
    with {:ok, persisted_object, updated?} <-
           Updater.do_update_and_invalidate_cache(original, updated_object, false,
             allow_inherited_timestamp_order: meta[:inherited_known_update_timestamp] == true
           ) do
      # Grant transitions have already stored the stamp before this worker
      # publishes it. A timestamp-only Update still refreshes their clients.
      stream_update? =
        (updated? and
           (meta[:local] != false or
              video_update_has_user_visible_change?(original, persisted_object))) or
          (meta[:local] == true and meta[:quote_grant_update] == true)

      if stream_update? do
        finish_standard_update(original, updated_object, activity, meta)
      else
        {:ok, activity, meta}
      end
    end
  end

  defp video_update_has_user_visible_change?(
         %Object{data: %{"type" => "Video"} = original},
         %Object{data: updated}
       ) do
    volatile_fields =
      ~w[updated likes dislikes shares replies comments views viewCount view_count likeCount dislikeCount shareCount commentCount interactionCount interactionStatistic]

    Map.drop(original, volatile_fields) != Map.drop(updated, volatile_fields)
  end

  defp video_update_has_user_visible_change?(_original, _updated), do: true

  defp finish_standard_update(original, updated_object, activity, meta) do
    QuoteAuthorization.reconcile_withdrawn_quote(original, updated_object)

    if meta[:local] != true do
      QuoteAuthorization.reconcile_implicit_update(original, updated_object)
    end

    activity
    |> update_activity_for_streaming(updated_object, meta)
    |> ActivityPub.notify_and_stream()

    # Refresh after commit too. An HTTP request can refill a pre-commit HTML
    # cache while the object's transaction is still invisible to that request.
    {:ok, activity, add_object_cache_refresh(meta, updated_object["id"])}
  end

  defp import_missing_update(updated_object, activity, meta) do
    # A recent, author-bound Update may race its Create. Import under the
    # existing validation gate, then use the updater's locks and timestamps.
    with {:ok, imported, imported_meta} <-
           handle_object_creation(
             updated_object,
             activity,
             Keyword.put(meta, :do_not_federate, true)
           ),
         {:ok, _object, _updated?} <- reconcile_unknown_update(imported, updated_object) do
      {:ok, activity, imported_meta}
    end
  end

  # A non-empty wire replacement can normalize to no usable media. Keep the
  # stored attachments in that case; an omitted or empty list still removes them.
  defp preserve_attachments_on_invalid_remote_update(
         %Object{data: %{"attachment" => original}},
         %{"attachment" => supplied},
         %{} = normalized
       )
       when is_list(original) and original != [] do
    if supplied != nil and supplied != [] and Map.get(normalized, "attachment") in [nil, []] do
      Map.put(normalized, "attachment", original)
    else
      normalized
    end
  end

  defp preserve_attachments_on_invalid_remote_update(_original, _supplied, normalized),
    do: normalized

  defp handle_custom_update_object(
         orig_object,
         updated_object,
         update_activity,
         meta,
         orig_object_ap_id
       ) do
    {:ok, _, updated} =
      Object.Updater.do_custom_update_and_invalidate_cache(
        orig_object,
        updated_object,
        allow_untimestamped: meta[:allow_untimestamped_update] == true,
        allow_unversioned: meta[:allow_unversioned_custom_update] == true,
        allow_inherited_timestamp_order: meta[:inherited_known_update_timestamp] == true
      )

    if updated and CustomObject.timeline_object?(orig_object.data) do
      update_activity
      |> update_activity_for_streaming(updated_object, meta)
      |> ActivityPub.notify_and_stream()
    end

    meta =
      if updated do
        meta
        |> add_object_cache_refresh(orig_object_ap_id)
        |> BookCatalogueStream.queue(orig_object)
        |> BookCatalogueStream.queue(updated_object)
      else
        meta
      end

    {:ok, update_activity, meta}
  end

  @doc false
  def reconcile_unknown_update(
        %Object{data: %{"type" => type}} = imported_object,
        %{"type" => type} = updated_object
      )
      when type in Pleroma.Constants.updatable_object_types() do
    # Object.create/1 serializes concurrent inserts by AP ID. If a Create won
    # that lock while this Update was being validated, imported_object is the
    # Create representation rather than the Update body. The normal updater
    # takes a row lock and compares protocol timestamps, so applying it here
    # preserves the newer representation without relying on arrival order.
    Object.Updater.do_update_and_invalidate_cache(imported_object, updated_object)
  end

  def reconcile_unknown_update(%Object{} = imported_object, %{} = updated_object) do
    if CustomObject.custom_object?(imported_object.data) and
         CustomObject.custom_object?(updated_object) do
      Object.Updater.do_custom_update_and_invalidate_cache(imported_object, updated_object)
    else
      {:ok, imported_object, false}
    end
  end

  def reconcile_unknown_update(imported_object, _updated_object),
    do: {:ok, imported_object, false}

  #
  # A Flohmarkt Update can reuse its persisted Create ID.  The database keeps
  # that Create as the canonical timeline activity, so build an in-memory
  # Update around the freshly reloaded object for streaming.  Ordinary Update
  # activities continue through the normal persisted-activity lookup.
  #
  defp update_activity_for_streaming(activity, updated_object, meta) do
    if meta[:reused_create_activity_update] == true do
      case Activity.get_create_by_object_ap_id_with_object(updated_object["id"]) do
        %Activity{} = create_activity -> %{create_activity | data: activity.data}
        _missing_create -> activity
      end
    else
      Activity.normalize(activity)
    end
  end

  def handle_object_creation(%{"type" => "ChatMessage"} = object, _activity, meta) do
    with {:ok, object, meta} <- Pipeline.common_pipeline(object, meta) do
      streamables = chat_message_streamables(object, meta)

      meta =
        meta
        |> add_streamables(streamables)

      {:ok, object, meta}
    end
  end

  def handle_object_creation(%{"type" => "Question"} = object, activity, meta) do
    with {:ok, object, meta} <- Pipeline.common_pipeline(object, meta) do
      PollWorker.schedule_poll_end(activity)
      {:ok, object, meta}
    end
  end

  def handle_object_creation(%{"type" => "Answer"} = object_map, _activity, meta) do
    with {:ok, object, meta} <- Pipeline.common_pipeline(object_map, meta) do
      case Object.increase_vote_count(
             object.data["inReplyTo"],
             object.data["name"],
             object.data["actor"]
           ) do
        :noop ->
          :noop

        {:error, _reason} = error ->
          error

        _updated_poll ->
          Pleroma.Workers.PollUpdateWorker.enqueue(object.data["inReplyTo"])
      end

      {:ok, object, meta}
    end
  end

  def handle_object_creation(%{"type" => "Event"} = object, activity, meta) do
    with {:ok, object, meta} <- Pipeline.common_pipeline(object, meta) do
      EventReminderWorker.schedule_event_reminder(activity)
      {:ok, object, meta}
    end
  end

  def handle_object_creation(%{"type" => objtype} = object, _activity, meta)
      when objtype in ~w[Audio Video Image Article Document Note Page] do
    meta = Keyword.put(meta, :preserve_internal_replies_collection, true)

    Pipeline.common_pipeline(object, meta)
  end

  def handle_object_creation(%{"type" => _type} = object, activity, meta) do
    if CustomObject.custom_object?(object) do
      meta =
        meta
        |> Keyword.put(:activity_actor, activity.data["actor"])
        |> Keyword.put(:preserve_internal_replies_collection, true)

      Pipeline.common_pipeline(object, meta)
    else
      {:ok, object, meta}
    end
  end

  # Nothing to do
  def handle_object_creation(object, _activity, meta), do: {:ok, object, meta}

  # ObjectValidator only preserves deleted_activity_id after resolving the
  # deleted object to a known activity. Embedded Tombstones therefore stream
  # when an exact client-visible status can be removed, but opaque remote
  # Tombstones remain silent rather than publishing a guessed identifier.
  defp maybe_stream_tombstone_delete(
         %Activity{data: %{"deleted_activity_id" => deleted_activity_id}} = delete
       )
       when is_binary(deleted_activity_id) do
    ap_streamer().stream_out(delete)
  end

  defp maybe_stream_tombstone_delete(_delete), do: :ok

  defp chat_message_streamables(object, meta) do
    with %User{} = actor <- User.get_cached_by_ap_id(object.data["actor"]),
         %User{} = recipient <-
           object.data["to"] |> chat_message_recipient_id() |> User.get_cached_by_ap_id() do
      [[actor, recipient], [recipient, actor]]
      |> Enum.uniq()
      |> Enum.map(&chat_participant_streamable(&1, actor.ap_id, object, meta))
      |> Enum.filter(& &1)
    else
      _ -> []
    end
  end

  defp chat_participant_streamable(
         [%User{local: true} = user, other_user],
         actor_id,
         object,
         meta
       ) do
    {:ok, chat} = Chat.bump_or_create(user.id, other_user.ap_id)
    {:ok, reference} = MessageReference.create(chat, object, user.ap_id != actor_id)

    cache_provider().put(
      :chat_message_id_idempotency_key_cache,
      reference.id,
      meta[:idempotency_key]
    )

    {
      ["user", "user:pleroma_chat"],
      {user, %{reference | chat: chat, object: object}}
    }
  end

  defp chat_participant_streamable(_participants, _actor_id, _object, _meta), do: nil

  defp chat_message_recipient_id([recipient | _]) when is_binary(recipient), do: recipient
  defp chat_message_recipient_id(_), do: nil

  defp handle_undoing_generation(%Activity{data: %{"type" => "Like"}} = like, undo) do
    # A timestamp-free Like can name multiple generations. A previously
    # recorded Undo and a fresh public vote prove that an older Undo must not
    # remove the current generation. Unknown state keeps normal Undo behavior.
    if earlier_like_undo?(like, undo) and RemoteLikeState.lookup(like) == :liked do
      :ok
    else
      handle_undoing(like)
    end
  end

  defp handle_undoing_generation(activity, _undo), do: handle_undoing(activity)

  defp earlier_like_undo?(
         %Activity{data: %{"id" => like_id, "actor" => actor}},
         %{data: %{"id" => undo_id}}
       )
       when is_binary(like_id) and is_binary(undo_id) do
    "Undo"
    |> Activity.Queries.by_type()
    |> Activity.Queries.by_object_id(like_id)
    |> then(fn query ->
      from(activity in query,
        where: activity.actor == ^actor,
        where: fragment("?->>'id'", activity.data) != ^undo_id
      )
    end)
    |> Repo.exists?()
  end

  defp earlier_like_undo?(_like, _undo), do: false

  defp undo_like(nil, object), do: delete_object(object)

  defp undo_like(%Object{} = liked_object, object) do
    with {:ok, _} <- Utils.remove_like_from_object(object, liked_object) do
      delete_object(object)
    end
  end

  def handle_undoing(%{data: %{"type" => "Like"}} = object) do
    object.data["object"]
    |> object_ap_id()
    |> Object.get_by_ap_id()
    |> undo_like(object)
  end

  def handle_undoing(%{data: %{"type" => "EmojiReact"}} = object) do
    with object_ap_id when is_binary(object_ap_id) <- object_ap_id(object.data["object"]),
         %Object{} = reacted_object <- Object.get_by_ap_id(object_ap_id),
         {:ok, _} <- Utils.remove_emoji_reaction_from_object(object, reacted_object),
         {:ok, _} <- Repo.delete(object) do
      :ok
    end
  end

  def handle_undoing(%{data: %{"type" => "Announce"}} = object) do
    with object_ap_id when is_binary(object_ap_id) <- object_ap_id(object.data["object"]),
         %Object{} = liked_object <- Object.get_by_ap_id(object_ap_id),
         {:ok, _} <- Utils.remove_announce_from_object(object, liked_object),
         {:ok, _} <- Repo.delete(object) do
      :ok
    end
  end

  def handle_undoing(%{data: %{"type" => "Lock"} = data} = object) do
    with :ok <- set_comments_enabled(data, true),
         {:ok, _} <- Repo.delete(object) do
      :ok
    end
  end

  def handle_undoing(
        %{data: %{"type" => "Block", "actor" => blocker, "object" => blocked}} = object
      ) do
    if scoped_block?(object) do
      delete_object(object)
    else
      undo_user_block(object, blocker, blocked)
    end
  end

  def handle_undoing(
        %{data: %{"type" => "Join", "actor" => _actor_id, "object" => event_id}} = object
      ) do
    with %Object{} = event_object <- Object.get_by_ap_id(event_id),
         {:ok, _} <- Utils.remove_participation_from_object(object, event_object),
         {:ok, _} <- Repo.delete(object) do
      :ok
    end
  end

  def handle_undoing(object), do: {:error, ["don't know how to handle", object]}

  defp scoped_block?(%{data: %{"target" => target}}) when is_binary(target), do: target != ""
  defp scoped_block?(_), do: false

  defp undo_uncached_user_block(
         %{data: %{"type" => "Undo", "actor" => actor, "object" => block_id}} = object,
         meta,
         %{"actor" => actor, "object" => target, "id" => block_id}
       ) do
    # A canonical envelope can arrive after validation. Never let its inline
    # replacement choose a different target or undo another actor's activity.
    result =
      case Activity.get_by_ap_id(block_id) do
        nil ->
          with %User{local: false, is_active: true} = blocker <- User.get_cached_by_ap_id(actor),
               %User{local: true} = blocked <- User.get_cached_by_ap_id(target),
               {:ok, _} <- User.unblock(blocker, blocked) do
            :ok
          else
            _ -> {:error, :invalid_embedded_block_undo}
          end

        %Activity{data: %{"type" => "Block", "actor" => ^actor}} = cached ->
          handle_undoing(cached)

        _ ->
          {:error, :invalid_embedded_block_undo}
      end

    case result do
      :ok -> {:ok, object, meta}
      {:error, _} = error -> error
    end
  end

  defp undo_uncached_user_block(_object, _meta, _binding),
    do: {:error, :invalid_embedded_block_undo}

  defp undo_user_block(object, blocker, blocked) do
    with %User{} = blocker <- User.get_cached_by_ap_id(blocker),
         %User{} = blocked <- User.get_cached_by_ap_id(blocked),
         {:ok, _} <- User.unblock(blocker, blocked),
         {:ok, _} <- Repo.delete(object) do
      :ok
    else
      nil -> {:error, :block_user_not_found}
      {:error, _} = error -> error
    end
  end

  defp object_ap_id(ap_id) when is_binary(ap_id), do: ap_id
  defp object_ap_id(%{"id" => ap_id}) when is_binary(ap_id), do: ap_id
  defp object_ap_id(_), do: nil

  @spec delete_object(Object.t()) :: :ok | {:error, Ecto.Changeset.t()}
  defp delete_object(object) do
    with {:ok, _} <- Repo.delete(object), do: :ok
  end

  defp activity_already_undone?(%{data: %{"id" => activity_id}}) when is_binary(activity_id) do
    "Undo"
    |> Activity.Queries.by_type()
    |> Activity.Queries.by_object_id(activity_id)
    |> Repo.exists?()
  end

  defp activity_already_undone?(_), do: false

  defp send_notifications(meta) do
    notifications = Keyword.get(meta, :notifications, [])

    notifications
    |> Enum.each(fn notification ->
      Streamer.stream(["user", "user:notification"], notification)
      Push.send(notification)
    end)

    meta
  end

  defp send_streamables(meta) do
    streamables = Keyword.get(meta, :streamables, [])

    streamables
    |> Enum.each(fn {topics, items} ->
      Streamer.stream(topics, items)
    end)

    meta
  end

  defp send_activitypub_streamables(meta) do
    meta
    |> Keyword.get(:activitypub_streamables, [])
    |> Enum.each(fn activity -> ap_streamer().stream_out(activity) end)

    meta
  end

  defp add_activitypub_streamable(meta, activity) do
    existing = Keyword.get(meta, :activitypub_streamables, [])
    Keyword.put(meta, :activitypub_streamables, [activity | existing])
  end

  defp add_streamables(meta, streamables) do
    existing = Keyword.get(meta, :streamables, [])

    meta
    |> Keyword.put(:streamables, streamables ++ existing)
  end

  defp add_notifications(meta, notifications) do
    existing = Keyword.get(meta, :notifications, [])

    meta
    |> Keyword.put(:notifications, notifications ++ existing)
  end

  defp add_object_cache_refresh(meta, object_id) when is_binary(object_id) do
    object_ids = Keyword.get(meta, :object_cache_refreshes, [])
    Keyword.put(meta, :object_cache_refreshes, Enum.uniq([object_id | object_ids]))
  end

  defp refresh_object_caches(meta) do
    meta
    |> Keyword.get(:object_cache_refreshes, [])
    |> Enum.each(&refresh_object_cache/1)

    Keyword.delete(meta, :object_cache_refreshes)
  end

  defp refresh_object_cache(object_id) do
    with %Object{} = object <- Object.get_by_ap_id(object_id),
         {:ok, _} <- Object.invalid_object_cache(object),
         {:ok, _} <- Object.set_cache(object) do
      invalidate_object_html_caches(object)

      if not Pleroma.Web.ActivityPub.Visibility.is_public?(object) do
        Search.remove_from_index(object)
      end
    end
  end

  defp invalidate_object_html_caches(%Object{} = object) do
    Pleroma.Activity.HTML.invalidate_cache_for_object(object)
  end

  @impl true
  def handle_after_transaction(meta) do
    meta
    |> refresh_object_caches()
    |> send_activitypub_streamables()
    |> send_notifications()
    |> send_streamables()
  end
end

# end of side_effects.ex
