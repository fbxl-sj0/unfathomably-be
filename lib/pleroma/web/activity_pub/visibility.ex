# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# credo:disable-for-this-file Credo.Check.Readability.PredicateFunctionNames

# File: visibility.ex
# Purpose: Apply native publication and audience visibility to stored messages.
# This file does not fetch actors or infer signature authority from visibility.

defmodule Pleroma.Web.ActivityPub.Visibility do
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  require Pleroma.Constants

  @spec is_public?(Object.t() | Activity.t() | map()) :: boolean()
  def is_public?(%Object{data: %{"type" => "Tombstone"}}), do: false
  def is_public?(%Object{data: data}), do: is_public?(data)
  def is_public?(%Activity{data: %{"type" => "Move"}}), do: true
  def is_public?(%Activity{data: data}), do: is_public?(data)
  def is_public?(%{"directMessage" => true}), do: false

  def is_public?(data) do
    Utils.label_in_message?(Pleroma.Constants.as_public(), data) or
      Utils.label_in_message?(Utils.as_local_public(), data)
  end

  def is_local_public?(%Object{data: data}), do: is_local_public?(data)
  def is_local_public?(%Activity{data: data}), do: is_local_public?(data)

  def is_local_public?(data) do
    Utils.label_in_message?(Utils.as_local_public(), data) and
      not Utils.label_in_message?(Pleroma.Constants.as_public(), data)
  end

  def is_private?(%{data: data} = activity) when is_map(data) do
    with false <- is_public?(activity),
         %User{follower_address: follower_address} <-
           User.get_cached_by_ap_id(data["actor"]) do
      follower_address in field_list(data, "to")
    else
      _ -> false
    end
  end

  def is_private?(_), do: false

  def is_announceable?(activity, user, public \\ true) do
    is_public?(activity) ||
      (!public && is_private?(activity) && activity.data["actor"] == user.ap_id)
  end

  def is_direct?(%Activity{data: %{"directMessage" => true}}), do: true
  def is_direct?(%Object{data: %{"directMessage" => true}}), do: true

  def is_direct?(activity) do
    !is_public?(activity) && !is_private?(activity)
  end

  def is_list?(%{data: %{"listMessage" => _}}), do: true
  def is_list?(_), do: false

  @spec visible_for_user?(Object.t() | Activity.t() | false | nil, User.t() | nil) :: boolean()
  # Callers do not all preload the object. Resolve only the local cache before
  # checking a status envelope, so a public or self-authored wrapper cannot
  # grant access to somebody else's private object. Authorization never
  # schedules network hydration, and an incomplete status is not visible.
  def visible_for_user?(message, user) do
    message = with_cached_visibility_object(message)

    publication_authors_visible?(message, user, %{}) and
      visible_for_user_with_cached_object?(message, user)
  end

  def visible_for_user?(message, user, following, authors \\ %{}) do
    message = with_cached_visibility_object(message)

    publication_authors_visible?(message, user, authors) and
      visible_for_user_with_cached_object?(message, user, following)
  end

  @doc "Load the stored envelope and object authors used by status visibility."
  def load_publication_authors(activities, authors \\ %{}) do
    ids =
      activities
      |> Enum.flat_map(fn
        %Activity{object: %Object{} = object} = activity ->
          [activity.data["actor"] || activity.actor, object.data["actor"] || activity.actor]

        _ ->
          []
      end)
      |> Enum.filter(&(is_binary(&1) and &1 != ""))
      |> Enum.uniq()
      |> Enum.reject(&Map.has_key?(authors, &1))

    case ids do
      [] ->
        authors

      _ ->
        # Store absence as well as positive matches for this page. Missing
        # actors still follow the normal visibility policy.
        missing = Map.new(ids, &{&1, nil})
        found = ids |> User.get_all_by_ap_id() |> Map.new(&{&1.ap_id, &1})
        authors |> Map.merge(missing) |> Map.merge(found)
    end
  end

  defp with_cached_visibility_object(%Activity{data: %{"type" => type}} = activity)
       when type in ["Create", "Announce"] do
    case Object.normalize(activity, fetch: false) do
      %Object{} = object -> %{activity | object: object}
      _ -> nil
    end
  end

  defp with_cached_visibility_object(message), do: message

  # Account suspension affects human-visible publications, not signature
  # authority or cleanup activities. Do not prevent Delete/Undo delivery after
  # an account is disabled, or turn retained catalogue metadata into a post.
  defp publication_authors_visible?(
         %Activity{data: %{"type" => type}, object: %Object{} = object} = activity,
         user,
         authors
       )
       when type in ["Create", "Announce"] do
    envelope_actor = activity.data["actor"] || activity.actor
    object_actor = object.data["actor"] || activity.actor

    User.publication_author_visible?(envelope_actor, user, authors) and
      (envelope_actor == object_actor or
         User.publication_author_visible?(object_actor, user, authors))
  end

  defp publication_authors_visible?(_message, _user, _authors), do: true

  defp visible_for_user_with_cached_object?(%Object{data: %{"type" => "Tombstone"}}, _), do: false
  defp visible_for_user_with_cached_object?(false, _), do: false
  defp visible_for_user_with_cached_object?(nil, _), do: false

  defp visible_for_user_with_cached_object?(%Activity{data: %{"listMessage" => _}}, nil),
    do: false

  defp visible_for_user_with_cached_object?(
         %Activity{data: %{"listMessage" => list_ap_id}} = activity,
         %User{} = user
       ) do
    activity.actor == user.ap_id ||
      user.ap_id in field_list(activity.data, "to") ||
      list_ap_id
      |> Pleroma.List.get_by_ap_id()
      |> Pleroma.List.member?(user)
  end

  defp visible_for_user_with_cached_object?(
         %Activity{object: %Object{data: _} = object} = activity,
         %User{} = user
       ) do
    following = User.following(user)

    # A public envelope cannot grant access to a restricted object it wraps.
    visible_for_user_with_following?(activity, user, following) and
      visible_for_user_with_following?(object, user, following)
  end

  defp visible_for_user_with_cached_object?(%Activity{actor: ap_id}, %User{ap_id: ap_id}),
    do: true

  defp visible_for_user_with_cached_object?(%Object{data: %{"actor" => ap_id}}, %User{
         ap_id: ap_id
       }),
       do: true

  defp visible_for_user_with_cached_object?(
         %Activity{data: _, object: %Object{data: _} = object} = activity,
         nil
       ) do
    restricted? =
      restrict_unauthenticated_access?(activity) or restrict_unauthenticated_access?(object)

    activity_public? = is_public?(activity) and not is_local_public?(activity)
    object_public? = is_public?(object) and not is_local_public?(object)

    not restricted? and activity_public? and object_public?
  end

  defp visible_for_user_with_cached_object?(%{__struct__: module} = message, nil)
       when module in [Activity, Object] do
    if restrict_unauthenticated_access?(message),
      do: false,
      else: is_public?(message) and not is_local_public?(message)
  end

  defp visible_for_user_with_cached_object?(%{__struct__: module} = message, user)
       when module in [Activity, Object] do
    visible_for_user_with_following?(message, user, User.following(user))
  end

  @spec visible_for_user?(
          Object.t() | Activity.t() | false | nil,
          User.t() | nil,
          [String.t()] | nil
        ) :: boolean()
  defp visible_for_user_with_cached_object?(
         %Activity{data: %{"listMessage" => _}} = activity,
         %User{} = user,
         _following
       ),
       do: visible_for_user?(activity, user)

  defp visible_for_user_with_cached_object?(
         %Activity{object: %Object{data: _} = object} = activity,
         %User{} = user,
         following
       )
       when is_list(following) do
    visible_for_user_with_following?(activity, user, following) and
      visible_for_user_with_following?(object, user, following)
  end

  defp visible_for_user_with_cached_object?(
         %Activity{actor: ap_id},
         %User{ap_id: ap_id},
         _following
       ),
       do: true

  defp visible_for_user_with_cached_object?(
         %Object{data: %{"actor" => ap_id}},
         %User{ap_id: ap_id},
         _following
       ),
       do: true

  defp visible_for_user_with_cached_object?(
         %{__struct__: module} = message,
         %User{} = user,
         following
       )
       when module in [Activity, Object] and is_list(following) do
    visible_for_user_with_following?(message, user, following)
  end

  defp visible_for_user_with_cached_object?(message, user, _following),
    do: visible_for_user_with_cached_object?(message, user)

  defp visible_for_user_with_following?(message, user, following) do
    x = [user.ap_id | following]

    y =
      [message.data["actor"]] ++ field_list(message.data, "to") ++ field_list(message.data, "cc")

    user_is_local = user.local
    federatable = not is_local_public?(message)
    (is_public?(message) || Enum.any?(x, &(&1 in y))) and (user_is_local || federatable)
  end

  def entire_thread_visible_for_user?(%Activity{} = activity, %User{} = user) do
    {:ok, %{rows: [[result]]}} =
      Ecto.Adapters.SQL.query(Repo, "SELECT thread_visibility($1, $2)", [
        user.ap_id,
        activity.data["id"]
      ])

    result
  end

  def restrict_unauthenticated_access?(%Activity{local: local}) do
    restrict_unauthenticated_access_to_activity?(local)
  end

  def restrict_unauthenticated_access?(%Object{} = object) do
    object
    |> Object.local?()
    |> restrict_unauthenticated_access_to_activity?()
  end

  def restrict_unauthenticated_access?(%User{} = user) do
    User.visible_for(user, _reading_user = nil)
  end

  defp restrict_unauthenticated_access_to_activity?(local?) when is_boolean(local?) do
    cfg_key = if local?, do: :local, else: :remote

    Pleroma.Config.restrict_unauthenticated_access?(:activities, cfg_key)
  end

  def get_visibility(object) do
    to = field_list(object.data, "to")
    cc = field_list(object.data, "cc")

    cond do
      Pleroma.Constants.as_public() in to ->
        "public"

      Pleroma.Constants.as_public() in cc ->
        "unlisted"

      Utils.as_local_public() in to ->
        "local"

      # this should use the sql for the object's activity
      Enum.any?(to, &String.contains?(&1, "/followers")) ->
        "private"

      object.data["directMessage"] == true ->
        "direct"

      is_binary(object.data["listMessage"]) ->
        "list"

      cc != [] ->
        "private"

      true ->
        "direct"
    end
  end

  defp field_list(data, field) when is_map(data) do
    data
    |> Map.get(field)
    |> List.wrap()
    |> Enum.filter(&is_binary/1)
  end

  defp field_list(_, _), do: []
end

# End of visibility.ex.
