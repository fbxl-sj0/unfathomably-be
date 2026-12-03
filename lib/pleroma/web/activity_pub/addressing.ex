# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: addressing.ex, Unfathomably audience and mention separation.
# Keep delivery/group/quote addresses separate from intentional human mentions.
# Does not fetch unknown actors, authorize activities or publish deliveries.

defmodule Pleroma.Web.ActivityPub.Addressing do
  @moduledoc """
  Helpers for separating delivery addresses from human-visible mentions.

  ActivityPub uses the same `to` and `cc` fields for several jobs: delivery,
  audience description, and sometimes mention discovery.  Group software tends
  to put communities in those fields as an audience, not as a person the author
  typed into the post.  These helpers keep generated mention tags and Mastodon
  API mention lists from turning audience addresses into visible mentions.
  """

  alias Pleroma.Object
  alias Pleroma.User

  require Pleroma.Constants

  @internal_group_key "addressed_groups"
  @html_link_href_regex ~r/\bhref\s*=\s*["']([^"']+)["']/i
  @webfinger_handle_regex ~r/(?:^|[^\p{L}\p{N}_@])@([A-Za-z0-9_][A-Za-z0-9_.-]{0,80})@([A-Za-z0-9][A-Za-z0-9.-]{0,250})/u

  def put_addressed_groups(object, group_ap_ids) do
    group_ap_ids = normalize_ap_ids(group_ap_ids)

    case group_ap_ids do
      [] ->
        object

      [_ | _] ->
        object
        |> put_audience(group_ap_ids)
        |> put_internal_group_context(group_ap_ids)
    end
  end

  def put_attributed_groups(object) when is_map(object) do
    object
    |> attributed_to_group_ap_ids()
    |> then(&put_addressed_groups(object, &1))
  end

  def put_attributed_groups(object), do: object

  def put_targeted_groups(object) when is_map(object) do
    object
    |> target_group_ap_ids()
    |> then(&put_addressed_groups(object, &1))
  end

  def put_targeted_groups(object), do: object

  def put_mentioned_groups(object) when is_map(object) do
    group_ap_ids = mention_group_ap_ids(object) ++ content_group_ap_ids(object)

    put_addressed_groups(object, implicit_group_targets(object, group_ap_ids))
  end

  def put_mentioned_groups(object), do: object

  def put_replied_to_groups(%{"inReplyTo" => in_reply_to} = object) do
    with reply_target when is_binary(reply_target) <- reply_target_id(in_reply_to),
         %Object{data: replied_to_object} <- Object.normalize(reply_target, fetch: false),
         [_ | _] = group_ap_ids <- addressed_group_ap_ids(replied_to_object) do
      put_addressed_groups(object, implicit_group_targets(object, group_ap_ids))
    else
      _ -> object
    end
  end

  def put_replied_to_groups(object), do: object

  # Public replies can inherit discussion context. Non-public messages must
  # explicitly address a group before normalization can add that group audience.
  # A parent link or a mention in the body does not authorize group delivery.
  defp implicit_group_targets(object, group_ap_ids) do
    recipients = normalize_ap_ids(object["to"]) ++ normalize_ap_ids(object["cc"])

    if Enum.any?(recipients, &(&1 in [Pleroma.Constants.as_public(), "as:Public", "Public"])) do
      group_ap_ids
    else
      addressed = MapSet.new(recipients ++ normalize_ap_ids(object["audience"]))
      Enum.filter(group_ap_ids, &MapSet.member?(addressed, &1))
    end
  end

  def filter_implicit_mention_ap_ids([_ | _] = ap_ids, object) when is_list(ap_ids) do
    # Every recipient shares the same stored reply and quote context. Resolve
    # each address once and inspect that context once for the whole status.
    users =
      ap_ids
      |> Enum.uniq()
      |> Map.new(&{&1, User.get_cached_by_ap_id(&1)})

    filter_implicit_mention_ap_ids(ap_ids, object, users)
  end

  def filter_implicit_mention_ap_ids(_, _object), do: []

  def filter_implicit_mention_ap_ids([], _object, _users), do: []

  def filter_implicit_mention_ap_ids(ap_ids, object, users)
      when is_list(ap_ids) and is_map(users) do
    group_reply? = group_reply_context?(object)
    replied_to_actor = if group_reply?, do: replied_to_actor(object)
    quoted_actor = quoted_actor(object)

    Enum.reject(ap_ids, fn
      ap_id when is_binary(ap_id) ->
        case Map.get(users, ap_id) do
          %User{actor_type: "Group"} ->
            true

          %User{ap_id: ^replied_to_actor} when group_reply? ->
            true

          %User{ap_id: ^quoted_actor} when is_binary(quoted_actor) ->
            not explicitly_mentioned?(quoted_actor, object)

          _ ->
            false
        end

      _ ->
        false
    end)
  end

  def filter_implicit_mention_ap_ids(ap_ids, object, _users) do
    filter_implicit_mention_ap_ids(ap_ids, object)
  end

  def addressed_group_ap_ids(object) when is_map(object) do
    object
    |> group_context_ap_ids()
    |> Enum.filter(&group_actor_ap_id?/1)
    |> Enum.uniq()
  end

  def addressed_group_ap_ids(_), do: []

  # Creation can infer a group from a mention or link. An edit must not turn a
  # newly written reference into a new publication destination. Use only the
  # explicit stored/wire context when validating and fanning out Updates.
  def destination_group_ap_ids(object) when is_map(object) do
    object
    |> internal_group_ap_ids()
    |> Kernel.++(audience_ap_ids(object))
    |> Kernel.++(recipient_group_ap_ids(object))
    |> Kernel.++(target_group_ap_ids(object))
    |> Kernel.++(actor_group_ap_ids(object))
    |> Kernel.++(attributed_to_group_ap_ids(object))
    |> Kernel.++(nested_destination_group_ap_ids(object))
    |> Enum.filter(&group_actor_ap_id?/1)
    |> Enum.uniq()
  end

  def destination_group_ap_ids(_), do: []

  defp nested_destination_group_ap_ids(%{"object" => object}) when is_map(object),
    do: destination_group_ap_ids(object)

  defp nested_destination_group_ap_ids(%{"object" => objects}) when is_list(objects),
    do: Enum.flat_map(objects, &destination_group_ap_ids/1)

  defp nested_destination_group_ap_ids(_), do: []

  def group_addressing_context?(object) when is_map(object) do
    object
    |> group_context_ap_ids()
    |> Enum.any?(&group_actor_ap_id?/1)
  end

  def group_addressing_context?(_), do: false

  def suppress_implicit_mention_user?(%User{actor_type: "Group"}, _object), do: true

  def suppress_implicit_mention_user?(%User{ap_id: ap_id}, object) when is_binary(ap_id) do
    (group_reply_context?(object) and ap_id == replied_to_actor(object)) or
      (ap_id == quoted_actor(object) and not explicitly_mentioned?(ap_id, object))
  end

  def suppress_implicit_mention_user?(_, _), do: false

  # A quote author can receive delivery without having been mentioned. Inspect
  # only the cached quoted object and intentional tags/text, never fetch during
  # status rendering. This also preserves a tag added by optional ForceMention.
  defp quoted_actor(object) when is_map(object) do
    target =
      object["quoteUrl"] || object["quoteUri"] || object["_misskey_quote"] || object["quote"]

    with target when is_binary(target) <- reply_target_id(target),
         %Object{data: %{"actor" => actor}} when is_binary(actor) <-
           Object.normalize(target, fetch: false) do
      actor
    else
      _ -> nil
    end
  end

  defp quoted_actor(_), do: nil

  defp explicitly_mentioned?(ap_id, object) do
    explicit_tag_mention?(ap_id, object["tag"]) or
      explicit_content_mention?(ap_id, object["content"])
  end

  defp explicit_tag_mention?(ap_id, tags) do
    tags
    |> List.wrap()
    |> Enum.any?(fn
      %{"type" => "Mention", "href" => ^ap_id} -> true
      _ -> false
    end)
  end

  defp explicit_content_mention?(ap_id, content) when is_binary(content) do
    with {:ok, fragment} <- Floki.parse_fragment(content) do
      fragment
      |> Floki.find("a.mention[href]")
      |> Floki.attribute("href")
      |> Enum.member?(ap_id)
    else
      _ -> false
    end
  end

  defp explicit_content_mention?(_ap_id, _content), do: false

  defp put_audience(object, [group_ap_id]) do
    Map.put(object, "audience", group_ap_id)
  end

  defp put_audience(object, group_ap_ids) do
    Map.put(object, "audience", group_ap_ids)
  end

  defp put_internal_group_context(object, group_ap_ids) do
    internal =
      object
      |> Map.get("pleroma_internal", %{})
      |> Map.put(@internal_group_key, group_ap_ids)

    Map.put(object, "pleroma_internal", internal)
  end

  defp group_reply_context?(%{"inReplyTo" => in_reply_to} = object)
       when is_binary(in_reply_to) do
    group_addressing_context?(object)
  end

  defp group_reply_context?(_), do: false

  defp group_context_ap_ids(object) do
    object
    |> internal_group_ap_ids()
    |> Kernel.++(audience_ap_ids(object))
    |> Kernel.++(recipient_group_ap_ids(object))
    |> Kernel.++(target_group_ap_ids(object))
    |> Kernel.++(mention_group_ap_ids(object))
    |> Kernel.++(content_group_ap_ids(object))
    |> Kernel.++(actor_group_ap_ids(object))
    |> Kernel.++(attributed_to_group_ap_ids(object))
    |> Kernel.++(nested_object_group_ap_ids(object))
    |> Enum.uniq()
  end

  defp internal_group_ap_ids(%{"pleroma_internal" => %{@internal_group_key => ap_ids}}) do
    normalize_ap_ids(ap_ids)
  end

  defp internal_group_ap_ids(_), do: []

  defp audience_ap_ids(%{"audience" => audience}) do
    normalize_ap_ids(audience)
  end

  defp audience_ap_ids(_), do: []

  defp recipient_group_ap_ids(%{} = object) do
    (normalize_ap_ids(object["to"]) ++ normalize_ap_ids(object["cc"]))
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp recipient_group_ap_ids(_), do: []

  defp mention_group_ap_ids(%{"tag" => tags}) when is_list(tags) do
    tags
    |> Enum.flat_map(&mention_group_ap_ids/1)
    |> Enum.uniq()
  end

  defp mention_group_ap_ids(%{"type" => "Mention"} = tag) do
    tag
    |> normalize_ap_ids()
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp mention_group_ap_ids(_), do: []

  defp content_group_ap_ids(%{"content" => content}) when is_binary(content) do
    (content_link_group_ap_ids(content) ++ content_handle_group_ap_ids(content))
    |> Enum.uniq()
  end

  defp content_group_ap_ids(_), do: []

  defp content_link_group_ap_ids(content) do
    @html_link_href_regex
    |> Regex.scan(content, capture: :all_but_first)
    |> List.flatten()
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp content_handle_group_ap_ids(content) do
    @webfinger_handle_regex
    |> Regex.scan(content, capture: :all_but_first)
    |> Enum.flat_map(fn [nickname, domain] -> group_ap_ids_by_handle(nickname, domain) end)
    |> Enum.uniq()
  end

  defp group_ap_ids_by_handle(nickname, domain) do
    ["#{nickname}@#{domain}", nickname]
    |> Enum.flat_map(&group_ap_ids_by_nickname/1)
    |> Enum.uniq()
  end

  defp group_ap_ids_by_nickname(nickname) do
    case User.get_by_nickname(nickname) do
      %User{actor_type: "Group", ap_id: ap_id} when is_binary(ap_id) -> [ap_id]
      _ -> []
    end
  end

  defp actor_group_ap_ids(%{"actor" => actor}) do
    actor
    |> normalize_ap_ids()
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp actor_group_ap_ids(_), do: []

  # NodeBB addresses category posts through `target`. Only retain targets that
  # already resolve to Group actors so ordinary object and collection targets
  # cannot be promoted into group audience state.
  defp target_group_ap_ids(%{"target" => target}) do
    target
    |> normalize_ap_ids()
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp target_group_ap_ids(_), do: []

  defp attributed_to_group_ap_ids(%{"attributedTo" => attributed_to}) do
    attributed_to
    |> attributed_to_group_ap_ids()
  end

  defp attributed_to_group_ap_ids(values) when is_list(values) do
    values
    |> Enum.flat_map(&attributed_to_group_ap_ids/1)
    |> Enum.uniq()
  end

  defp attributed_to_group_ap_ids(%{"type" => "Group", "id" => id}) when is_binary(id) do
    [id]
  end

  defp attributed_to_group_ap_ids(value) when is_binary(value) do
    value
    |> normalize_ap_ids()
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp attributed_to_group_ap_ids(%{} = value) do
    value
    |> normalize_ap_ids()
    |> Enum.filter(&group_actor_ap_id?/1)
  end

  defp attributed_to_group_ap_ids(_), do: []

  defp nested_object_group_ap_ids(%{"object" => object}) when is_map(object) do
    group_context_ap_ids(object)
  end

  defp nested_object_group_ap_ids(%{"object" => objects}) when is_list(objects) do
    Enum.flat_map(objects, &nested_object_group_ap_ids(%{"object" => &1}))
  end

  defp nested_object_group_ap_ids(_), do: []

  defp group_actor_ap_id?(ap_id) when is_binary(ap_id) do
    case User.get_cached_by_ap_id(ap_id) do
      %User{actor_type: "Group"} -> true
      _ -> false
    end
  end

  defp group_actor_ap_id?(_), do: false

  defp replied_to_actor(%{"inReplyTo" => in_reply_to}) when is_binary(in_reply_to) do
    with %Object{data: %{"actor" => actor}} <- Object.normalize(in_reply_to, fetch: false) do
      actor
    else
      _ -> nil
    end
  end

  defp replied_to_actor(_), do: nil

  defp normalize_ap_ids(values) when is_list(values) do
    values
    |> Enum.flat_map(&normalize_ap_ids/1)
    |> Enum.uniq()
  end

  defp normalize_ap_ids(value) when is_binary(value) do
    [value]
  end

  defp normalize_ap_ids(%{"id" => id}) when is_binary(id), do: [id]
  defp normalize_ap_ids(%{"href" => href}) when is_binary(href), do: [href]
  defp normalize_ap_ids(_), do: []

  defp reply_target_id(value) when is_binary(value), do: value
  defp reply_target_id(%{"id" => id}) when is_binary(id), do: id
  defp reply_target_id(%{"href" => href}) when is_binary(href), do: href
  defp reply_target_id([value | _]), do: reply_target_id(value)
  defp reply_target_id(_), do: nil
end

# end of addressing.ex
