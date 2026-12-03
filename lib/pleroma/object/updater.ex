# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: updater.ex
# Purpose: Apply ordered edits and native representation upgrades to objects.
# Responsibilities: Preserve authority, edit history and cache ordering under a row lock.
# This file does not authenticate actors or fetch remote objects.

defmodule Pleroma.Object.Updater do
  require Pleroma.Constants

  alias Pleroma.Maps
  alias Pleroma.Object
  alias Pleroma.Object.PublicAudienceWithdrawal
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Workers.EventReminderWorker

  # ActivityPub Update objects frequently carry bookkeeping changes such as
  # refreshed tags, emoji maps, or generator metadata. Those changes still
  # need to be stored, but they must not make clients report that the author
  # edited the post or add a duplicate formerRepresentation.
  @meaningful_edit_fields ~w[
    source content summary sensitive attachment language startTime endTime joinMode
    location location_id location_provider name
  ]

  def update_content_fields(orig_object_data, updated_object) do
    Pleroma.Constants.status_updatable_fields()
    |> Enum.reduce(
      %{data: orig_object_data, edited: false, updated: false},
      fn field, %{data: data, edited: edited, updated: updated} ->
        changed? = Map.get(updated_object, field) != Map.get(orig_object_data, field)

        updated =
          updated or
            (field != "updated" and changed?)

        edited = edited or (field in @meaningful_edit_fields and changed?)

        data =
          if Map.has_key?(updated_object, field) do
            Map.put(data, field, updated_object[field])
          else
            Map.drop(data, [field])
          end

        %{data: data, edited: edited, updated: updated}
      end
    )
    |> update_event_status(orig_object_data, updated_object)
    |> update_standard_extension_fields(orig_object_data, updated_object)
    |> remove_explicitly_withdrawn_quote(updated_object)
    |> remove_explicitly_withdrawn_authorization(updated_object)
    |> PublicAudienceWithdrawal.narrow(orig_object_data, updated_object)
  end

  # A content-only edit can omit lifecycle metadata. It must not turn a
  # cancelled or postponed event back into an implicitly scheduled event.
  defp update_event_status(result, %{"type" => "Event"}, %{
         "type" => "Event",
         "eventStatus" => status
       })
       when is_binary(status) and status != "" do
    if result.data["eventStatus"] == status do
      result
    else
      %{result | data: Map.put(result.data, "eventStatus", status), edited: true, updated: true}
    end
  end

  defp update_event_status(result, _original, _incoming), do: result

  # A missing quote field can be a partial Update. Only an explicit null
  # withdraws the quoted target and the proof that belonged to that target.
  # An omitted stamp is a partial Update. Explicit null instead withdraws an
  # existing stamp; it must not fall back to permission-free legacy rendering.
  defp remove_explicitly_withdrawn_authorization(
         %{data: %{"quoteAuthorization" => stamp} = data} = result,
         %{"quoteAuthorization" => nil}
       )
       when is_binary(stamp) do
    next_data = data |> Map.delete("quoteAuthorization") |> Map.put("quoteState", "revoked")
    %{result | data: next_data, edited: true, updated: true}
  end

  defp remove_explicitly_withdrawn_authorization(result, _incoming), do: result

  defp remove_explicitly_withdrawn_quote(%{data: data} = result, %{"quoteUrl" => nil}) do
    cleaned =
      Map.drop(
        data,
        ~w[quoteUrl quoteUri quoteURL _misskey_quote quote quoteAuthorization quoteRequest]
      )

    changed? = cleaned != data

    %{
      result
      | data: cleaned,
        edited: result.edited or changed?,
        updated: result.updated or changed?
    }
  end

  defp remove_explicitly_withdrawn_quote(result, _incoming), do: result

  defp update_standard_extension_fields(result, original, incoming) do
    incoming_fields = CustomObject.standard_extension_fields(incoming)

    if incoming_fields == [] do
      result
    else
      original_fields = CustomObject.standard_extension_fields(original)
      fields = Enum.uniq(original_fields ++ incoming_fields)

      fields
      |> Enum.reduce(result, &replace_standard_extension(&1, &2, incoming))
      |> then(fn %{data: data} = result ->
        marker = incoming[CustomObject.internal_field()]
        next_data = Map.put(data, CustomObject.internal_field(), marker)
        %{result | data: next_data, updated: result.updated or next_data != data}
      end)
    end
  end

  defp replace_standard_extension(field, %{data: data} = result, incoming) do
    next_data =
      if Map.has_key?(incoming, field),
        do: Map.put(data, field, incoming[field]),
        else: Map.delete(data, field)

    changed? = next_data != data

    %{
      result
      | data: next_data,
        edited: result.edited or changed?,
        updated: result.updated or changed?
    }
  end

  defp preserve_edit_timestamp(updated_object, orig_object_data) do
    case Map.fetch(orig_object_data, "updated") do
      {:ok, timestamp} -> Map.put(updated_object, "updated", timestamp)
      :error -> Map.delete(updated_object, "updated")
    end
  end

  def maybe_history(object) do
    with history <- Map.get(object, "formerRepresentations"),
         true <- is_map(history),
         "OrderedCollection" <- Map.get(history, "type"),
         true <- is_list(Map.get(history, "orderedItems")),
         true <- is_integer(Map.get(history, "totalItems")) do
      history
    else
      _ -> nil
    end
  end

  def history_for(object) do
    with history when not is_nil(history) <- maybe_history(object) do
      history
    else
      _ -> history_skeleton()
    end
  end

  defp history_skeleton do
    %{
      "type" => "OrderedCollection",
      "totalItems" => 0,
      "orderedItems" => []
    }
  end

  def maybe_update_history(
        updated_object,
        orig_object_data,
        opts
      ) do
    updated = opts[:updated]
    use_history_in_new_object? = opts[:use_history_in_new_object?]

    if updated do
      # Put edit history
      # Note that we may have got the edit history by first fetching the object
      {new_history, used_history_in_new_object?} =
        with true <- use_history_in_new_object?,
             updated_history when not is_nil(updated_history) <- maybe_history(opts[:new_data]) do
          {updated_history, true}
        else
          _ ->
            history = history_for(orig_object_data)

            latest_history_item =
              orig_object_data
              |> Map.drop(["id", "formerRepresentations"])

            updated_history =
              history
              |> Map.put("orderedItems", [latest_history_item | history["orderedItems"]])
              |> Map.put("totalItems", history["totalItems"] + 1)

            {updated_history, false}
        end

      updated_object =
        updated_object
        |> Map.put("formerRepresentations", new_history)

      %{updated_object: updated_object, used_history_in_new_object?: used_history_in_new_object?}
    else
      %{updated_object: updated_object, used_history_in_new_object?: false}
    end
  end

  defp maybe_update_poll(to_be_updated, updated_object) do
    choice_key = fn
      %{"anyOf" => [_ | _]} -> "anyOf"
      %{"oneOf" => [_ | _]} -> "oneOf"
      _ -> nil
    end

    with true <- to_be_updated["type"] == "Question",
         key when not is_nil(key) <- choice_key.(updated_object),
         true <- key == choice_key.(to_be_updated),
         {:ok, orig_choices} <- comparable_poll_choices(to_be_updated[key]),
         {:ok, new_choices} <- comparable_poll_choices(updated_object[key]),
         true <- orig_choices == new_choices do
      # Choices are the same, but counts are different
      to_be_updated
      |> Map.put(key, updated_object[key])
      |> Maps.put_if_present("votersCount", updated_object["votersCount"])
    else
      # Choices (or vote type) have changed, do not allow this
      _ -> to_be_updated
    end
  end

  defp comparable_poll_choices(choices) when is_list(choices) do
    choices
    |> Enum.reduce_while({:ok, []}, fn
      %{} = choice, {:ok, acc} ->
        {:cont, {:ok, acc ++ [Map.drop(choice, ["replies"])]}}

      _choice, _acc ->
        {:halt, :error}
    end)
  end

  defp comparable_poll_choices(_), do: :error

  # This calculates the data to be sent as the object of an Update.
  # new_data's formerRepresentations is not considered.
  # formerRepresentations is added to the returned data.
  def make_update_object_data(original_data, new_data, date) do
    %{data: updated_data, edited: edited} =
      original_data
      |> update_content_fields(new_data)

    if edited do
      %{updated_object: updated_data} =
        updated_data
        |> maybe_update_history(original_data,
          updated: edited,
          use_history_in_new_object?: false
        )

      updated_data
      |> Map.put("updated", date)
    else
      updated_data
    end
  end

  # This calculates the data of the new Object from an Update.
  # new_data's formerRepresentations is considered.
  def make_new_object_data_from_update_object(original_data, new_data) do
    update_is_reasonable =
      with {_, updated} when not is_nil(updated) <- {:cur_updated, new_data["updated"]},
           {_, {:ok, updated_time, _}} <- {:cur_updated, DateTime.from_iso8601(updated)},
           {_, last_updated} when not is_nil(last_updated) <-
             {:last_updated, original_data["updated"] || original_data["published"]},
           {_, {:ok, last_updated_time, _}} <-
             {:last_updated, DateTime.from_iso8601(last_updated)},
           :gt <- DateTime.compare(updated_time, last_updated_time) do
        :update_everything
      else
        # only allow poll updates
        {:cur_updated, _} -> :no_content_update
        :eq -> :no_content_update
        # allow all updates
        {:last_updated, _} -> :update_everything
        # allow no updates
        _ -> false
      end

    %{
      updated_object: updated_data,
      used_history_in_new_object?: used_history_in_new_object?,
      updated: updated
    } =
      if update_is_reasonable == :update_everything do
        %{data: updated_data, edited: edited, updated: updated} =
          original_data
          |> update_content_fields(new_data)

        updated_data =
          if edited do
            updated_data
          else
            preserve_edit_timestamp(updated_data, original_data)
          end

        updated_data
        |> maybe_update_history(original_data,
          updated: edited,
          use_history_in_new_object?: true,
          new_data: new_data
        )
        |> Map.put(:updated, updated)
      else
        %{
          updated_object: original_data,
          used_history_in_new_object?: false,
          updated: false
        }
      end

    updated_data =
      if update_is_reasonable != false do
        updated_data
        |> maybe_update_poll(new_data)
      else
        updated_data
      end

    %{
      updated_data: updated_data,
      updated: updated,
      used_history_in_new_object?: used_history_in_new_object?
    }
  end

  def for_each_history_item(%{"orderedItems" => items} = history, _object, fun) do
    new_items =
      items
      |> Enum.map(fun)
      |> Enum.reduce_while(
        {:ok, []},
        fn
          {:ok, item}, {:ok, acc} -> {:cont, {:ok, acc ++ [item]}}
          e, _acc -> {:halt, e}
        end
      )

    case new_items do
      {:ok, items} -> {:ok, Map.put(history, "orderedItems", items)}
      e -> e
    end
  end

  def for_each_history_item(history, _, _) do
    {:ok, history}
  end

  def do_with_history(object, fun) do
    with history <- object["formerRepresentations"],
         object <- Map.drop(object, ["formerRepresentations"]),
         {_, {:ok, object}} <- {:main_body, fun.(object)},
         {_, {:ok, history}} <- {:history_items, for_each_history_item(history, object, fun)} do
      object =
        if history do
          Map.put(object, "formerRepresentations", history)
        else
          object
        end

      {:ok, object}
    else
      {:main_body, e} -> e
      {:history_items, e} -> e
    end
  end

  defp maybe_touch_changeset(changeset, true) do
    updated_at =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.truncate(:second)

    Ecto.Changeset.put_change(changeset, :updated_at, updated_at)
  end

  defp maybe_touch_changeset(changeset, _), do: changeset

  # Some specialist servers publish both a native object and a generic status
  # representation for the same canonical identifier. The generic copy can
  # carry a slightly newer timestamp even though it is not a semantic change of
  # type. Keep the richer representation while still accepting ordinary fields
  # such as corrected content from the compatibility copy.
  defp preserve_native_compatibility_representation(incoming, original) do
    actor = compatibility_actor(incoming) || compatibility_actor(original)

    if is_binary(actor) and CustomObject.compatibility_upgrade?(incoming, original, actor) do
      original
      |> CustomObject.standard_extension_fields()
      |> Enum.reduce(incoming, &put_missing_extension(&1, &2, original))
      |> Map.put("type", original["type"])
      |> Map.put(CustomObject.internal_field(), original[CustomObject.internal_field()])
    else
      incoming
    end
  end

  defp put_missing_extension(field, data, original) do
    if Map.has_key?(original, field),
      do: Map.put_new(data, field, original[field]),
      else: data
  end

  defp compatibility_actor(%{"actor" => actor}) when is_binary(actor), do: actor
  defp compatibility_actor(%{"attributedTo" => actor}) when is_binary(actor), do: actor

  defp compatibility_actor(%{"attributedTo" => [actor | _]}) when is_binary(actor),
    do: actor

  defp compatibility_actor(_data), do: nil

  # An Update is validated before side effects run, so its caller may hold an
  # object snapshot that became stale while another delivery was being
  # processed. Reloading the row under a PostgreSQL lock keeps timestamp
  # comparison and persistence in one serialized operation. Without this, an
  # older Update can overwrite a newer edit and produce duplicate edit events.
  defp persist_locked_update(orig_object, updated_object, touch_changeset?, opts) do
    Object.with_locked_object(orig_object, fn current_object ->
      updated_object =
        current_object.data
        |> maybe_advance_inherited_update_timestamp(updated_object, opts)
        |> preserve_native_compatibility_representation(current_object.data)
        |> then(&Object.apply_sensitive_override(current_object, &1))

      %{
        updated_data: updated_object_data,
        updated: updated,
        used_history_in_new_object?: used_history_in_new_object?
      } = make_new_object_data_from_update_object(current_object.data, updated_object)

      changeset =
        current_object
        |> Repo.preload(:hashtags)
        |> Object.change(%{data: updated_object_data})
        |> maybe_touch_changeset(touch_changeset?)

      with {:ok, new_object} <- persist_and_invalidate_cache(changeset) do
        {:ok, {new_object, updated, used_history_in_new_object?}}
      end
    end)
  end

  defp persist_and_invalidate_cache(changeset) do
    changeset =
      Ecto.Changeset.update_change(changeset, :data, fn current ->
        PublicAudienceWithdrawal.sanitize(changeset.data.data, current)
      end)

    with {:ok, new_object} <- Repo.update(changeset),
         :ok <- PublicAudienceWithdrawal.synchronize(changeset.data, new_object),
         {:ok, _} <- Object.invalid_object_cache(new_object),
         {:ok, _} <- Object.set_cache(new_object),
         :ok <- Pleroma.Activity.HTML.invalidate_cache_for_object(new_object) do
      {:ok, new_object}
    end
  end

  def do_update_and_invalidate_cache(orig_object, updated_object, touch_changeset? \\ false) do
    do_update_and_invalidate_cache(orig_object, updated_object, touch_changeset?, [])
  end

  def do_update_and_invalidate_cache(orig_object, updated_object, touch_changeset?, opts) do
    with {:ok, {new_object, updated, _used_history?}} <-
           persist_locked_update(orig_object, updated_object, touch_changeset?, opts) do
      # Persistence invalidates every Create alias, including history edits.
      EventReminderWorker.schedule_event_reminder(new_object)
      {:ok, new_object, updated}
    end
  end

  @doc """
  Applies an authority-checked update to an object from an unknown vocabulary.

  Extension fields are merged instead of passed through the status whitelist.
  Identity and authority fields remain anchored to the stored object so that a
  valid editor cannot use an Update to grant itself broader future authority.
  A newly inserted activity may use arrival order when its producer omits an
  `updated` timestamp but preserves the object's original `published` value.
  """
  def do_custom_update_and_invalidate_cache(orig_object, updated_object, opts \\ []) do
    orig_object
    |> Object.with_locked_object(fn current_object ->
      persist_custom_update(current_object, updated_object, opts)
    end)
    |> custom_update_result()
  end

  defp persist_custom_update(current_object, updated_object, opts) do
    original_data = current_object.data

    updated_object =
      original_data
      |> maybe_advance_inherited_update_timestamp(updated_object, opts)
      |> then(&Object.apply_sensitive_override(current_object, &1))

    ordered_update? =
      newer_update?(original_data, updated_object) or
        (opts[:allow_untimestamped] == true and
           compatible_untimestamped_update?(original_data, updated_object)) or
        (opts[:allow_unversioned] == true and
           compatible_unversioned_update?(original_data, updated_object))

    if ordered_update? do
      protected_fields = [
        "id",
        "type",
        "actor",
        "attributedTo",
        "owner",
        "lastEditedBy",
        "managedBy",
        CustomObject.internal_field()
      ]

      authority_data = Map.take(original_data, protected_fields)

      updated_data =
        original_data
        |> Map.merge(Map.drop(updated_object, protected_fields))
        |> Map.merge(authority_data)
        |> CustomObject.put_internal_metadata()

      changeset =
        current_object
        |> Repo.preload(:hashtags)
        |> Object.change(%{data: updated_data})
        |> maybe_touch_changeset(true)

      with {:ok, new_object} <- persist_and_invalidate_cache(changeset) do
        {:ok, {new_object, true}}
      end
    else
      {:ok, {current_object, false}}
    end
  end

  @doc """
  Replaces a compatibility status with its richer native representation.

  This path is only used for the same canonical object and does not create new
  timeline side effects. Existing internal counters and state survive because
  fields absent from the native representation remain anchored locally.
  """
  def do_custom_compatibility_upgrade(orig_object, incoming_object, actor) do
    orig_object
    |> Object.with_locked_object(fn current_object ->
      persist_compatibility_upgrade(current_object, incoming_object, actor)
    end)
    |> custom_update_result()
  end

  defp persist_compatibility_upgrade(current_object, incoming_object, actor) do
    if CustomObject.compatibility_upgrade?(current_object.data, incoming_object, actor) do
      upgraded_data =
        current_object.data
        |> Map.merge(incoming_object)
        |> CustomObject.put_internal_metadata()
        |> then(&Object.apply_sensitive_override(current_object, &1))

      changeset =
        current_object
        |> Repo.preload(:hashtags)
        |> Object.change(%{data: upgraded_data})
        |> maybe_touch_changeset(true)

      with {:ok, new_object} <- persist_and_invalidate_cache(changeset) do
        {:ok, {new_object, true}}
      end
    else
      {:ok, {current_object, false}}
    end
  end

  defp custom_update_result({:ok, {object, updated}}), do: {:ok, object, updated}
  defp custom_update_result({:error, _reason} = error), do: error

  defp newer_update?(original_data, updated_object) do
    with updated when is_binary(updated) <- updated_object["updated"],
         {:ok, updated_time, _offset} <- DateTime.from_iso8601(updated),
         previous when is_binary(previous) <-
           original_data["updated"] || original_data["published"],
         {:ok, previous_time, _offset} <- DateTime.from_iso8601(previous) do
      DateTime.compare(updated_time, previous_time) == :gt
    else
      _ -> false
    end
  end

  # Some producers put their version timestamp on the outer Update and use a
  # whole-second clock. Validation borrows that timestamp only for an existing,
  # authority-checked object. A second Update can validate before the first one
  # commits, so repeat the monotonic adjustment inside the object lock. This
  # preserves authenticated arrival order within one second without allowing an
  # Update from an older second to replace newer state.
  defp maybe_advance_inherited_update_timestamp(original_data, updated_object, opts) do
    if opts[:allow_inherited_timestamp_order] == true do
      previous = original_data["updated"] || original_data["published"]
      incoming = updated_object["updated"]

      with previous when is_binary(previous) <- previous,
           incoming when is_binary(incoming) <- incoming,
           {:ok, previous_time, _offset} <- DateTime.from_iso8601(previous),
           {:ok, incoming_time, _offset} <- DateTime.from_iso8601(incoming),
           true <- DateTime.compare(previous_time, incoming_time) in [:eq, :gt],
           true <-
             DateTime.truncate(previous_time, :second) ==
               DateTime.truncate(incoming_time, :second) do
        Map.put(
          updated_object,
          "updated",
          previous_time |> DateTime.add(1, :microsecond) |> DateTime.to_iso8601()
        )
      else
        _other -> updated_object
      end
    else
      updated_object
    end
  end

  defp compatible_untimestamped_update?(original_data, updated_object) do
    is_nil(updated_object["updated"]) and
      is_binary(original_data["published"]) and
      updated_object["published"] == original_data["published"] and
      updated_object["id"] == original_data["id"] and
      updated_object["type"] == original_data["type"]
  end

  # ActivityPods Pod resources do not carry ActivityStreams timestamps.  The
  # caller enables this only after a linked Update has passed existing-object,
  # actor-authority, same-origin, and fresh-activity checks.  Identity and type
  # still have to match here before arrival order may decide the update.
  defp compatible_unversioned_update?(original_data, updated_object) do
    is_nil(original_data["updated"]) and
      is_nil(original_data["published"]) and
      is_nil(updated_object["updated"]) and
      is_nil(updated_object["published"]) and
      updated_object["id"] == original_data["id"] and
      updated_object["type"] == original_data["type"]
  end
end

# end of updater.ex
