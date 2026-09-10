# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.MRF.SimplePolicy do
  @moduledoc "Filter activities depending on their origin instance"
  @behaviour Pleroma.Web.ActivityPub.MRF.Policy

  alias Pleroma.Config
  alias Pleroma.FollowingRelationship
  alias Pleroma.Formatter
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.MRF

  require Pleroma.Constants

  @maximum_content_warning_length 500

  defp check_accept(%{host: actor_host} = _actor_info, activity) do
    accepts =
      instance_list(:accept)
      |> MRF.subdomains_regex()

    cond do
      accepts == [] -> {:ok, activity}
      actor_host == Config.get([Pleroma.Web.Endpoint, :url, :host]) -> {:ok, activity}
      MRF.subdomain_match?(accepts, actor_host) -> {:ok, activity}
      true -> {:reject, "[SimplePolicy] host not in accept list"}
    end
  end

  defp check_reject(%{host: actor_host} = _actor_info, activity) do
    rejects =
      instance_list(:reject)
      |> MRF.subdomains_regex()

    if MRF.subdomain_match?(rejects, actor_host) do
      {:reject, "[SimplePolicy] host in reject list"}
    else
      {:ok, activity}
    end
  end

  defp check_media_removal(
         %{host: actor_host} = _actor_info,
         %{"type" => type, "object" => %{"attachment" => object_attachment}} = activity
       )
       when object_attachment != [] and type in ["Create", "Update"] do
    media_removal =
      instance_list(:media_removal)
      |> MRF.subdomains_regex()

    activity =
      if MRF.subdomain_match?(media_removal, actor_host) do
        object = Map.delete(activity["object"], "attachment")
        Map.put(activity, "object", object)
      else
        activity
      end

    {:ok, activity}
  end

  defp check_media_removal(_actor_info, activity), do: {:ok, activity}

  defp check_media_nsfw(
         %{host: actor_host} = _actor_info,
         %{
           "type" => type,
           "object" => %{} = _object
         } = activity
       )
       when type in ["Create", "Update"] do
    media_nsfw =
      instance_list(:media_nsfw)
      |> MRF.subdomains_regex()

    activity =
      if MRF.subdomain_match?(media_nsfw, actor_host) do
        Kernel.put_in(activity, ["object", "sensitive"], true)
      else
        activity
      end

    {:ok, activity}
  end

  defp check_media_nsfw(_actor_info, activity), do: {:ok, activity}

  defp check_content_warning(
         %{host: actor_host} = _actor_info,
         %{"type" => type, "object" => %{} = object} = activity
       )
       when type in ["Create", "Update"] do
    case instance_value(:content_warning, actor_host) do
      warning when is_binary(warning) ->
        warning =
          warning
          |> String.trim()
          |> String.slice(0, @maximum_content_warning_length)

        if warning == "" do
          {:ok, activity}
        else
          warning = Formatter.html_escape(warning, "text/plain")

          object =
            object
            |> Map.put("summary", prepend_content_warning(warning, object["summary"]))
            |> Map.put("sensitive", true)

          {:ok, Map.put(activity, "object", object)}
        end

      _ ->
        {:ok, activity}
    end
  end

  defp check_content_warning(_actor_info, activity), do: {:ok, activity}

  defp check_ftl_removal(%{host: actor_host} = _actor_info, activity) do
    timeline_removal =
      instance_list(:federated_timeline_removal)
      |> MRF.subdomains_regex()

    activity =
      with true <- MRF.subdomain_match?(timeline_removal, actor_host),
           %User{} = user <- User.get_cached_by_ap_id(activity["actor"]),
           to <- recipient_list(activity["to"]),
           cc <- recipient_list(activity["cc"]),
           true <- Pleroma.Constants.as_public() in to do
        to = List.delete(to, Pleroma.Constants.as_public()) ++ [user.follower_address]

        cc = List.delete(cc, user.follower_address) ++ [Pleroma.Constants.as_public()]

        activity
        |> Map.put("to", to)
        |> Map.put("cc", cc)
      else
        _ -> activity
      end

    {:ok, activity}
  end

  defp intersection(list1, list2) do
    list1 -- (list1 -- list2)
  end

  defp check_followers_only(%{host: actor_host} = _actor_info, activity) do
    followers_only =
      instance_list(:followers_only)
      |> MRF.subdomains_regex()

    activity =
      with true <- MRF.subdomain_match?(followers_only, actor_host),
           %User{} = user <- User.get_cached_by_ap_id(activity["actor"]) do
        fixed_to = recipient_list(activity["to"])
        fixed_cc = recipient_list(activity["cc"])

        to = FollowingRelationship.followers_ap_ids(user, fixed_to)
        cc = FollowingRelationship.followers_ap_ids(user, fixed_cc)

        activity
        |> Map.put("to", intersection([user.follower_address | to], fixed_to))
        |> Map.put("cc", intersection([user.follower_address | cc], fixed_cc))
      else
        _ -> activity
      end

    {:ok, activity}
  end

  defp check_report_removal(%{host: actor_host} = _actor_info, %{"type" => "Flag"} = activity) do
    report_removal =
      instance_list(:report_removal)
      |> MRF.subdomains_regex()

    if MRF.subdomain_match?(report_removal, actor_host) do
      {:reject, "[SimplePolicy] host in report_removal list"}
    else
      {:ok, activity}
    end
  end

  defp check_report_removal(_actor_info, activity), do: {:ok, activity}

  defp check_avatar_removal(%{host: actor_host} = _actor_info, %{"icon" => _icon} = activity) do
    avatar_removal =
      instance_list(:avatar_removal)
      |> MRF.subdomains_regex()

    if MRF.subdomain_match?(avatar_removal, actor_host) do
      {:ok, Map.delete(activity, "icon")}
    else
      {:ok, activity}
    end
  end

  defp check_avatar_removal(_actor_info, activity), do: {:ok, activity}

  defp check_banner_removal(%{host: actor_host} = _actor_info, %{"image" => _image} = activity) do
    banner_removal =
      instance_list(:banner_removal)
      |> MRF.subdomains_regex()

    if MRF.subdomain_match?(banner_removal, actor_host) do
      {:ok, Map.delete(activity, "image")}
    else
      {:ok, activity}
    end
  end

  defp check_banner_removal(_actor_info, activity), do: {:ok, activity}

  defp check_object(%{"object" => object} = activity) do
    with {:ok, _object} <- filter(object) do
      {:ok, activity}
    end
  end

  defp check_object(activity), do: {:ok, activity}

  defp instance_list(config_key) do
    Config.get([:mrf_simple, config_key])
    |> MRF.instance_list_from_tuples()
  end

  defp instance_value(config_key, actor_host) do
    Config.get([:mrf_simple, config_key])
    |> List.wrap()
    |> MRF.normalize_instance_list()
    |> Enum.find_value(fn {instance, value} ->
      matches = instance |> List.wrap() |> MRF.subdomains_regex()
      if MRF.subdomain_match?(matches, actor_host), do: value
    end)
  end

  defp prepend_content_warning(warning, existing) when is_binary(existing) do
    case String.trim(existing) do
      "" -> warning
      existing -> warning <> "; " <> existing
    end
  end

  defp prepend_content_warning(warning, _existing), do: warning

  defp recipient_list(values) when is_list(values), do: Enum.flat_map(values, &recipient_list/1)
  defp recipient_list(value) when is_binary(value), do: [value]
  defp recipient_list(%{"id" => id}) when is_binary(id), do: [id]
  defp recipient_list(%{"href" => href}) when is_binary(href), do: [href]
  defp recipient_list(_), do: []

  defp filter_reject({:reject, reason}) when is_binary(reason), do: {:reject, reason}
  defp filter_reject(_), do: {:reject, "[SimplePolicy]"}

  @impl true
  def filter(%{"type" => "Delete", "actor" => actor} = activity) when is_binary(actor) do
    %{host: actor_host} = URI.parse(actor)

    reject_deletes =
      instance_list(:reject_deletes)
      |> MRF.subdomains_regex()

    if MRF.subdomain_match?(reject_deletes, actor_host) do
      {:reject, "[SimplePolicy] host in reject_deletes list"}
    else
      {:ok, activity}
    end
  end

  @impl true
  def filter(%{"type" => "Delete"} = activity), do: {:ok, activity}

  @impl true
  def filter(%{"actor" => actor} = activity) when is_binary(actor) do
    actor_info = URI.parse(actor)

    with {:ok, activity} <- check_accept(actor_info, activity),
         {:ok, activity} <- check_reject(actor_info, activity),
         {:ok, activity} <- check_media_removal(actor_info, activity),
         {:ok, activity} <- check_media_nsfw(actor_info, activity),
         {:ok, activity} <- check_content_warning(actor_info, activity),
         {:ok, activity} <- check_ftl_removal(actor_info, activity),
         {:ok, activity} <- check_followers_only(actor_info, activity),
         {:ok, activity} <- check_report_removal(actor_info, activity),
         {:ok, activity} <- check_object(activity) do
      {:ok, activity}
    else
      error -> filter_reject(error)
    end
  end

  @impl true
  def filter(%{"actor" => _actor} = activity), do: {:ok, activity}

  def filter(%{"id" => actor, "type" => actor_type} = activity)
      when is_binary(actor) and
             actor_type in [
               "Application",
               "Group",
               "Library",
               "Organization",
               "Person",
               "Service"
             ] do
    actor_info = URI.parse(actor)

    with {:ok, activity} <- check_accept(actor_info, activity),
         {:ok, activity} <- check_reject(actor_info, activity),
         {:ok, activity} <- check_avatar_removal(actor_info, activity),
         {:ok, activity} <- check_banner_removal(actor_info, activity) do
      {:ok, activity}
    else
      error -> filter_reject(error)
    end
  end

  def filter(activity) when is_binary(activity) do
    uri = URI.parse(activity)

    with {:ok, activity} <- check_accept(uri, activity),
         {:ok, activity} <- check_reject(uri, activity) do
      {:ok, activity}
    else
      error -> filter_reject(error)
    end
  end

  def filter(activity), do: {:ok, activity}

  @impl true
  def describe do
    exclusions = Config.get([:mrf, :transparency_exclusions]) |> MRF.instance_list_from_tuples()

    mrf_simple_excluded =
      Config.get(:mrf_simple)
      |> Enum.map(fn {rule, instances} ->
        instances = MRF.normalize_instance_list(instances)
        {rule, Enum.reject(instances, fn {host, _} -> host in exclusions end)}
      end)

    mrf_simple =
      mrf_simple_excluded
      |> Enum.map(fn {rule, instances} ->
        {rule, MRF.instance_list_from_tuples(instances)}
      end)
      |> Map.new()

    # This is for backwards compatibility. We originally didn't sent
    # extra info like a reason why an instance was rejected/quarantined/etc.
    # Because we didn't want to break backwards compatibility it was decided
    # to add an extra "info" key.
    mrf_simple_info =
      mrf_simple_excluded
      |> Enum.map(fn {rule, instances} ->
        {rule, Enum.reject(instances, fn {_, reason} -> reason == "" end)}
      end)
      |> Enum.reject(fn {_, instances} -> instances == [] end)
      |> Enum.map(fn {rule, instances} ->
        instances =
          instances
          |> Enum.map(fn {host, reason} -> {host, %{"reason" => reason}} end)
          |> Map.new()

        {rule, instances}
      end)
      |> Map.new()

    {:ok, %{mrf_simple: mrf_simple, mrf_simple_info: mrf_simple_info}}
  end

  @impl true
  def config_description do
    %{
      key: :mrf_simple,
      related_policy: "Pleroma.Web.ActivityPub.MRF.SimplePolicy",
      label: "MRF Simple",
      description: "Simple ingress policies",
      children:
        [
          %{
            key: :media_removal,
            description:
              "List of instances to strip media attachments from and the reason for doing so"
          },
          %{
            key: :media_nsfw,
            label: "Media NSFW",
            description:
              "List of instances to tag all media as NSFW (sensitive) from and the reason for doing so"
          },
          %{
            key: :content_warning,
            label: "Content warning",
            value_placeholder: "content warning",
            description:
              "List of instances whose posts receive an operator warning, prepended to any author-supplied warning"
          },
          %{
            key: :federated_timeline_removal,
            description:
              "List of instances to remove from the Federated (aka The Whole Known Network) Timeline and the reason for doing so"
          },
          %{
            key: :reject,
            description:
              "List of instances to reject activities from (except deletes) and the reason for doing so"
          },
          %{
            key: :accept,
            description:
              "List of instances to only accept activities from (except deletes) and the reason for doing so"
          },
          %{
            key: :followers_only,
            description:
              "Force posts from the given instances to be visible by followers only and the reason for doing so"
          },
          %{
            key: :report_removal,
            description: "List of instances to reject reports from and the reason for doing so"
          },
          %{
            key: :avatar_removal,
            description: "List of instances to strip avatars from and the reason for doing so"
          },
          %{
            key: :banner_removal,
            description: "List of instances to strip banners from and the reason for doing so"
          },
          %{
            key: :reject_deletes,
            description: "List of instances to reject deletions from and the reason for doing so"
          }
        ]
        |> Enum.map(fn setting ->
          Map.merge(
            %{
              type: {:list, :tuple},
              key_placeholder: "instance",
              value_placeholder: "reason",
              suggestions: [{"example.com", "Some reason"}, {"*.example.com", "Another reason"}]
            },
            setting
          )
        end)
    }
  end
end
