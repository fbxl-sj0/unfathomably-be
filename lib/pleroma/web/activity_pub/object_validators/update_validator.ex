# Unfathomably BE
#
# File: update_validator.ex
# Purpose: Validate ActivityPub Update ownership and immutable references.
# Responsibilities: Separate actor-profile identity from object ownership checks.
# This file intentionally does NOT contain object persistence or Update side effects.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator do
  use Ecto.Schema

  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.Object
  alias Pleroma.Object.Containment
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActorProfile
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations

  import Ecto.Changeset
  require Pleroma.Constants

  @primary_key false

  embedded_schema do
    quote do
      unquote do
        import Elixir.Pleroma.Web.ActivityPub.ObjectValidators.CommonFields
        message_fields()
      end
    end

    field(:actor, ObjectValidators.ObjectID)
    # Envelope clocks belong to the activity, not its wrapped object's edit.
    field(:published, ObjectValidators.DateTime)
    field(:updated, ObjectValidators.DateTime)
    # In this case, we save the full object in this activity instead of just a
    # reference, so we can always see what was actually changed by this.
    field(:object, :map)
  end

  def cast_data(data) do
    %__MODULE__{}
    |> cast(data, __schema__(:fields))
  end

  defp validate_data(cng, meta) do
    cng
    |> validate_required([:id, :type, :actor, :to, :cc, :object])
    |> validate_inclusion(:type, ["Update"])
    |> CommonValidations.validate_actor_presence()
    |> validate_actor_profile_identity()
    |> validate_updating_rights(meta)
    |> validate_immutable_reply_target()
    |> validate_immutable_quote_target()
  end

  def cast_and_validate(data, meta \\ []) do
    data
    |> cast_data
    |> validate_data(meta)
  end

  def validate_updating_rights(cng, meta) do
    if meta[:local] do
      validate_updating_rights_local(cng)
    else
      validate_updating_rights_remote(cng, meta)
    end
  end

  # Read visibility is not edit ownership. In particular, Object.authorize_access
  # intentionally lets anybody read legacy actorless objects. A local mutation
  # instead needs a known persisted owner on both sides of the Update.
  def validate_updating_rights_local(cng) do
    actor = get_field(cng, :actor)
    incoming = get_field(cng, :object)

    with true <- is_map(incoming),
         %User{id: id} <- User.get_cached_by_ap_id(actor),
         true <- not is_nil(id),
         %User{local: true, is_active: true} = user <- User.get_by_id(id) do
      if {:ok, actor} == ObjectValidators.ObjectID.cast(incoming) do
        cng
      else
        validate_local_object_update(cng, incoming, user)
      end
    else
      _ -> add_error(cng, :object, "Can't be updated by this actor")
    end
  end

  defp validate_local_object_update(cng, incoming, user) do
    with %Object{data: original} <- Object.normalize(incoming, fetch: false),
         false <- original["type"] == "Tombstone",
         true <- local_object_owner?(original, user),
         true <- incoming_local_owner?(original, incoming, user),
         true <- compatible_local_type?(original["type"], incoming["type"]),
         true <- unchanged_local_destination?(original, incoming),
         true <- unchanged_local_group_destinations?(cng, original, incoming) do
      cng
    else
      _ -> add_error(cng, :object, "Can't be updated by this actor")
    end
  end

  defp local_object_owner?(object, %User{id: id}) do
    with {:ok, author} <-
           ObjectValidators.ObjectID.cast(object["actor"] || object["attributedTo"]),
         %User{id: ^id} <- User.get_cached_by_ap_id(author) do
      true
    else
      _ -> false
    end
  end

  defp incoming_local_owner?(original, incoming, user) do
    # A matching actor must not mask a conflicting attribution. Resolve each
    # supplied identity to the persisted owner, retaining same-owner aliases
    # and legacy null fields only when they were already null in storage.
    Enum.all?(["actor", "attributedTo"], fn key ->
      case Map.fetch(incoming, key) do
        :error ->
          true

        {:ok, nil} ->
          is_nil(original[key])

        {:ok, references} when key == "attributedTo" and is_list(references) ->
          references != [] and
            Enum.all?(references, &local_object_owner?(%{"actor" => &1}, user))

        {:ok, reference} ->
          local_object_owner?(%{"actor" => reference}, user)
      end
    end)
  end

  # Adding/removing a normal status poll is supported. Other type changes must
  # go through their destination's native creator, not an existing Note's edit
  # permission. An omitted type supports partial C2S updates without recasting.
  defp compatible_local_type?(_original, nil), do: true
  defp compatible_local_type?(type, type), do: true

  defp compatible_local_type?(original, incoming),
    do: original in ["Note", "Question"] and incoming in ["Note", "Question"]

  defp unchanged_local_destination?(original, incoming) do
    fields =
      [
        "audience",
        "library",
        "https://unfathomably.social/ns#family",
        "https://unfathomably.social/ns#kind"
      ]

    # A Ticket edit is not a project/issue-tracker move. These parent links can
    # name repository objects rather than Group actors, including uncached IDs.
    fields =
      if original["type"] in ["Ticket", "Issue", "Patch", "MergeRequest"] do
        fields ++ ~w[context target partOf repository project]
      else
        fields
      end

    Enum.all?(
      fields,
      fn key ->
        not Map.has_key?(incoming, key) or same_local_identity?(original[key], incoming[key])
      end
    )
  end

  defp unchanged_local_group_destinations?(cng, original, incoming) do
    original_groups = original |> Addressing.addressed_group_ap_ids() |> MapSet.new()

    proposed = %{
      "to" => get_field(cng, :to),
      "cc" => get_field(cng, :cc),
      "audience" => get_field(cng, :audience),
      "object" => Map.merge(original, incoming)
    }

    # People and unresolved delivery addresses remain ordinary recipients.
    # This shares actual cached Group classification with routing, not host or
    # software-name guesses. Removal is allowed; a new destination is not.
    proposed
    |> Addressing.destination_group_ap_ids()
    |> MapSet.new()
    |> MapSet.subset?(original_groups)
  end

  defp same_local_identity?(left, right) do
    case {ObjectValidators.ObjectID.cast(left), ObjectValidators.ObjectID.cast(right)} do
      {{:ok, left_id}, {:ok, right_id}} -> left_id == right_id
      _ -> left == right
    end
  end

  # For remote Updates, verify the Actor is the same.
  def validate_updating_rights_remote(cng, meta \\ []) do
    with actor = get_field(cng, :actor),
         object = get_field(cng, :object),
         {:ok, object_id} <- ObjectValidators.ObjectID.cast(object),
         entity <-
           Object.normalize(object_id, fetch: false) || User.get_cached_by_ap_id(object_id) do
      case entity do
        %Object{data: %{"type" => "Tombstone"}} ->
          add_error(cng, :object, "Deleted object can't be updated")

        %Object{} ->
          authorized? =
            cond do
              CustomObject.custom_object?(entity.data) ->
                CustomObject.authorized?(entity.data, actor) and
                  CustomObject.authorized?(object, actor)

              object_actor_matches?(entity.data, actor) ->
                object_actor_matches?(object, actor)

              true ->
                verified_video_editor?(entity, object, actor, meta[:canonical_video_object])
            end

          if authorized? do
            cng
          else
            add_error(cng, :object, "Can't be updated by this actor")
          end

        %User{} ->
          if actor == entity.ap_id do
            cng
          else
            add_error(cng, :object, "Can't be updated by this actor")
          end

        nil ->
          validate_unknown_object_update(cng, actor, object)

        _ ->
          add_error(cng, :object, "Update is neither for Object or Actor")
      end
    else
      _e ->
        add_error(cng, :object, "Can't be updated by this actor")
    end
  end

  defp validate_unknown_object_update(cng, actor, %{} = object) do
    with true <-
           (CustomObject.custom_object?(object) and CustomObject.authorized?(object, actor)) or
             object_actor_matches?(object, actor),
         :ok <- validate_object_actor_origin(object, actor),
         true <- recent_unknown_update?(object) do
      cng
    else
      _ -> add_error(cng, :object, "Unknown or stale object can't be updated")
    end
  end

  defp validate_unknown_object_update(cng, _actor, _object) do
    add_error(cng, :object, "Unknown object can't be updated")
  end

  defp object_actor_matches?(object, actor) do
    [object["actor"] | List.wrap(object["attributedTo"])]
    |> Enum.any?(fn object_actor ->
      match?({:ok, ^actor}, ObjectValidators.ObjectID.cast(object_actor))
    end)
  end

  # A fetched PeerTube video uses its channel as its local actor, while the
  # origin can credit the uploading Person as an additional editor. The signed
  # Update's own attribution is not proof: only the current public origin
  # object may add that Person to the stored channel's authority set.
  defp verified_video_editor?(%Object{data: stored}, incoming, editor, canonical) do
    with %{"id" => id, "type" => "Video", "actor" => group}
         when is_binary(id) and is_binary(group) <- stored,
         %{"id" => ^id, "type" => "Video"} <- incoming,
         %{"id" => ^id, "type" => "Video"} <- canonical,
         true <- group != editor,
         %User{actor_type: "Group"} <- User.get_cached_by_ap_id(group),
         :ok <- validate_object_actor_origin(stored, editor),
         :ok <- validate_object_actor_origin(stored, group),
         true <- object_actor_matches?(incoming, editor),
         true <- object_actor_matches?(canonical, editor),
         true <- object_actor_matches?(canonical, group),
         true <- public_video?(incoming) and public_video?(canonical) do
      true
    else
      _ -> false
    end
  end

  defp public_video?(object) do
    Pleroma.Constants.as_public() in (List.wrap(object["to"]) ++ List.wrap(object["cc"]))
  end

  # An unknown object has no stored ownership record to consult. Requiring its
  # canonical identifier to remain on the signing actor's host prevents a
  # valid remote actor from claiming an object URL owned by another server.
  defp validate_object_actor_origin(%{"id" => object_id}, actor)
       when is_binary(object_id) and is_binary(actor) do
    Containment.contain_origin(object_id, %{"actor" => actor})
  end

  defp validate_object_actor_origin(_object, _actor), do: :error

  defp recent_unknown_update?(object) do
    timestamp = object["updated"] || object["published"]

    with timestamp when is_binary(timestamp) <- timestamp,
         {:ok, datetime, _offset} <- DateTime.from_iso8601(timestamp),
         age <- DateTime.diff(DateTime.utc_now(), datetime, :second) do
      age >= -3600 and age <= 86_400
    else
      _ -> false
    end
  end

  # Moving an existing object to another parent changes conversation topology,
  # visibility assumptions, and notification context. It is not an edit, even
  # when the same actor still owns the object. Missing inReplyTo remains valid
  # for partial actor updates and for peers that omit unchanged properties.
  defp validate_immutable_reply_target(cng) do
    with object when is_map(object) <- get_field(cng, :object),
         true <- Map.has_key?(object, "inReplyTo"),
         {:ok, object_id} <- ObjectValidators.ObjectID.cast(object),
         %Object{} = original <- Object.normalize(object_id, fetch: false),
         false <- same_reply_target?(object["inReplyTo"], original.data["inReplyTo"]) do
      add_error(cng, :object, "inReplyTo can't be changed")
    else
      _ -> cng
    end
  end

  defp same_reply_target?(nil, nil), do: true

  defp same_reply_target?(incoming, original) do
    case {
      ObjectValidators.ObjectID.cast(incoming),
      ObjectValidators.ObjectID.cast(original)
    } do
      {{:ok, id}, {:ok, id}} -> true
      _ -> false
    end
  end

  # Status updates deliberately omit quoteUrl from the mutable field list.
  # An explicit null withdraws a quote; a different non-null target would
  # bypass the stored quote authorization and must remain a new post instead.
  defp validate_immutable_quote_target(cng) do
    with object when is_map(object) <- get_field(cng, :object),
         true <- Map.has_key?(object, "quoteUrl"),
         {:ok, object_id} <- ObjectValidators.ObjectID.cast(object),
         %Object{} = original <- Object.normalize(object_id, fetch: false),
         false <-
           is_nil(object["quoteUrl"]) or
             same_reply_target?(object["quoteUrl"], original.data["quoteUrl"]) do
      add_error(cng, :object, "quoteUrl can't be changed")
    else
      _ -> cng
    end
  end

  # Profile identity is not delegated by a shared host or an attributedTo claim.
  # Share classification with persistence so specialized actors and type arrays
  # cannot take a less restrictive path after this validation succeeds.
  defp validate_actor_profile_identity(cng) do
    case get_field(cng, :object) do
      %{} = object ->
        if ActorProfile.profile?(object) and
             not ActorProfile.owned_by?(object, get_field(cng, :actor)) do
          add_error(cng, :object, "Actor profile id must match the updating actor")
        else
          cng
        end

      _ ->
        cng
    end
  end
end

# end of update_validator.ex
