# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: lib/pleroma/web/activity_pub/group_posting_policy.ex
# Purpose: Enforce local moderator-only group posting on inbound activities.
# Responsibilities: Resolve local restricted groups addressed by Create objects
# and verify that the remote author is an active group manager.
# This file does not authorize local API posts or fetch unknown remote groups.
defmodule Pleroma.Web.ActivityPub.GroupPostingPolicy do
  import Ecto.Query

  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.User

  @doc """
  Reject remote Create activities targeting a local moderator-only group unless
  the resolved author is already an active owner or moderator of that group.
  """
  def check(%{"type" => "Create"} = activity, meta) when is_list(meta) do
    if Keyword.get(meta, :local, false) do
      :ok
    else
      check_remote_create(activity, meta)
    end
  end

  def check(_activity, _meta), do: :ok

  defp check_remote_create(activity, meta) do
    targets =
      [activity, Keyword.get(meta, :object_data) || Map.get(activity, "object")]
      |> Enum.flat_map(&group_target_ids/1)
      |> Enum.uniq()

    restricted_groups =
      User
      |> where(
        [group],
        group.local == true and group.actor_type == "Group" and
          group.posting_restricted_to_mods == true and group.ap_id in ^targets
      )
      |> Repo.all()

    if restricted_groups == [] do
      :ok
    else
      author = resolve_author(activity, meta)

      Enum.reduce_while(restricted_groups, :ok, fn group, :ok ->
        if match?(%User{}, author) and GroupMembership.manager?(author, group) do
          {:cont, :ok}
        else
          {:halt, {:reject, {:group_posting_restricted, group.ap_id}}}
        end
      end)
    end
  end

  defp resolve_author(activity, meta) do
    case Keyword.get(meta, :activity_actor) do
      %User{} = author ->
        author

      _ ->
        case Map.get(activity, "actor") do
          actor_id when is_binary(actor_id) ->
            User.get_cached_by_ap_id(actor_id) || User.get_by_ap_id(actor_id)

          _ ->
            nil
        end
    end
  end

  defp group_target_ids(%{} = object) do
    ["to", "cc", "audience", "attributedTo"]
    |> Enum.flat_map(&target_ids(Map.get(object, &1)))
  end

  defp group_target_ids(_object), do: []

  defp target_ids(value) when is_binary(value), do: [value]

  defp target_ids(%{"id" => id}) when is_binary(id), do: [id]
  defp target_ids(%{"@id" => id}) when is_binary(id), do: [id]

  defp target_ids(values) when is_list(values) do
    Enum.flat_map(values, &target_ids/1)
  end

  defp target_ids(_value), do: []
end

# End of lib/pleroma/web/activity_pub/group_posting_policy.ex.
