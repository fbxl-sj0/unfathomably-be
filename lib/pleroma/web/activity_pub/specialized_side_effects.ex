# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.SpecializedSideEffects do
  @moduledoc """
  Applies validated state transitions that are not part of core ActivityPub.

  Keeping these transitions outside the generic side-effect module prevents a
  specialized activity from accidentally inheriting Like, Announce, or Undo
  behavior merely because its wire shape resembles one of those activities.
  """

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.AcceptedAnswer
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Workers.UserRefreshWorker

  def handle(%Activity{data: %{"type" => "ChooseAnswer"} = data} = activity, meta) do
    with {:ok, _answer} <- AcceptedAnswer.apply(data, true) do
      {:ok, activity, meta}
    end
  end

  def handle(%Activity{data: %{"type" => "Undo"} = data} = activity, meta) do
    case choose_answer_data(data["object"]) do
      %{"type" => "ChooseAnswer"} = choice ->
        with {:ok, _answer} <- AcceptedAnswer.apply(choice, false) do
          {:ok, activity, meta}
        end

      _other_activity ->
        with :ok <- maybe_refresh_deleted_remote_actor(data) do
          {:ok, activity, meta}
        end
    end
  end

  # Smithereen creates the authoritative BoardTopic only after accepting a
  # person's TopicCreationRequest. Its firstComment then identifies the local
  # Note that opened the topic. Preserve that signed relationship on the Note
  # so later replies can target the board collection rather than being treated
  # as unrelated wall posts. A topic may only annotate a matching author-owned
  # Note that was already addressed to the controlling Group.
  def handle(%Object{data: data} = object, meta) do
    case maybe_link_board_topic_opener(data) do
      :ok -> {:ok, object, meta}
      {:error, reason} -> {:error, reason}
    end
  end

  def handle(activity, meta), do: {:ok, activity, meta}

  def specialized?(%Activity{data: %{"type" => "ChooseAnswer"}}), do: true

  def specialized?(%Activity{data: %{"type" => "Undo"} = data}) do
    match?(%{"type" => "ChooseAnswer"}, choose_answer_data(data["object"])) or
      not is_nil(undo_delete_remote_actor_ap_id(data))
  end

  def specialized?(_activity), do: false

  defp maybe_refresh_deleted_remote_actor(data) do
    case undo_delete_remote_actor_ap_id(data) do
      ap_id when is_binary(ap_id) ->
        case Oban.insert(UserRefreshWorker.new(%{"op" => "refresh", "ap_id" => ap_id})) do
          {:ok, _job} -> :ok
          {:error, reason} -> {:error, {:actor_refresh_enqueue_failed, reason}}
        end

      _no_remote_actor_restore ->
        :ok
    end
  end

  # Trust the stored Delete and its actor, then let the normal remote fetch
  # decide whether the origin has really restored this actor. The Undo payload
  # alone must never reactivate a cached remote account.
  defp undo_delete_remote_actor_ap_id(%{"actor" => undo_actor, "object" => object})
       when is_binary(undo_actor) do
    with %Activity{
           data: %{"type" => "Delete", "actor" => ^undo_actor, "object" => deleted_object}
         } <- undo_activity(object),
         target_ap_id when target_ap_id == undo_actor <- activity_object_ap_id(deleted_object),
         %User{local: false, is_active: false} <- User.get_cached_by_ap_id(target_ap_id) do
      target_ap_id
    else
      _not_a_restorable_remote_actor -> nil
    end
  end

  defp undo_delete_remote_actor_ap_id(_data), do: nil

  defp undo_activity(%{"id" => activity_id}) when is_binary(activity_id),
    do: undo_activity(activity_id)

  defp undo_activity(activity_id) when is_binary(activity_id),
    do: Activity.get_by_ap_id(activity_id)

  defp undo_activity(_object), do: nil

  defp activity_object_ap_id(%{"id" => ap_id}) when is_binary(ap_id), do: ap_id
  defp activity_object_ap_id(ap_id) when is_binary(ap_id), do: ap_id
  defp activity_object_ap_id(_object), do: nil

  defp maybe_link_board_topic_opener(%{
         "type" => type,
         "id" => topic_id,
         "attributedTo" => group_id,
         "author" => author_id,
         "firstComment" => first_comment_id
       })
       when is_binary(topic_id) and is_binary(group_id) and is_binary(author_id) and
              is_binary(first_comment_id) do
    if CustomObject.short_type(type) == "BoardTopic" do
      link_board_topic_opener(topic_id, group_id, author_id, first_comment_id)
    else
      :ok
    end
  end

  defp maybe_link_board_topic_opener(_data), do: :ok

  defp link_board_topic_opener(topic_id, group_id, author_id, first_comment_id) do
    with %Object{data: opener_data} = opener <- Object.get_by_ap_id(first_comment_id),
         "Note" <- CustomObject.short_type(opener_data["type"]),
         ^author_id <- reference_id(opener_data["actor"] || opener_data["attributedTo"]),
         true <- addressed_to?(opener_data, group_id),
         :ok <- compatible_topic_target?(opener_data["target"], topic_id, group_id) do
      target = %{
        "attributedTo" => group_id,
        "id" => topic_id,
        "type" => "BoardTopic"
      }

      updated_data =
        opener_data
        |> Map.put("target", target)
        |> Map.update("to", [group_id], fn recipients ->
          Enum.uniq(List.wrap(recipients) ++ [group_id])
        end)

      opener
      |> Object.change(%{data: updated_data})
      |> Object.update_and_set_cache()
      |> case do
        {:ok, _opener} -> :ok
        {:error, reason} -> {:error, reason}
      end
    else
      _unrelated_or_unknown_opener -> :ok
    end
  end

  defp compatible_topic_target?(nil, _topic_id, _group_id), do: :ok

  defp compatible_topic_target?(target, topic_id, group_id) do
    if reference_id(target) in [topic_id, group_id], do: :ok, else: :different_topic
  end

  defp addressed_to?(object, actor_id) do
    object
    |> Map.take(["to", "cc", "audience"])
    |> Map.values()
    |> List.flatten()
    |> Enum.any?(&(reference_id(&1) == actor_id))
  end

  defp reference_id(value) when is_binary(value), do: value
  defp reference_id(%{"id" => id}) when is_binary(id), do: id
  defp reference_id(_value), do: nil

  defp choose_answer_data(%{"type" => "ChooseAnswer"} = choice), do: choice

  defp choose_answer_data(activity_id) when is_binary(activity_id) do
    case Activity.get_by_ap_id(activity_id) do
      %Activity{data: %{"type" => "ChooseAnswer"} = choice} -> choice
      _activity -> nil
    end
  end

  defp choose_answer_data(_object), do: nil
end

# end of specialized_side_effects.ex
