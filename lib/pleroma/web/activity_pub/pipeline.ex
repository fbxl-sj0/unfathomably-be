# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably ActivityPub
# File: pipeline.ex
# Purpose: Validate, persist and apply activities with durable delivery work.
# Responsibilities: Transaction ordering, idempotency, effects and after-commit hooks.
# This file does not parse HTTP signatures or manage deployment.
# Pipeline validates and persists activities before applying transactional
# effects and scheduling delivery. Request-only follow decisions are private
# caller metadata, not a permission supplied by a remote activity payload.
defmodule Pleroma.Web.ActivityPub.Pipeline do
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Utils
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.GroupPostingPolicy
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.SpecializedSideEffects
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PendingFollowDeliveryWorker

  defp side_effects, do: Config.get([:pipeline, :side_effects], SideEffects)
  defp federator, do: Config.get([:pipeline, :federator], Federator)
  defp object_validator, do: Config.get([:pipeline, :object_validator], ObjectValidator)
  defp mrf, do: Config.get([:pipeline, :mrf], MRF)
  defp activity_pub, do: Config.get([:pipeline, :activity_pub], ActivityPub)
  defp config, do: Config.get([:pipeline, :config], Config)

  @type results :: {:ok, Activity.t() | Object.t(), keyword()}
  @type errors :: {:error | :reject, any()}

  # Repo.transaction wraps successful transaction results in {:ok, _}. It only
  # returns {:error, _} directly when the SQL transaction itself fails.
  @spec common_pipeline(map(), keyword()) :: results() | errors()
  def common_pipeline(object, meta) do
    case Repo.transaction(fn -> do_common_pipeline(object, meta) end, Utils.query_timeout()) do
      {:ok, {:ok, activity, meta}} ->
        clean_meta = finish_after_transaction(meta)

        Pleroma.Nostr.maybe_enqueue_activity(activity, clean_meta)
        Pleroma.ATProto.maybe_enqueue_activity(activity, clean_meta)
        Pleroma.Diaspora.maybe_enqueue_activity(activity, clean_meta)
        PendingFollowDeliveryWorker.maybe_enqueue(activity)

        {:ok, activity, clean_meta}

      {:ok, {:error, _} = error} ->
        error

      {:ok, {:reject, _} = error} ->
        error

      {:error, {:actor_delete_delivery_rollback, %User{} = user, reason}} ->
        # Purge can populate cached identity before a later effect rejects.
        # SQL rollback restores the row; clear those non-transactional copies.
        User.invalidate_cache(user)
        {:error, reason}

      {:error, e} ->
        {:error, e}
    end
  end

  # common_pipeline/2 is also used inside compound native publication. An
  # inner successful transaction is not the owning commit. Keep transient
  # notifications/streams behind that commit while caller-side job inserts
  # still participate in its SQL transaction.
  defp finish_after_transaction(meta) do
    clean_meta =
      meta
      |> Keyword.delete(:allow_untimestamped_update)
      |> Keyword.delete(:reused_create_activity_update)
      |> Keyword.delete(:reused_follow_after_undo)
      |> Keyword.delete(:follow_request_only)
      |> Keyword.delete(:native_creation_owner)
      |> Keyword.delete(:quote_grant_update)
      |> Keyword.delete(:quote_revocation_document)
      |> Keyword.delete(:quote_revocation_wire)

    if Repo.in_transaction?() do
      # Distinct invocations can represent different required activities.
      # Do not coalesce their effects merely because one object is shared.
      Repo.after_commit_stream({:pipeline_effects, make_ref()}, fn ->
        side_effects().handle_after_transaction(clean_meta)
      end)

      Keyword.delete(clean_meta, :object_cache_refreshes)
    else
      clean_meta
      |> side_effects().handle_after_transaction()
      |> Keyword.delete(:object_cache_refreshes)
    end
  end

  def do_common_pipeline(%{__struct__: _}, _meta), do: {:error, :is_struct}

  def do_common_pipeline(message, meta) do
    with {_, {:ok, message, meta}} <- {:validate, object_validator().validate(message, meta)},
         {_, {:ok, message, meta}} <- {:mrf, mrf().pipeline_filter(message, meta)},
         {_, :ok} <- {:group_posting, GroupPostingPolicy.check(message, meta)},
         {_, :ok} <- {:group_vote, Pleroma.GroupVotePolicy.check_activity(message, meta)},
         {_, :ok} <- {:object_lock, maybe_lock_mutated_object(message, meta)},
         {_, :continue} <- {:idempotent_like, maybe_skip_idempotent_like(message, meta)},
         {_, :ok} <- {:follow_request, maybe_claim_follow_request(message, meta)},
         {_, :continue} <-
           {:reused_follow_after_undo, maybe_handle_reused_follow_after_undo(message, meta)},
         {_, :continue} <-
           {:reused_create_activity_update,
            maybe_handle_reused_create_activity_update(message, meta)},
         {_, :continue} <- {:idempotent_create, maybe_skip_idempotent_create(message, meta)},
         {_, :continue} <- {:idempotent_delete, maybe_skip_idempotent_delete(meta)},
         {_, {:ok, message, meta}} <- {:persist, activity_pub().persist(message, meta)},
         {_, {:ok, message, meta}} <-
           {:compatibility_upgrade, maybe_upgrade_persisted_object(message, meta)},
         {_, {:continue, meta}} <-
           {:persisted_duplicate, maybe_skip_persisted_duplicate(message, meta)} do
      handle_side_effects_and_delivery(message, meta)
    else
      {:mrf, {:reject, message, _}} -> {:reject, message}
      {:idempotent_like, {:ok, activity, meta}} -> {:ok, activity, meta}
      {:idempotent_create, {:ok, activity, meta}} -> {:ok, activity, meta}
      {:idempotent_delete, {:ok, activity, meta}} -> {:ok, activity, meta}
      {:reused_follow_after_undo, {:ok, activity, meta}} -> {:ok, activity, meta}
      {:reused_follow_after_undo, {:error, _reason} = error} -> error
      {:reused_create_activity_update, {:ok, activity, meta}} -> {:ok, activity, meta}
      {:reused_create_activity_update, {:error, _reason} = error} -> error
      {:persisted_duplicate, {:ok, activity, meta}} -> {:ok, activity, meta}
      e -> {:error, e}
    end
  end

  # Like validation precedes the object lock. A competing delivery can therefore
  # commit after validation but before this transaction owns that lock. Query
  # the winning activity again under the lock, before persisting or notifying.
  # Different actors still have independent Likes, and a completed Undo removes
  # the old activity so a later Like can create its ordinary side effects.
  defp maybe_skip_idempotent_like(
         %{"type" => "Like", "actor" => actor, "object" => object_id},
         meta
       )
       when is_binary(actor) and is_binary(object_id) do
    case Pleroma.Web.ActivityPub.Utils.get_existing_like(actor, %{data: %{"id" => object_id}}) do
      %Activity{} = activity -> {:ok, activity, meta}
      nil -> :continue
    end
  end

  defp maybe_skip_idempotent_like(_message, _meta), do: :continue

  # Account deletion purges identity, revokes credentials and closes streams.
  # Reserve its Oban delivery before those effects. The job remains invisible
  # to workers until this same SQL transaction commits. Unlike transact/2,
  # returning an error tuple from transaction/2 does not roll back its writes.
  defp handle_side_effects_and_delivery(
         %Activity{data: %{"type" => "Delete", "object" => object_id}} = activity,
         meta
       )
       when is_binary(object_id) do
    with true <- meta[:local] == true,
         %User{} = user <- User.get_cached_by_ap_id(object_id) do
      case maybe_federate(activity, meta) do
        {:ok, _delivery} ->
          finish_reserved_actor_delete(activity, meta, user)

        {:error, _reason} = error ->
          rollback_actor_delete(user, {:federation, error})
      end
    else
      _ -> apply_side_effects_and_delivery(activity, meta, false)
    end
  end

  defp handle_side_effects_and_delivery(activity, meta) do
    apply_side_effects_and_delivery(activity, meta, false)
  end

  defp finish_reserved_actor_delete(activity, meta, user) do
    case apply_side_effects_and_delivery(activity, meta, true) do
      {:ok, _activity, _meta} = result -> result
      {:error, reason} -> rollback_actor_delete(user, reason)
    end
  end

  defp rollback_actor_delete(user, reason) do
    Repo.rollback({:actor_delete_delivery_rollback, user, reason})
  end

  defp apply_side_effects_and_delivery(message, meta, delivery_reserved) do
    with {_, {:ok, message, meta}} <-
           {:specialized_side_effects, SpecializedSideEffects.handle(message, meta)},
         {_, {:ok, message, meta}} <-
           {:side_effects, maybe_handle_standard_side_effects(message, meta)},
         {_, {:ok, _}} <-
           {:federation, finish_delivery(message, meta, delivery_reserved)} do
      {:ok, message, meta}
    else
      {:side_effects, {:error, {:client_mutation_denied, _reason} = denial}} ->
        # A rejected local operation must not commit its already-persisted
        # activity, jobs or partial effects by merely returning an error tuple.
        Repo.rollback(denial)

      {:side_effects, {:error, _reason}} = error ->
        rollback_failed_quote_response(message, error)

      error ->
        {:error, error}
    end
  end

  # Returning an error from a transaction callback commits its earlier writes.
  # Failed quote responses must be retriable, not persisted duplicates whose
  # missing consent-verification work will never run on redelivery.
  defp rollback_failed_quote_response(
         %Activity{data: %{"type" => type, "object" => request_id}},
         error
       )
       when type in ["Accept", "Reject"] do
    case Activity.get_by_ap_id(request_id) do
      %Activity{data: %{"type" => "QuoteRequest"}} -> Repo.rollback(error)
      _ -> {:error, error}
    end
  end

  defp rollback_failed_quote_response(_activity, error), do: {:error, error}

  defp finish_delivery(_message, _meta, true), do: {:ok, :delivery_reserved}
  defp finish_delivery(message, meta, false), do: maybe_federate(message, meta)

  # Lock ordering matches the rest of the pipeline: object locks first, then
  # relationship rows. Roll back before persistence if another decision won;
  # returning an error tuple alone would still commit the SQL transaction.
  defp maybe_claim_follow_request(%{"type" => type} = message, meta)
       when type in ["Accept", "Reject"] do
    if meta[:follow_request_only] == true do
      with true <- meta[:local] == true,
           %Activity{
             data: %{"type" => "Follow", "actor" => follower_id, "object" => followed_id}
           } <- Activity.get_by_ap_id(object_id(message["object"])),
           %User{} = follower <- User.get_cached_by_ap_id(follower_id),
           %User{} = followed <- User.get_cached_by_ap_id(followed_id),
           true <- message["actor"] == followed.ap_id do
        claim_pending_relationship(follower, followed)
      else
        _ -> Repo.rollback(:invalid_follow_request_decision)
      end
    else
      :ok
    end
  end

  defp maybe_claim_follow_request(_message, meta) do
    if meta[:follow_request_only] == true do
      Repo.rollback(:invalid_follow_request_decision)
    else
      :ok
    end
  end

  defp claim_pending_relationship(follower, followed) do
    case FollowingRelationship.lock_pending_request(follower, followed) do
      %FollowingRelationship{} -> :ok
      nil -> Repo.rollback(:follow_request_already_handled)
    end
  end

  #
  # Takahe can reuse a Follow activity URI when an account refollows before
  # its asynchronous worker deletes the old relationship row. Ordinary
  # duplicate activities must remain idempotent, but a persisted Undo proves
  # that this exact actor intentionally ended the old relationship. Replaying
  # only the Follow side effects lets the new request proceed without replacing
  # immutable activity data or weakening duplicate protection for other types.
  #
  defp maybe_handle_reused_follow_after_undo(
         %{
           "actor" => actor,
           "id" => follow_id,
           "object" => followed_object,
           "type" => "Follow"
         } = message,
         meta
       )
       when is_binary(actor) and is_binary(follow_id) do
    followed_id = object_id(followed_object)

    if meta[:local] == false do
      with followed_id when is_binary(followed_id) <- followed_id,
           %Activity{local: false, data: stored} = activity <- Activity.get_by_ap_id(follow_id),
           true <- same_follow_identity?(message, stored),
           :ok <- lock_object_id(follow_id),
           %User{} = follower <- User.get_cached_by_ap_id(actor),
           %User{local: true} = followed <- User.get_cached_by_ap_id(followed_id),
           nil <- FollowingRelationship.get(follower, followed),
           true <- follow_was_undone?(activity, actor),
           {:ok, replay_meta} <- replay_reused_follow(activity, followed, meta) do
        {:ok, activity, replay_meta}
      else
        {:error, _reason} = error -> error
        _not_a_safe_refollow -> :continue
      end
    else
      :continue
    end
  end

  defp maybe_handle_reused_follow_after_undo(_message, _meta), do: :continue

  defp replay_reused_follow(%Activity{} = activity, %User{} = followed, meta) do
    replay_meta = Keyword.put(meta, :reused_follow_after_undo, true)

    with {:ok, _activity, replay_meta} <- side_effects().handle(activity, replay_meta) do
      maybe_replay_reused_follow_accept(activity, followed, replay_meta)
    end
  end

  defp maybe_replay_reused_follow_accept(_activity, %User{is_locked: true}, meta),
    do: {:ok, meta}

  defp maybe_replay_reused_follow_accept(%Activity{} = activity, %User{} = followed, meta) do
    with {:ok, accept_data, _meta} <- Builder.accept(followed, activity),
         %Activity{data: stored_accept} = accept_activity <-
           Activity.get_by_ap_id(accept_data["id"]),
         true <- same_response_identity?(stored_accept, accept_data),
         {:ok, _accept_activity, accept_meta} <-
           side_effects().handle(accept_activity, meta),
         {:ok, _job_or_disabled} <-
           Federator.redeliver(accept_activity, "refollow:" <> Ecto.UUID.generate()) do
      {:ok, accept_meta}
    else
      nil -> {:error, :reused_follow_accept_not_found}
      false -> {:error, :reused_follow_accept_id_collision}
      {:error, _reason} = error -> error
      result -> {:error, {:invalid_reused_follow_accept_result, result}}
    end
  end

  defp same_response_identity?(stored, expected) do
    Enum.all?(["id", "type", "actor", "object"], fn key -> stored[key] == expected[key] end)
  end

  defp same_follow_identity?(incoming, stored) do
    Enum.all?(["id", "type", "actor"], fn key -> incoming[key] == stored[key] end) and
      object_id(incoming["object"]) == object_id(stored["object"])
  end

  defp follow_was_undone?(%Activity{data: %{"id" => follow_id}, inserted_at: inserted_at}, actor) do
    Activity
    |> where([activity], activity.actor == ^actor)
    |> where([activity], activity.inserted_at >= ^inserted_at)
    |> where([activity], fragment("?->>'type' = 'Undo'", activity.data))
    |> where([activity], fragment("associated_object_id(?) = ?", activity.data, ^follow_id))
    |> Repo.exists?()
  end

  #
  # Flohmarkt 0.21 uses the same /activity identifier for a listing's Create
  # and every later Update.  Retaining the Create is important because it is
  # the canonical timeline activity, but the authenticated Update still has to
  # revise the listing object.  This compatibility path is deliberately bound
  # to Flohmarkt's exact identity, authority, audience, and timestamp shape.
  #
  defp maybe_handle_reused_create_activity_update(
         %{"actor" => actor, "id" => activity_id, "type" => "Update"} = message,
         meta
       )
       when is_binary(actor) and is_binary(activity_id) do
    if meta[:local] == false do
      with %{"id" => object_id} = incoming_object <- meta[:object_data],
           %Activity{} = activity <- Activity.get_by_ap_id_with_object(activity_id),
           %Object{} = stored_object <- Object.get_by_ap_id(object_id),
           true <-
             reused_flohmarkt_update?(activity, stored_object, incoming_object, message, actor),
           :ok <- lock_reused_update(object_id),
           %Activity{} = activity <- Activity.get_by_ap_id_with_object(activity_id),
           %Object{} = stored_object <- Object.get_by_ap_id(object_id),
           true <-
             reused_flohmarkt_update?(activity, stored_object, incoming_object, message, actor) do
        apply_reused_flohmarkt_update(activity, stored_object, incoming_object, message, meta)
      else
        {:error, _reason} = error -> error
        _not_flohmarkt_reuse -> :continue
      end
    else
      :continue
    end
  end

  defp maybe_handle_reused_create_activity_update(_message, _meta), do: :continue

  defp reused_flohmarkt_update?(activity, stored_object, incoming_object, message, actor) do
    object_id = incoming_object["id"]

    activity.local == false and
      reused_flohmarkt_activity?(activity, message, actor, object_id) and
      incoming_object["published"] == stored_object.data["published"] and
      Map.take(incoming_object, ["to", "cc"]) == Map.take(stored_object.data, ["to", "cc"]) and
      authorized_flohmarkt_update?(stored_object.data, incoming_object, actor)
  end

  defp reused_flohmarkt_activity?(activity, message, actor, object_id) do
    activity.data["type"] == "Create" and
      activity.data["actor"] == actor and
      activity_object_id(activity.data["object"]) == object_id and
      message["id"] == object_id <> "/activity"
  end

  defp authorized_flohmarkt_update?(stored_object, incoming_object, actor) do
    CustomObject.flohmarkt_listing?(stored_object) and
      CustomObject.flohmarkt_listing?(incoming_object) and
      CustomObject.authorized?(stored_object, actor) and
      CustomObject.authorized?(incoming_object, actor)
  end

  defp apply_reused_flohmarkt_update(
         activity,
         stored_object,
         incoming_object,
         message,
         meta
       ) do
    if CustomObject.same_flohmarkt_listing?(stored_object.data, incoming_object) do
      {:ok, activity, meta}
    else
      with {:ok, incoming_object} <-
             put_next_reused_update_timestamp(incoming_object, stored_object.data),
           update_message = Map.put(message, "object", incoming_object),
           transient_activity = %{activity | actor: message["actor"], data: update_message},
           update_meta =
             meta
             |> Keyword.put(:object_data, incoming_object)
             |> Keyword.put(:reused_create_activity_update, true),
           {:ok, _transient_activity, update_meta} <-
             side_effects().handle(transient_activity, update_meta) do
        {:ok, activity, update_meta}
      end
    end
  end

  defp lock_reused_update(object_id) do
    case Repo.query(
           "SELECT pg_advisory_xact_lock(hashtextextended($1, 0))",
           [object_id],
           Utils.query_timeout()
         ) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp put_next_reused_update_timestamp(incoming_object, stored_object) do
    timestamp = stored_object["updated"] || stored_object["published"]

    with timestamp when is_binary(timestamp) <- timestamp,
         {:ok, datetime, _offset} <- DateTime.from_iso8601(timestamp) do
      next_timestamp = datetime |> DateTime.add(1, :microsecond) |> DateTime.to_iso8601()
      {:ok, Map.put(incoming_object, "updated", next_timestamp)}
    else
      _invalid_timestamp -> {:error, :invalid_reused_update_timestamp}
    end
  end

  defp activity_object_id(object_id) when is_binary(object_id), do: object_id
  defp activity_object_id(%{"id" => object_id}) when is_binary(object_id), do: object_id
  defp activity_object_id(_object), do: nil

  defp maybe_skip_idempotent_create(%{"type" => "Create"} = message, meta) do
    with %{"id" => object_id} = incoming_object <- meta[:object_data],
         %Activity{} = activity <- Activity.get_create_by_object_ap_id(object_id),
         {:ok, upgraded?} <-
           maybe_upgrade_compatibility_object(object_id, incoming_object, message["actor"]) do
      {:ok, activity, maybe_refresh_upgraded_object(meta, object_id, upgraded?)}
    else
      {:error, _} = error -> error
      _ -> :continue
    end
  end

  defp maybe_skip_idempotent_create(_message, _meta), do: :continue

  #
  # ActivityPub stores interaction aggregates and editable content in the same
  # object JSON column. Peers can send an Update while a local Like, reaction,
  # or Undo is changing those aggregates. Serialize every transaction that can
  # mutate an object so each side effect reloads the committed winner instead
  # of writing an older snapshot over it. The same lock also preserves the
  # compatibility/native Create race handling described below.
  #
  @object_mutation_types ~w[
    Add Announce ChooseAnswer Create Delete EmojiReact Join Leave Like Lock Remove Update
  ]

  defp maybe_lock_mutated_object(%{"type" => "Undo"} = message, meta) do
    lock_mutated_objects(message, meta)
  end

  defp maybe_lock_mutated_object(%{"type" => type} = message, meta)
       when type in @object_mutation_types do
    lock_mutated_objects(message, meta)
  end

  defp maybe_lock_mutated_object(_message, _meta), do: :ok

  defp lock_mutated_objects(message, meta) do
    message
    |> mutation_lock_ids(meta)
    |> Enum.reduce_while(:ok, fn id, :ok ->
      case lock_object_id(id) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  # Creating/deleting a reply or quote also changes its target's counters.
  # Acquire that complete lock set in the same order before persisting activity
  # rows, otherwise a parent Delete can deadlock against the child's counters.
  # These are cached, validated references; this helper never fetches a peer.
  @doc false
  def mutation_lock_ids(message, meta) do
    id = mutated_object_id(message, meta)

    data =
      case message["type"] do
        type when type in ["Create", "Update"] ->
          meta[:object_data] || message["object"]

        "Delete" when is_binary(id) ->
          case Object.get_by_ap_id(id) do
            %Object{data: data} -> data
            _ -> %{}
          end

        _ ->
          %{}
      end

    related =
      if is_map(data),
        do: [object_id(data["inReplyTo"]), object_id(data["quoteUrl"])],
        else: []

    [id | related]
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp mutated_object_id(%{"type" => type, "object" => object}, meta)
       when type in ["Create", "Update"] do
    object_id(meta[:object_data]) || object_id(object)
  end

  defp mutated_object_id(%{"type" => "Undo", "object" => activity_id}, _meta)
       when is_binary(activity_id) do
    case Activity.get_by_ap_id(activity_id) do
      %Activity{data: %{"object" => object}} -> object_id(object)
      _ -> nil
    end
  end

  defp mutated_object_id(%{"type" => "Undo", "object" => activity}, _meta)
       when is_map(activity) do
    object_id(activity["object"])
  end

  defp mutated_object_id(%{"object" => object}, _meta), do: object_id(object)
  defp mutated_object_id(_message, _meta), do: nil

  defp object_id(%{"id" => object_id}) when is_binary(object_id), do: object_id
  defp object_id(object_id) when is_binary(object_id), do: object_id
  defp object_id(_object), do: nil

  defp lock_object_id(object_id) when is_binary(object_id) do
    case Repo.query(
           "SELECT pg_advisory_xact_lock(hashtextextended($1, 0))",
           [object_id],
           Utils.query_timeout()
         ) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp lock_object_id(_object_id), do: :ok

  defp maybe_upgrade_compatibility_object(object_id, incoming_object, actor) do
    with %Object{} = stored_object <- Object.get_by_ap_id(object_id),
         {:ok, _object, upgraded?} <-
           Object.Updater.do_custom_compatibility_upgrade(stored_object, incoming_object, actor) do
      {:ok, upgraded?}
    else
      nil -> {:ok, false}
      {:error, _} = error -> error
      _ -> {:ok, false}
    end
  end

  defp maybe_refresh_upgraded_object(meta, object_id, true) do
    object_ids = Keyword.get(meta, :object_cache_refreshes, [])
    Keyword.put(meta, :object_cache_refreshes, Enum.uniq([object_id | object_ids]))
  end

  defp maybe_refresh_upgraded_object(meta, _object_id, false), do: meta

  #
  # Compatibility and native forms can reach separate inbox workers at the
  # same time. Both workers may pass the pre-persistence idempotence check
  # before one transaction wins the activity and object uniqueness races.
  # The Create side effect persists its embedded object through this pipeline
  # again, so the upgrade must cover both the outer Activity and the Object
  # returned by that nested persistence operation.
  #
  defp maybe_upgrade_persisted_object(
         %Activity{data: %{"type" => "Create"} = data} = activity,
         meta
       ) do
    with %{"id" => object_id} = incoming_object <- meta[:object_data],
         {:ok, upgraded?} <-
           maybe_upgrade_compatibility_object(object_id, incoming_object, data["actor"]) do
      {:ok, activity, maybe_refresh_upgraded_object(meta, object_id, upgraded?)}
    else
      {:error, _} = error -> error
      _ -> {:ok, activity, meta}
    end
  end

  defp maybe_upgrade_persisted_object(%Object{} = object, meta) do
    with %{"id" => object_id} = incoming_object <- meta[:object_data],
         true <- object.data["id"] == object_id,
         actor when is_binary(actor) <- meta[:activity_actor],
         {:ok, upgraded_object, upgraded?} <-
           Object.Updater.do_custom_compatibility_upgrade(object, incoming_object, actor) do
      {:ok, upgraded_object, maybe_refresh_upgraded_object(meta, object_id, upgraded?)}
    else
      {:error, _} = error -> error
      _ -> {:ok, object, meta}
    end
  end

  defp maybe_upgrade_persisted_object(message, meta), do: {:ok, message, meta}

  defp maybe_skip_persisted_duplicate(%Activity{} = activity, meta) do
    clean_meta = Keyword.delete(meta, :activity_inserted)

    case meta[:activity_inserted] do
      false ->
        {:ok, activity, clean_meta}

      true ->
        {:continue, Keyword.put(clean_meta, :allow_untimestamped_update, true)}

      _ ->
        {:continue, clean_meta}
    end
  end

  defp maybe_skip_persisted_duplicate(_message, meta) do
    {:continue, Keyword.delete(meta, :activity_inserted)}
  end

  defp maybe_skip_idempotent_delete(meta) do
    case Keyword.get(meta, :delete_target) do
      %{state: :tombstone_duplicate, existing_delete: %Activity{} = activity} ->
        {:ok, activity, meta}

      _ ->
        :continue
    end
  end

  defp maybe_handle_standard_side_effects(message, meta) do
    if SpecializedSideEffects.specialized?(message) do
      {:ok, message, meta}
    else
      side_effects().handle(message, meta)
    end
  end

  defp maybe_federate(%Object{}, _), do: {:ok, :not_federated}

  defp maybe_federate(%Activity{} = activity, meta) do
    with {:ok, local} <- Keyword.fetch(meta, :local) do
      do_not_federate = meta[:do_not_federate] || !config().get([:instance, :federating])

      if !do_not_federate and local and not Visibility.is_local_public?(activity) do
        activity
        |> federation_activity(meta)
        |> publish_federation()
      else
        {:ok, :not_federated}
      end
    else
      _e -> {:error, :badarg}
    end
  end

  defp federation_activity(activity, meta) do
    if object = Keyword.get(meta, :object_data) do
      %{activity | data: Map.put(activity.data, "object", object)}
    else
      activity
    end
  end

  defp publish_federation(activity) do
    case federator().publish(activity) do
      :ok -> {:ok, :federated}
      {:ok, :federation_disabled} -> {:ok, :not_federated}
      {:ok, _job} -> {:ok, :federated}
      {:error, reason} -> {:error, {:federation_enqueue_failed, reason}}
      result -> {:error, {:invalid_federation_enqueue_result, result}}
    end
  end
end

# End of pipeline.ex.
