# Project: Unfathomably BE
# File: group_vote_policy.ex
# Purpose: Enforce the vote policy selected by a group.
# Responsibilities: Resolve vote targets and check local/subscriber restrictions.
# Does not change policy settings, fetch remote objects or restrict vote removal.

defmodule Pleroma.GroupVotePolicy do
  alias Pleroma.GroupMembership
  alias Pleroma.GroupVoteSettings
  alias Pleroma.Object
  alias Pleroma.User

  @moduledoc """
  Evaluate the community vote modes used by Lemmy-compatible group settings.

  Missing settings retain the existing permissive behavior. Unknown configured
  values fail closed so a malformed policy cannot silently enable voting.
  """

  @default_mode "all"

  @vote_fields %{
    {:post, :upvote} => :post_upvotes,
    {:post, :downvote} => :post_downvotes,
    {:comment, :upvote} => :comment_upvotes,
    {:comment, :downvote} => :comment_downvotes
  }

  @doc """
  Return whether a vote is permitted by the group's configured mode.

  `is_local` describes the voting actor. `is_subscribed` is true only for an
  accepted community follow, not a pending request. A missing policy row or
  field defaults to `all` to preserve behavior for existing groups.
  """
  @spec allows_vote?(map() | nil, :post | :comment, :upvote | :downvote, boolean(), boolean()) ::
          boolean()
  def allows_vote?(settings, object_type, direction, is_local, is_subscribed)
      when is_boolean(is_local) and is_boolean(is_subscribed) do
    case Map.fetch(@vote_fields, {object_type, direction}) do
      {:ok, field} ->
        settings
        |> setting_value(field)
        |> allows_mode?(is_local, is_subscribed)

      :error ->
        false
    end
  end

  def allows_vote?(_settings, _object_type, _direction, _is_local, _is_subscribed), do: false

  @doc """
  Enforce a group's vote policy for a Like or Dislike before it is persisted.

  Only cached target objects are inspected. Ordinary account posts and votes
  whose target cannot be resolved to a group retain the existing behavior.
  Undo activities are intentionally unaffected so a user can always remove a
  vote after a moderator changes a policy.
  """
  @spec check_activity(map(), keyword()) :: :ok | {:reject, term()}
  def check_activity(%{"type" => "Like"} = activity, meta) when is_list(meta),
    do: check_vote_activity(activity, meta, :upvote)

  def check_activity(%{"type" => "Dislike"} = activity, meta) when is_list(meta),
    do: check_vote_activity(activity, meta, :downvote)

  # The ActivityPub transmogrifier rewrites Dislike into EmojiReact with a
  # thumbs-down payload before this pipeline runs. Keep that wire behavior
  # subject to the same group policy as an unnormalized Dislike.
  def check_activity(%{"type" => "EmojiReact", "content" => "👎"} = activity, meta)
      when is_list(meta),
      do: check_vote_activity(activity, meta, :downvote)

  def check_activity(
        %{"type" => "EmojiReact", "_pleroma_reaction_type" => "Dislike"} = activity,
        meta
      )
      when is_list(meta),
      do: check_vote_activity(activity, meta, :downvote)

  def check_activity(_activity, _meta), do: :ok

  defp check_vote_activity(activity, meta, direction) do
    case vote_object_data(activity, meta) do
      %{} = object_data ->
        object_type = if is_nil(Map.get(object_data, "inReplyTo")), do: :post, else: :comment
        voter = vote_actor(activity, meta)

        object_data
        |> group_ids()
        |> Enum.uniq()
        |> Enum.reduce_while(:ok, fn group_id, :ok ->
          case resolve_group(group_id) do
            %User{actor_type: "Group"} = group ->
              relationship = GroupMembership.relationship(voter, group)
              settings = GroupVoteSettings.get(group)

              if allows_vote?(
                   settings,
                   object_type,
                   direction,
                   match?(%User{local: true}, voter),
                   Map.get(relationship, :member, false)
                 ) do
                {:cont, :ok}
              else
                {:halt, {:reject, {:group_vote_restricted, group.ap_id}}}
              end

            _other ->
              {:cont, :ok}
          end
        end)

      _other ->
        :ok
    end
  end

  defp vote_object_data(activity, meta) do
    case Keyword.get(meta, :object_data) do
      %Object{data: data} -> data
      data when is_map(data) -> data
      _other -> resolve_vote_object(Map.get(activity, "object"))
    end
  end

  defp resolve_vote_object(%Object{data: data}), do: data

  defp resolve_vote_object(%{"id" => id} = object) when is_binary(id) do
    case Object.normalize(id, fetch: false) do
      %Object{data: data} -> data
      _other -> object
    end
  end

  defp resolve_vote_object(id) when is_binary(id) do
    case Object.normalize(id, fetch: false) do
      %Object{data: data} -> data
      _other -> nil
    end
  end

  defp resolve_vote_object(object) when is_map(object), do: object
  defp resolve_vote_object(_object), do: nil

  defp vote_actor(activity, meta) do
    case Keyword.get(meta, :activity_actor) do
      %User{} = actor ->
        actor

      _other ->
        case actor_ap_id(Map.get(activity, "actor")) do
          id when is_binary(id) -> User.get_cached_by_ap_id(id) || User.get_by_ap_id(id)
          _ -> nil
        end
    end
  end

  defp actor_ap_id(id) when is_binary(id), do: id
  defp actor_ap_id(%{"id" => id}) when is_binary(id), do: id
  defp actor_ap_id(%{"@id" => id}) when is_binary(id), do: id
  defp actor_ap_id(_actor), do: nil

  defp resolve_group(id) do
    User.get_cached_by_ap_id(id) || User.get_by_ap_id(id)
  end

  defp group_ids(%{} = object_data) do
    ["to", "cc", "audience", "attributedTo"]
    |> Enum.flat_map(&target_ids(Map.get(object_data, &1)))
  end

  defp target_ids(id) when is_binary(id), do: [id]
  defp target_ids(%{"id" => id}) when is_binary(id), do: [id]
  defp target_ids(%{"@id" => id}) when is_binary(id), do: [id]
  defp target_ids(values) when is_list(values), do: Enum.flat_map(values, &target_ids/1)
  defp target_ids(_value), do: []

  defp setting_value(nil, _field), do: @default_mode

  defp setting_value(settings, field) when is_map(settings) do
    Map.get(settings, field, @default_mode)
  end

  defp setting_value(_settings, _field), do: :invalid

  defp allows_mode?(mode, _is_local, _is_subscribed)
       when mode in [:all, "all"],
       do: true

  defp allows_mode?(mode, is_local, _is_subscribed) when mode in [:local, "local"],
    do: is_local

  defp allows_mode?(mode, _is_local, is_subscribed)
       when mode in [:subscribed, "subscribed"],
       do: is_subscribed

  defp allows_mode?(mode, _is_local, _is_subscribed) when mode in [:disabled, "disabled"],
    do: false

  defp allows_mode?(_mode, _is_local, _is_subscribed), do: false
end

# end of group_vote_policy.ex
