# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably ActivityPub message rewrite
# File: object_age_policy.ex
# Purpose: Apply configured audience and rejection rules to old Create activities.
# Responsibilities: Compare publication age and rewrite the addressed recipients.
# Does not persist posts or deliver activities.

defmodule Pleroma.Web.ActivityPub.MRF.ObjectAgePolicy do
  alias Pleroma.Config
  alias Pleroma.User

  require Pleroma.Constants

  @moduledoc "Filter activities depending on their age"
  @behaviour Pleroma.Web.ActivityPub.MRF.Policy

  defp check_date(%{"object" => %{"published" => published}} = activity) do
    with %DateTime{} = now <- DateTime.utc_now(),
         {:ok, %DateTime{} = then, _} <- DateTime.from_iso8601(published),
         max_ttl <- Config.get([:mrf_object_age, :threshold]),
         {:ttl, false} <- {:ttl, DateTime.diff(now, then) > max_ttl} do
      {:ok, activity}
    else
      {:ttl, true} ->
        {:reject, nil}

      e ->
        {:error, e}
    end
  end

  defp check_reject(activity, actions) do
    if :reject in actions do
      {:reject, "[ObjectAgePolicy]"}
    else
      {:ok, activity}
    end
  end

  defp check_delist(activity, actions) do
    if :delist in actions do
      with %User{} = user <- User.get_cached_by_ap_id(activity["actor"]) do
        public = Pleroma.Constants.as_public()
        followers = user.follower_address
        to = recipient_list(activity["to"])
        cc = recipient_list(activity["cc"])

        # Delisting changes the order of existing audiences. It must never
        # grant access to Public or to followers that were not addressed.
        new_to = move_recipient(cc, to, followers, public)
        new_cc = move_recipient(to, cc, public, followers)

        activity =
          if new_to != to or new_cc != cc do
            activity
            |> Map.put("to", new_to)
            |> Map.put("cc", new_cc)
            |> Kernel.put_in(["object", "to"], new_to)
            |> Kernel.put_in(["object", "cc"], new_cc)
          else
            activity
          end

        {:ok, activity}
      else
        _e ->
          {:reject, "[ObjectAgePolicy] Unhandled error"}
      end
    else
      {:ok, activity}
    end
  end

  defp move_recipient(source, destination, incoming, outgoing) do
    remaining = Enum.reject(destination, &(&1 == outgoing))

    if is_binary(incoming) and incoming in source and incoming not in remaining,
      do: remaining ++ [incoming],
      else: remaining
  end

  defp check_strip_followers(activity, actions) do
    if :strip_followers in actions do
      with %User{} = user <- User.get_cached_by_ap_id(activity["actor"]) do
        to = Enum.reject(recipient_list(activity["to"]), &(&1 == user.follower_address))
        cc = Enum.reject(recipient_list(activity["cc"]), &(&1 == user.follower_address))

        activity =
          activity
          |> Map.put("to", to)
          |> Map.put("cc", cc)
          |> Kernel.put_in(["object", "to"], to)
          |> Kernel.put_in(["object", "cc"], cc)

        {:ok, activity}
      else
        _e ->
          {:reject, "[ObjectAgePolicy] Unhandled error"}
      end
    else
      {:ok, activity}
    end
  end

  defp recipient_list(values) when is_list(values), do: Enum.flat_map(values, &recipient_list/1)
  defp recipient_list(value) when is_binary(value), do: [value]
  defp recipient_list(%{"id" => id}) when is_binary(id), do: [id]
  defp recipient_list(%{"href" => href}) when is_binary(href), do: [href]
  defp recipient_list(_), do: []

  @impl true
  def filter(%{"type" => "Create", "object" => %{"published" => _}} = activity) do
    with actions <- Config.get([:mrf_object_age, :actions]),
         {:reject, _} <- check_date(activity),
         {:ok, activity} <- check_reject(activity, actions),
         {:ok, activity} <- check_delist(activity, actions),
         {:ok, activity} <- check_strip_followers(activity, actions) do
      {:ok, activity}
    else
      # check_date() is allowed to short-circuit the pipeline
      e -> e
    end
  end

  @impl true
  def filter(activity), do: {:ok, activity}

  @impl true
  def describe do
    mrf_object_age =
      Config.get(:mrf_object_age)
      |> Enum.into(%{})

    {:ok, %{mrf_object_age: mrf_object_age}}
  end

  @impl true
  def config_description do
    %{
      key: :mrf_object_age,
      related_policy: "Pleroma.Web.ActivityPub.MRF.ObjectAgePolicy",
      label: "MRF Object Age",
      description:
        "Rejects or delists posts based on their timestamp deviance from your server's clock.",
      children: [
        %{
          key: :threshold,
          type: :integer,
          description: "Required age (in seconds) of a post before actions are taken.",
          suggestions: [172_800]
        },
        %{
          key: :actions,
          type: {:list, :atom},
          description:
            "A list of actions to apply to the post. `:delist` removes the post from public timelines; " <>
              "`:strip_followers` removes followers from the ActivityPub recipient list ensuring they won't be delivered to home timelines, additionally for followers-only it degrades to a direct activity; " <>
              "`:reject` rejects the activity entirely",
          suggestions: [:delist, :strip_followers, :reject]
        }
      ]
    }
  end
end

# end of object_age_policy.ex
