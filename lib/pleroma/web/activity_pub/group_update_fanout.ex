# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Group Update federation
#
# This module fans public Updates out through an addressed local Group. It
# intentionally does not decide whether an editor may update the object; that
# authorization remains in CommonAPI and the ActivityPub validation pipeline.

defmodule Pleroma.Web.ActivityPub.GroupUpdateFanout do
  @moduledoc """
  Delivers authorized object Updates through an addressed local Group.

  The ordinary Group Announce remains the canonical fanout mechanism for
  discussion and Event objects. Followers of native Video channels receive the
  original Update directly without a duplicate Announce because PeerTube treats
  an embedded Update activity identifier as though it were a Video identifier.
  """

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Instances
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.GroupModeration
  alias Pleroma.Web.ActivityPub.Publisher
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.Federator.Publisher, as: FederatorPublisher

  @spec fan_out(User.t(), Activity.t()) :: :ok | {:error, any()}
  def fan_out(%User{} = group, %Activity{} = activity) do
    direct_result = maybe_deliver_native_update(group, activity)
    announce_result = maybe_announce_from_group(direct_result, group, activity)

    combine_results(announce_result, direct_result)
  end

  # Queue capability-specific deliveries before the compatibility Announce.
  # This follows the publisher's ordinary delivery invariant: a wrapper must
  # not make a failed direct delivery look successful or race ahead of it.
  defp maybe_announce_from_group(
         :ok,
         _group,
         %Activity{data: %{"type" => "Update", "object" => %{"type" => "Video"}}}
       ),
       do: :ok

  defp maybe_announce_from_group(:ok, group, activity) do
    GroupModeration.announce_from_group(group, activity)
  end

  defp maybe_announce_from_group({:error, _reason}, _group, _activity), do: :ok

  defp maybe_deliver_native_update(%User{} = group, %Activity{} = activity) do
    case Object.normalize(activity, fetch: false) do
      %Object{data: %{"type" => "Event"}} = object ->
        deliver_native_update(group, activity, object, :event_capable)

      %Object{data: %{"type" => "Video"}} = object ->
        deliver_native_update(group, activity, object, :all_followers)

      %Object{} = object ->
        # Group followers may have the object only because the group announced
        # it. Deliver the author's Update directly as well; keep the follower
        # list out of the visible ActivityStreams audience.
        deliver_native_update(group, activity, object, :all_followers_hidden)

      _other_object ->
        :ok
    end
  end

  defp deliver_native_update(
         %User{} = group,
         %Activity{} = activity,
         %Object{} = object,
         recipient_mode
       ) do
    with %User{local: true} = actor <- User.get_cached_by_ap_id(activity.actor),
         {:ok, data} <-
           activity.data
           |> Map.put("object", object.data)
           |> Transmogrifier.prepare_outgoing() do
      group
      |> delivery_plan(activity, recipient_mode)
      |> enqueue_deliveries(actor, activity, data, recipient_mode)
    else
      nil -> {:error, :update_actor_not_found}
      %User{} -> {:error, :update_actor_not_local}
      {:error, reason} -> {:error, {:prepare_outgoing_failed, reason}}
    end
  end

  defp native_event_follower?(%User{local: false, actor_extensions: extensions})
       when is_map(extensions) do
    extensions
    |> event_collection()
    |> valid_http_url?()
  end

  defp native_event_follower?(%User{}), do: false

  defp event_collection(%{"events" => events}) when is_binary(events), do: events

  defp event_collection(%{"endpoints" => %{"events" => events}}) when is_binary(events),
    do: events

  defp event_collection(_extensions), do: nil

  defp valid_http_url?(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _ ->
        false
    end
  rescue
    URI.Error -> false
  end

  defp valid_http_url?(_url), do: false

  @doc false
  @spec delivery_plan(User.t(), Activity.t()) :: %{optional(String.t()) => [User.t()]}
  def delivery_plan(%User{} = group, %Activity{} = activity) do
    delivery_plan(group, activity, :event_capable)
  end

  defp delivery_plan(%User{} = group, %Activity{} = activity, recipient_mode) do
    followers = User.get_external_followers(group)
    event_inboxes = event_capable_shared_inboxes(followers)

    followers
    |> select_direct_recipients(recipient_mode, event_inboxes)
    |> Enum.group_by(&Publisher.determine_inbox(activity, &1))
    |> Enum.reject(fn {inbox, _followers} ->
      not is_binary(inbox) or inbox == "" or not Publisher.should_federate?(inbox, true)
    end)
    |> Map.new()
  end

  defp select_direct_recipients(followers, :all_followers, _event_inboxes), do: followers

  defp select_direct_recipients(followers, :all_followers_hidden, _event_inboxes),
    do: followers

  defp select_direct_recipients(followers, :event_capable, event_inboxes) do
    Enum.filter(followers, &native_event_recipient?(&1, event_inboxes))
  end

  defp native_event_recipient?(%User{} = follower, event_inboxes) do
    native_event_follower?(follower) or
      (is_binary(follower.shared_inbox) and
         MapSet.member?(event_inboxes, follower.shared_inbox))
  end

  defp event_capable_shared_inboxes(followers) do
    shared_inboxes =
      followers
      |> Enum.map(& &1.shared_inbox)
      |> Enum.filter(&(is_binary(&1) and &1 != ""))
      |> Enum.uniq()

    case shared_inboxes do
      [] ->
        MapSet.new()

      inboxes ->
        Repo.all(
          from(user in User,
            where: user.local == false and user.shared_inbox in ^inboxes,
            select: {user.shared_inbox, user.actor_extensions}
          )
        )
        |> Enum.filter(fn {_inbox, extensions} ->
          extensions
          |> event_collection()
          |> valid_http_url?()
        end)
        |> MapSet.new(fn {inbox, _extensions} -> inbox end)
    end
  end

  defp enqueue_deliveries(
         plans,
         %User{} = actor,
         %Activity{} = activity,
         data,
         recipient_mode
       ) do
    plans
    |> Map.keys()
    |> Instances.filter_reachable()
    |> Enum.reduce_while(:ok, fn {inbox, unreachable_since}, :ok ->
      recipients = Map.fetch!(plans, inbox)

      params = %{
        actor_id: actor.id,
        id: activity.data["id"],
        inbox: inbox,
        json: delivery_json(data, recipients, recipient_mode),
        unreachable_since: unreachable_since
      }

      case FederatorPublisher.enqueue_one(Publisher, params, priority: 0) do
        {:ok, %Oban.Job{}} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, {:direct_update_enqueue_failed, reason}}}
        result -> {:halt, {:error, {:invalid_direct_update_enqueue_result, result}}}
      end
    end)
  end

  defp delivery_json(data, _recipients, :all_followers_hidden) do
    # The inbox plan already routes this copy to the group followers. Their
    # actor IDs must not be copied into visible `cc` or serialized `bcc`.
    Map.delete(data, "bcc")
  end

  defp delivery_json(data, recipients, _recipient_mode) do
    recipient_ids = Enum.map(recipients, & &1.ap_id)

    data
    |> Map.update("cc", recipient_ids, fn cc -> Enum.uniq(cc ++ recipient_ids) end)
    |> Jason.encode!()
  end

  defp combine_results(:ok, :ok), do: :ok
  defp combine_results({:error, reason}, :ok), do: {:error, {:announce_failed, reason}}
  defp combine_results(:ok, {:error, reason}), do: {:error, reason}

  defp combine_results({:error, announce_reason}, {:error, direct_reason}) do
    {:error, {:group_update_fanout_failed, announce_reason, direct_reason}}
  end
end

# end of web/activity_pub/group_update_fanout.ex
