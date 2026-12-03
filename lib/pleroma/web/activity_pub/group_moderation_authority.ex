# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: group_moderation_authority.ex
# Purpose: Verify remote moderator membership from the group's own collection.
# Responsibilities: Bound collection reads and preserve exact origin/ID checks.
# This file does not authenticate transport or authorize an unrelated target.

defmodule Pleroma.Web.ActivityPub.GroupModerationAuthority do
  alias Pleroma.Object.Fetcher
  alias Pleroma.User

  @doc """
  Checks the current moderator collection advertised by a cached remote group.

  Callers must independently authenticate the group activity and establish that
  its target belongs to the group. Membership is not general author authority.
  """
  def moderator?(
        group_ap_id,
        actor_ap_id,
        fetcher \\ &Fetcher.fetch_and_contain_remote_collection_from_id/1
      )

  def moderator?(group_ap_id, actor_ap_id, fetcher)
      when is_binary(group_ap_id) and is_binary(actor_ap_id) and is_function(fetcher, 1) do
    with %User{local: false} <- User.get_cached_by_ap_id(actor_ap_id),
         %User{actor_type: "Group", local: false, attributed_to_address: collection_url} = group <-
           User.get_cached_by_ap_id(group_ap_id),
         true <-
           is_binary(collection_url) and
             same_origin?(group.ap_id, collection_url) and
             same_origin?(group.ap_id, actor_ap_id),
         {:ok, %{"type" => type} = collection} <-
           fetcher.(collection_url),
         true <- Map.get(collection, "id") in [nil, collection_url],
         true <- type in ["Collection", "OrderedCollection"],
         items when is_list(items) <-
           Map.get(collection, "orderedItems") || Map.get(collection, "items"),
         true <- length(Enum.take(items, 201)) <= 200 do
      # NodeBB's advertised endpoint has no collection ID and inlines actors.
      # Only this fetched same-origin collection can establish membership.
      Enum.any?(items, &(member_id(&1) == actor_ap_id))
    else
      _ -> false
    end
  end

  def moderator?(_group_ap_id, _actor_ap_id, _fetcher), do: false

  defp member_id(%{"id" => id}) when is_binary(id), do: id
  defp member_id(id) when is_binary(id), do: id
  defp member_id(_member), do: nil

  defp same_origin?(left, right) when is_binary(left) and is_binary(right) do
    with %URI{scheme: scheme, host: host, userinfo: nil} = left_uri <- URI.parse(left),
         %URI{scheme: ^scheme, host: right_host, userinfo: nil} = right_uri <- URI.parse(right),
         true <- scheme in ["http", "https"],
         true <- is_binary(host) and is_binary(right_host) do
      String.downcase(host) == String.downcase(right_host) and
        (left_uri.port || default_port(scheme)) == (right_uri.port || default_port(scheme))
    else
      _ -> false
    end
  rescue
    URI.Error -> false
  end

  defp same_origin?(_left, _right), do: false

  defp default_port("https"), do: 443
  defp default_port("http"), do: 80
end

# end of group_moderation_authority.ex
