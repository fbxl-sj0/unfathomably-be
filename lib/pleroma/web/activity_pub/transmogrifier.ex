# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: transmogrifier.ex, Unfathomably ActivityPub representation conversion.
# Normalize incoming and outgoing wire shapes without granting actor authority.
# Object validation, persistence and delivery belong to their pipeline owners.

defmodule Pleroma.Web.ActivityPub.Transmogrifier do
  @moduledoc """
  A module to handle coding from internal to wire ActivityPub and back.
  """
  alias Pleroma.Activity
  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.Emoji
  alias Pleroma.GroupMembership
  alias Pleroma.Language.LanguageDetector
  alias Pleroma.Maps
  alias Pleroma.Object
  alias Pleroma.Object.Containment
  alias Pleroma.Object.Fetcher
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ActorExtensions
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.CustomActivity
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.DeleteValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.TagValidator
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Type
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.ActivityPub.VideoCommentPolicy
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.Federator

  import Pleroma.Web.CommonAPI.Utils, only: [get_valid_language: 1]
  import Pleroma.Web.Utils.Guards, only: [not_empty_string: 1]

  require Logger
  require Pleroma.Constants

  @supported_types Pleroma.Constants.activity_types() ++
                     Pleroma.Constants.status_object_types() ++
                     Pleroma.Constants.upload_object_types() ++
                     Pleroma.Constants.actor_types() ++ ["Event", "Place"]
  @canonical_object_action_types ~w(Announce ChooseAnswer EmojiReact Like)

  @doc """
  Modifies an incoming AP object (mastodon format) to our internal format.
  """
  def fix_object(object, options \\ []) do
    object
    |> strip_internal_fields()
    |> fix_actor()
    |> fix_url()
    |> fix_placeholder_title()
    |> fix_attachments()
    |> fix_context()
    |> fix_in_reply_to(options)
    |> normalize_object_tags()
    |> fix_emoji()
    |> fix_tag()
    |> fix_content_map()
    |> fix_addressing()
    |> fix_summary()
    |> maybe_add_language()
  end

  def fix_summary(%{"summary" => nil} = object) do
    Map.put(object, "summary", "")
  end

  def fix_summary(%{"summary" => _} = object) do
    # summary is present, nothing to do
    object
  end

  def fix_summary(object), do: Map.put(object, "summary", "")

  @doc """
  Removes publisher sentinel text that represents an intentionally untitled
  post rather than a title supplied by its author.

  PieFed uses this exact value internally and may include it in federated Page
  objects. Normalizing it at ingress keeps every API, feed, and frontend
  presentation consistent while preserving all genuine ActivityStreams names.
  """
  def fix_placeholder_title(%{"name" => "(content in post body)"} = object) do
    Map.delete(object, "name")
  end

  def fix_placeholder_title(object), do: object

  def fix_addressing_list(map, field) do
    addrs =
      map
      |> Map.get(field)
      |> List.wrap()
      |> Enum.map(&addressing_value/1)
      |> Enum.reject(&is_nil/1)

    Map.put(map, field, addrs)
  end

  defp addressing_value(%{"href" => value}), do: addressing_value(value)
  defp addressing_value(%{"id" => value}), do: addressing_value(value)
  defp addressing_value("Public"), do: Pleroma.Constants.as_public()
  defp addressing_value("as:Public"), do: Pleroma.Constants.as_public()
  defp addressing_value(value) when is_binary(value), do: value
  defp addressing_value(_), do: nil

  # if directMessage flag is set to true, leave the addressing alone
  def fix_explicit_addressing(%{"directMessage" => true} = object, _follower_collection),
    do: object

  def fix_explicit_addressing(%{"to" => to, "cc" => cc} = object, follower_collection)
      when is_list(to) and is_list(cc) do
    explicit_mentions =
      Utils.determine_explicit_mentions(object) ++
        [Pleroma.Constants.as_public(), follower_collection]

    explicit_to = Enum.filter(to, fn x -> x in explicit_mentions end)
    explicit_cc = Enum.filter(to, fn x -> x not in explicit_mentions end)

    final_cc =
      (cc ++ explicit_cc)
      |> Enum.filter(& &1)
      |> Enum.filter(&is_binary/1)
      |> Enum.reject(fn x -> String.ends_with?(x, "/followers") and x != follower_collection end)
      |> Enum.uniq()

    object
    |> Map.put("to", explicit_to)
    |> Map.put("cc", final_cc)
  end

  def fix_explicit_addressing(%{"to" => _, "cc" => _} = object, follower_collection) do
    object
    |> fix_addressing_list("to")
    |> fix_addressing_list("cc")
    |> fix_explicit_addressing(follower_collection)
  end

  # if as:Public is addressed, then make sure the followers collection is also addressed
  # so that the activities will be delivered to local users.
  def fix_implicit_addressing(%{"to" => to, "cc" => cc} = object, followers_collection)
      when is_list(to) and is_list(cc) and is_binary(followers_collection) do
    recipients = to ++ cc

    if followers_collection not in recipients do
      cond do
        Pleroma.Constants.as_public() in cc ->
          to = to ++ [followers_collection]
          Map.put(object, "to", to)

        Pleroma.Constants.as_public() in to ->
          cc = cc ++ [followers_collection]
          Map.put(object, "cc", cc)

        true ->
          object
      end
    else
      object
    end
  end

  def fix_implicit_addressing(%{"to" => to, "cc" => cc} = object, followers_collection)
      when not is_list(to) or not is_list(cc) do
    object
    |> fix_addressing_list("to")
    |> fix_addressing_list("cc")
    |> fix_implicit_addressing(followers_collection)
  end

  def fix_implicit_addressing(object, _followers_collection), do: object

  def fix_addressing(object) do
    {:ok, %User{follower_address: follower_collection}} =
      object
      |> Containment.get_actor()
      |> User.get_or_fetch_by_ap_id()

    object
    |> fix_addressing_list("to")
    |> fix_addressing_list("cc")
    |> fix_addressing_list("bto")
    |> fix_addressing_list("bcc")
    |> fix_explicit_addressing(follower_collection)
    |> fix_implicit_addressing(follower_collection)
  end

  def fix_actor(%{"attributedTo" => actor} = object) do
    actor = Containment.get_actor(%{"actor" => actor})

    # Objects keep actor for legacy ActivityPub compatibility. Keeping it in
    # sync with attributedTo prevents downstream validators from seeing a split
    # identity for the same object.
    object
    |> Addressing.put_attributed_groups()
    |> Addressing.put_targeted_groups()
    |> Map.put("actor", actor)
    |> Map.put("attributedTo", actor)
  end

  def fix_in_reply_to(object, options \\ [])

  def fix_in_reply_to(%{"inReplyTo" => in_reply_to} = object, options)
      when is_list(in_reply_to) do
    in_reply_to =
      Enum.find_value(in_reply_to, fn
        id when is_binary(id) -> id
        %{"id" => id} when is_binary(id) -> id
        _ -> nil
      end)

    object
    |> Map.put("inReplyTo", in_reply_to)
    |> fix_in_reply_to(options)
  end

  def fix_in_reply_to(%{"inReplyTo" => in_reply_to} = object, options)
      when not is_nil(in_reply_to) do
    in_reply_to_id = prepare_in_reply_to(in_reply_to)
    depth = (options[:depth] || 0) + 1

    if Federator.allowed_thread_distance?(depth) do
      with {:ok, replied_object} <- get_obj_helper(in_reply_to_id, options),
           %Activity{} <- Activity.get_create_by_object_ap_id(replied_object.data["id"]) do
        object
        |> Map.put("inReplyTo", replied_object.data["id"])
        |> Map.put("context", replied_object.data["context"] || object["conversation"])
        |> Map.drop(["conversation", "inReplyToAtomUri"])
      else
        e ->
          Logger.debug(
            "Couldn't fetch #{Pleroma.Helpers.UriHelper.log_safe_url(in_reply_to_id)}, error: #{Pleroma.Helpers.UriHelper.log_safe_text(e)}"
          )

          maybe_drop_unavailable_public_reply(object, in_reply_to_id, options)
      end
    else
      object
    end
  end

  def fix_in_reply_to(object, _options), do: object

  def fix_quote_url_and_maybe_fetch(object, _options \\ []) do
    normalized_object =
      Pleroma.Web.ActivityPub.ObjectValidators.CommonFixes.fix_quote_url(object)

    with %{"quoteUrl" => quote_url} when is_binary(quote_url) <- normalized_object,
         %Object{} = quoted_object <- Object.get_by_ap_id(quote_url),
         %Activity{} <- Activity.get_create_by_object_ap_id(quoted_object.data["id"]) do
      Map.put(normalized_object, "quoteUrl", quoted_object.data["id"])
    else
      _not_cached -> normalized_object
    end
  end

  defp prepare_in_reply_to(in_reply_to) do
    cond do
      is_bitstring(in_reply_to) ->
        in_reply_to

      is_map(in_reply_to) && is_bitstring(in_reply_to["id"]) ->
        in_reply_to["id"]

      is_list(in_reply_to) && is_bitstring(Enum.at(in_reply_to, 0)) ->
        Enum.at(in_reply_to, 0)

      true ->
        ""
    end
  end

  defp maybe_drop_unavailable_public_reply(object, in_reply_to_id, options) do
    if Keyword.get(options, :allow_orphaned_public_reply, false) and
         public_addressed?(object) and
         is_nil(Activity.get_create_by_object_ap_id(in_reply_to_id)) do
      # A quote can remain useful after its remote reply parent is deleted. This
      # escape hatch is only enabled by the bounded quote hydrator and only for
      # publicly addressed objects. Ordinary replies retain the edge so the
      # normal protected-thread checks remain authoritative.
      object
      |> Map.delete("inReplyTo")
      |> Map.delete("inReplyToAtomUri")
    else
      object
    end
  end

  defp public_addressed?(object) do
    public = Pleroma.Constants.as_public()
    public in List.wrap(object["to"]) or public in List.wrap(object["cc"])
  end

  def fix_context(object) do
    context = object["context"] || object["conversation"] || Utils.generate_context_id()

    object
    |> Map.put("context", context)
    |> Map.drop(["conversation"])
  end

  defp valid_media_type?(media_type) do
    is_binary(media_type) && media_type =~ Pleroma.Constants.mime_regex()
  end

  defp valid_http_url?(href) when is_binary(href) do
    match?({:ok, _}, ObjectValidators.Uri.cast(href))
  end

  defp valid_http_url?(_), do: false

  # Remote ActivityPub objects are untrusted. Keep normalization bounded while
  # allowing room for albums and specialized world objects with many files.
  @max_remote_attachments 100

  def fix_attachments(%{"attachment" => attachment} = object) when is_list(attachment) do
    attachments =
      attachment
      |> Enum.take(@max_remote_attachments)
      |> Enum.map(fn
        %{"href" => href} = data when is_binary(href) ->
          if valid_http_url?(href) do
            media_type =
              Enum.find([data["mediaType"], data["mimeType"]], &valid_media_type?/1)

            data
            |> Map.take(~w(type href mediaType name summary hreflang rel))
            |> Map.put("type", "Link")
            |> Map.put("href", href)
            |> Maps.put_if_present("mediaType", media_type)
          end

        data when is_map(data) ->
          url =
            cond do
              is_list(data["url"]) -> List.first(data["url"])
              is_map(data["url"]) -> data["url"]
              is_binary(data["url"]) -> data["url"]
              true -> nil
            end

          url_data = if is_map(url), do: url, else: %{}

          media_type =
            cond do
              valid_media_type?(url_data["mediaType"]) ->
                url_data["mediaType"]

              valid_media_type?(data["mediaType"]) ->
                data["mediaType"]

              valid_media_type?(data["mimeType"]) ->
                data["mimeType"]

              true ->
                nil
            end

          href =
            cond do
              is_binary(url) -> url
              is_binary(url_data["href"]) -> url_data["href"]
              is_binary(data["url"]) -> data["url"]
              is_binary(data["href"]) -> data["href"]
              true -> nil
            end

          if href && valid_http_url?(href) do
            attachment_url =
              %{
                "href" => href,
                "type" => Map.get(url_data, "type", "Link")
              }
              |> Maps.put_if_present("mediaType", media_type)
              |> Maps.put_if_present("width", url_data["width"] || data["width"])
              |> Maps.put_if_present("height", url_data["height"] || data["height"])

            %{
              "url" => [attachment_url],
              "type" => data["type"] || "Document"
            }
            |> Maps.put_if_present("mediaType", media_type)
            |> Maps.put_if_present("name", attachment_description(data))
            |> Maps.put_if_present("blurhash", data["blurhash"])
          else
            nil
          end

        _ ->
          nil
      end)
      |> Enum.filter(& &1)

    Map.put(object, "attachment", attachments)
  end

  def fix_attachments(%{"attachment" => attachment} = object) when is_binary(attachment) do
    object
    |> Map.put("attachment", [%{"type" => "Document", "url" => attachment}])
    |> fix_attachments()
  end

  def fix_attachments(%{"attachment" => attachment} = object) when is_map(attachment) do
    object
    |> Map.put("attachment", [attachment])
    |> fix_attachments()
  end

  def fix_attachments(object), do: object

  defp attachment_description(data) do
    [data["name"], data["summary"], data["nameMap"], data["summaryMap"]]
    |> Enum.find_value(&attachment_text/1)
  end

  defp attachment_text(value) when is_binary(value) and value != "", do: value

  defp attachment_text(%{"@value" => value}), do: attachment_text(value)

  defp attachment_text(value) when is_list(value) do
    Enum.find_value(value, &attachment_text/1)
  end

  defp attachment_text(value) when is_map(value) do
    value
    |> Enum.sort_by(fn {language, _text} -> to_string(language) end)
    |> Enum.find_value(fn {_language, text} -> attachment_text(text) end)
  end

  defp attachment_text(_), do: nil

  def fix_url(%{"url" => url} = object) when is_map(url) do
    Map.put(object, "url", url["href"])
  end

  def fix_url(%{"url" => url} = object) when is_list(url) do
    first_element = Enum.at(url, 0)

    url_string =
      cond do
        is_bitstring(first_element) -> first_element
        is_map(first_element) -> first_element["href"] || ""
        true -> ""
      end

    Map.put(object, "url", url_string)
  end

  def fix_url(object), do: object

  defp emoji_icon_url(icon) when is_binary(icon), do: icon
  defp emoji_icon_url(%{"url" => url}) when is_binary(url), do: url
  defp emoji_icon_url(%{"url" => %{"href" => href}}) when is_binary(href), do: href

  defp emoji_icon_url(%{"url" => [first | _]}) do
    cond do
      is_binary(first) -> first
      is_map(first) -> first["href"] || first["url"] || first["id"]
      true -> nil
    end
  end

  defp emoji_icon_url(%{"href" => href}) when is_binary(href), do: href
  defp emoji_icon_url(_), do: nil

  defp valid_emoji_icon_url(icon) do
    case emoji_icon_url(icon) do
      url when is_binary(url) -> if valid_http_url?(url), do: url
      _ -> nil
    end
  end

  defp normalize_object_tags(%{"tag" => tags} = object) when is_list(tags) do
    normalized_tags =
      tags
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&normalize_object_tag/1)

    Map.put(object, "tag", normalized_tags)
  end

  defp normalize_object_tags(%{"tag" => tag} = object) when is_map(tag) do
    Map.put(object, "tag", normalize_object_tag(tag))
  end

  defp normalize_object_tags(object), do: object

  defp normalize_object_tag(tag) when is_map(tag), do: TagValidator.normalize(tag)
  defp normalize_object_tag(tag), do: tag

  def fix_emoji(%{"tag" => tags} = object) when is_list(tags) do
    emoji =
      tags
      |> Enum.filter(fn data ->
        is_map(data) and data["type"] == "Emoji" and is_binary(data["name"]) and data["icon"]
      end)
      |> Enum.reduce(%{}, fn data, mapping ->
        name = String.trim(data["name"], ":")

        case valid_emoji_icon_url(data["icon"]) do
          url when is_binary(url) -> Map.put(mapping, name, url)
          _ -> mapping
        end
      end)

    Map.put(object, "emoji", emoji)
  end

  def fix_emoji(%{"tag" => %{"type" => "Emoji", "name" => raw_name} = tag} = object)
      when is_binary(raw_name) do
    name = String.trim(raw_name, ":")

    with url when is_binary(url) <- valid_emoji_icon_url(tag["icon"]) do
      Map.put(object, "emoji", %{name => url})
    else
      _ -> object
    end
  end

  def fix_emoji(object), do: object

  def fix_tag(%{"tag" => tag} = object) when is_list(tag) do
    tags =
      tag
      |> Enum.filter(fn
        %{"type" => "Hashtag", "name" => name} -> is_binary(name)
        _ -> false
      end)
      |> Enum.map(fn
        %{"name" => "#" <> hashtag} -> String.downcase(hashtag)
        %{"name" => hashtag} -> String.downcase(hashtag)
      end)

    Map.put(object, "tag", tag ++ tags)
  end

  def fix_tag(%{"tag" => %{} = tag} = object) do
    object
    |> Map.put("tag", [tag])
    |> fix_tag
  end

  def fix_tag(object), do: object

  def fix_content_map(%{"content" => content, "contentMap" => content_map} = object)
      when not_empty_string(content) and is_map(content_map),
      do: object

  def fix_content_map(%{"content" => content, "contentMap" => _} = object)
      when not_empty_string(content),
      do: Map.drop(object, ["contentMap"])

  def fix_content_map(%{"content" => content} = object) when not_empty_string(content), do: object

  def fix_content_map(%{"contentMap" => nil} = object), do: Map.drop(object, ["contentMap"])

  # content map usually only has one language so this will do for now.
  def fix_content_map(%{"contentMap" => content_map} = object) when is_map(content_map) do
    case Map.to_list(content_map) do
      [{_, content} | _] -> Map.put(object, "content", content)
      [] -> Map.drop(object, ["contentMap"])
    end
  end

  def fix_content_map(%{"contentMap" => _} = object), do: Map.drop(object, ["contentMap"])

  def fix_content_map(object), do: object

  defp fix_type(%{"type" => "Note", "inReplyTo" => reply_id, "name" => _} = object, options)
       when is_binary(reply_id) do
    if Map.get(object, "content") in [nil, ""] do
      options = Keyword.put(options, :fetch, true)

      with %Object{data: %{"type" => "Question"}} <- Object.normalize(reply_id, options) do
        Map.put(object, "type", "Answer")
      else
        _ -> object
      end
    else
      object
    end
  end

  defp fix_type(object, _options), do: object

  # Reduce the object list to find the reported user.
  defp get_reported(objects) do
    Enum.reduce_while(objects, nil, fn ap_id, _ ->
      with %User{} = user <- User.get_cached_by_ap_id(ap_id) do
        {:halt, user}
      else
        _ -> {:cont, nil}
      end
    end)
  end

  defp reject_third_party_report(%User{local: false}, %User{local: false} = account) do
    {:reject, "[Transmogrifier] third-party report: #{account.ap_id}"}
  end

  defp reject_third_party_report(_, _), do: :ok

  @misskey_reactions %{
    "like" => "👍",
    "love" => "❤️",
    "laugh" => "😆",
    "hmm" => "🤔",
    "surprise" => "😮",
    "congrats" => "🎉",
    "angry" => "💢",
    "confused" => "😥",
    "rip" => "😇",
    "pudding" => "🍮",
    "star" => "⭐"
  }

  defp misskey_like_reaction(%{"_misskey_reaction" => reaction})
       when is_binary(reaction),
       do: reaction

  defp misskey_like_reaction(%{"content" => reaction}) when is_binary(reaction) do
    misskey_like_fallback_reaction(reaction)
  end

  defp misskey_like_reaction(%{"name" => reaction}) when is_binary(reaction) do
    misskey_like_fallback_reaction(reaction)
  end

  defp misskey_like_reaction(_), do: nil

  defp misskey_like_fallback_reaction(reaction) do
    cond do
      Map.has_key?(@misskey_reactions, reaction) -> reaction
      Emoji.is_unicode_emoji?(reaction) -> reaction
      Emoji.is_custom_emoji?(reaction) -> reaction
      true -> nil
    end
  end

  def handle_incoming(data, options \\ [])

  def handle_incoming(%{"type" => types} = data, options) when is_list(types) do
    type = Type.first_known(types, @supported_types)

    if type do
      data
      |> Map.put("type", type)
      |> handle_incoming(options)
    else
      :error
    end
  end

  # JSON-LD permits an embedded object's type to be an array. Normalize it
  # before function-clause dispatch so a concrete Note, Event, or specialized
  # object is not lost behind a generic Object or vocabulary-qualified type.
  def handle_incoming(
        %{"object" => %{"type" => types} = object} = data,
        options
      )
      when is_list(types) do
    case Type.first_known(types, @supported_types) do
      type when is_binary(type) ->
        data
        |> Map.put("object", Map.put(object, "type", type))
        |> handle_incoming(options)

      _ ->
        :error
    end
  end

  # Flag objects are placed ahead of the ID check because Mastodon 2.8 and earlier send them
  # with nil ID.
  def handle_incoming(%{"type" => "Flag", "object" => objects, "actor" => actor} = data, _options) do
    with context <- data["context"] || Utils.generate_context_id(),
         content <- data["content"] || "",
         objects <- List.wrap(objects),
         %User{} = actor <- User.get_cached_by_ap_id(actor),
         # Reduce the object list to find the reported user.
         %User{} = account <- get_reported(objects),
         :ok <- reject_third_party_report(actor, account),
         # Remove the reported user from the object list.
         statuses <- Enum.filter(objects, fn ap_id -> ap_id != account.ap_id end) do
      %{
        actor: actor,
        context: context,
        account: account,
        statuses: statuses,
        content: content,
        additional: %{"cc" => [account.ap_id]}
      }
      |> ActivityPub.flag()
    end
  end

  # disallow objects with bogus IDs
  def handle_incoming(%{"id" => nil}, _options), do: :error
  def handle_incoming(%{"id" => ""}, _options), do: :error
  # length of https:// = 8, should validate better, but good enough for now.
  def handle_incoming(%{"id" => id}, _options) when is_binary(id) and byte_size(id) < 8,
    do: :error

  # Some implementations send View or Read as lightweight receipts.  We do not
  # currently store per-object remote read state, but treating these activities
  # as successfully consumed prevents harmless receipts from becoming inbox
  # retry noise.
  def handle_incoming(%{"type" => type}, _options) when type in ~w{View Read},
    do: {:ok, :ignored}

  # PeerTube sends ApproveReply after its channel moderation path accepts a
  # federated comment. The approval is useful state: it tells the local author
  # that the comment is now part of the authoritative remote discussion. Only
  # the parent Video actor or an owner advertised by that actor may attach the
  # authorization to an existing local reply.
  def handle_incoming(
        %{
          "type" => "ApproveReply",
          "id" => approval_id,
          "actor" => approver_id,
          "object" => reply_id,
          "inReplyTo" => parent_id
        },
        _options
      ) do
    with true <- valid_reply_approval_uri?(approval_id),
         true <- valid_reply_approval_uri?(approver_id),
         true <- valid_reply_approval_uri?(reply_id),
         true <- valid_reply_approval_uri?(parent_id),
         %Object{} = reply <- Object.get_by_ap_id(reply_id),
         true <- local_reply_to_parent?(reply, parent_id),
         %Object{} = parent <- Object.get_by_ap_id(parent_id),
         true <- authorized_reply_approver?(approver_id, parent),
         {:ok, _reply} <- persist_reply_approval(reply, approval_id) do
      {:ok, :ignored}
    else
      _error -> {:reject, "Invalid reply approval"}
    end
  end

  def handle_incoming(%{"type" => "Offer"} = data, _options) do
    if owncast_stream_lifecycle?(data), do: {:ok, :ignored}, else: handle_actor_activity(data)
  end

  def handle_incoming(%{"type" => "Leave"} = data, _options) do
    if owncast_stream_lifecycle?(data) do
      {:ok, :ignored}
    else
      handle_actor_activity(data)
    end
  end

  def handle_incoming(
        %{"type" => "Listen", "object" => %{"type" => "Audio"} = object} = data,
        options
      ) do
    actor = Containment.get_actor(data)

    data =
      Map.put(data, "actor", actor)
      |> fix_addressing

    with {:ok, %User{} = user} <- User.get_or_fetch_by_ap_id(data["actor"]) do
      reply_depth = (options[:depth] || 0) + 1
      options = Keyword.put(options, :depth, reply_depth)
      object = fix_object(object, options)

      params = %{
        to: data["to"],
        object: object,
        actor: user,
        context: nil,
        local: false,
        published: data["published"],
        additional: Map.take(data, ["cc", "id"])
      }

      ActivityPub.listen(params)
    else
      _e -> :error
    end
  end

  def handle_incoming(
        %{"type" => "Listen", "object" => %{"type" => "Track", "id" => track_ap_id}} =
          data,
        options
      )
      when is_binary(track_ap_id) do
    handle_incoming_track_listen(data, track_ap_id, options)
  end

  def handle_incoming(%{"type" => "Listen", "object" => track_ap_id} = data, options)
      when is_binary(track_ap_id) do
    handle_incoming_track_listen(data, track_ap_id, options)
  end

  # Rewrite misskey likes into EmojiReacts.
  def handle_incoming(%{"type" => "Like"} = data, options) do
    case misskey_like_reaction(data) do
      reaction when is_binary(reaction) ->
        data
        |> Map.put("type", "EmojiReact")
        |> Map.put("content", @misskey_reactions[reaction] || reaction)
        |> handle_incoming(options)

      _ ->
        with {:ok, data} <- resolve_object_action_reference(data, options),
             :ok <- ObjectValidator.fetch_actor_and_object(data),
             {:ok, activity, _meta} <-
               Pipeline.common_pipeline(data, local: false) do
          {:ok, activity}
        else
          e -> {:error, e}
        end
    end
  end

  # Rewrite Dislike activities into thumbs-down EmojiReacts.
  def handle_incoming(%{"type" => "Dislike"} = data, options) do
    data
    |> Map.put("type", "EmojiReact")
    |> Map.put("content", "👎")
    |> handle_incoming(options)
  end

  def handle_incoming(%{"type" => "Undo", "object" => %{"type" => "Dislike"}} = data, options) do
    data
    |> put_in(["object", "type"], "EmojiReact")
    |> put_in(["object", "content"], "👎")
    |> handle_incoming(options)
  end

  # Hubzilla distributes conversation entries with Add(Collection, Create).
  # Validate the container owner first, then use the same origin verification
  # and group reconciliation as an embedded Announce. This is not a pin or a
  # permission to apply an arbitrary collection mutation.
  def handle_incoming(
        %{
          "type" => "Add",
          "target" => %{"type" => collection_type},
          "object" => %{"type" => "Create"} = object
        } = data,
        options
      )
      when collection_type in ["Collection", "OrderedCollection"] do
    with {:ok, announce} <-
           Pleroma.Web.ActivityPub.ConversationContainer.to_announce(data),
         {:ok, object} <-
           Pleroma.Web.ActivityPub.GroupActivityVerifier.canonicalize(announce, object),
         {:ok, %Activity{} = activity} <- handle_incoming(object, options) do
      maybe_preserve_group_announce(
        announce,
        activity,
        embedded_ap_id(object["object"]),
        :late_create
      )
    end
  end

  # Hubzilla also places edits in conversation collections. The owner checks
  # above apply, while the wrapped Update follows the existing Announce path.
  def handle_incoming(
        %{
          "type" => "Add",
          "target" => %{"type" => collection_type},
          "object" => %{"type" => "Update"}
        } = data,
        options
      )
      when collection_type in ["Collection", "OrderedCollection"] do
    with {:ok, announce} <-
           Pleroma.Web.ActivityPub.ConversationContainer.to_announce(data) do
      handle_incoming(announce, options)
    end
  end

  def handle_incoming(
        %{"type" => "Announce", "object" => %{"type" => type} = object} = announce,
        options
      )
      when type in [
             "Create",
             "Like",
             "EmojiReact",
             "Dislike",
             "Undo",
             "Delete",
             "Update",
             "Add",
             "Remove",
             "Flag",
             "Lock",
             "ChooseAnswer"
           ] do
    group_verification_options =
      case User.get_cached_by_ap_id(Utils.get_ap_id(announce["actor"])) do
        %User{actor_type: "Group", local: false} ->
          [
            allow_same_origin_create_object_fallback: true,
            allow_same_origin_delete_object_fallback: true,
            allow_same_origin_vote_announce_fallback: true,
            allow_group_moderation_delete_fallback: true
          ]

        _ ->
          []
      end

    with {:ok, object} <-
           Pleroma.Web.ActivityPub.GroupActivityVerifier.canonicalize(
             announce,
             object,
             &Pleroma.Object.Fetcher.fetch_and_contain_remote_object_from_id/1,
             group_verification_options
           ) do
      object = maybe_fix_embedded_group_create_addressing(announce, object)
      object_id = embedded_ap_id(object["object"])

      existing_object = if is_binary(object_id), do: Object.get_by_ap_id(object_id)

      group_announce_mode =
        cond do
          type == "Create" and match?(%Object{}, existing_object) -> :late_create
          type == "Update" and is_binary(object_id) and is_nil(existing_object) -> :initial_update
          true -> nil
        end

      case handle_incoming(object, options) do
        {:ok, %Activity{} = activity} ->
          maybe_preserve_group_announce(
            announce,
            activity,
            object_id,
            group_announce_mode
          )

        result ->
          result
      end
    end
  end

  # PieFed uses PollVote as a compact wire format. Convert it to the standard
  # Answer representation so the existing poll validation and side effects
  # remain the only authority for accepting and recording a vote.
  def handle_incoming(
        %{
          "id" => poll_vote_id,
          "type" => "PollVote",
          "actor" => actor,
          "object" => poll_id,
          "choice_text" => choice_text
        } = data,
        options
      )
      when is_binary(poll_vote_id) and is_binary(actor) and is_binary(poll_id) and
             is_binary(choice_text) do
    with %Object{data: %{"type" => "Question"} = poll} <-
           Object.normalize(poll_id, fetch: false),
         poll_actor when is_binary(poll_actor) <- poll["actor"] || poll["attributedTo"] do
      recipients = [poll_actor]

      audience =
        data
        |> Map.get("audience")
        |> List.wrap()
        |> Enum.filter(&is_binary/1)

      answer = %{
        "id" => poll_vote_id <> "/answer",
        "type" => "Answer",
        "actor" => actor,
        "attributedTo" => actor,
        "name" => choice_text,
        "inReplyTo" => poll_id,
        "context" => poll["context"],
        "to" => [],
        "cc" => recipients,
        "audience" => audience
      }

      data
      |> Map.put("type", "Create")
      |> Map.put("object", answer)
      |> Map.put("to", [])
      |> Map.put("cc", recipients)
      |> Map.put("audience", audience)
      |> handle_incoming(options)
    else
      _ -> :error
    end
  end

  def handle_incoming(
        %{
          "type" => "Create",
          "actor" => actor,
          "object" => object_id
        } = data,
        options
      )
      when is_binary(actor) and is_binary(object_id) do
    #
    # ActivityPods publishes native Pod resources by reference.  Resolve only
    # an object on the activity actor's origin, then pass the fetched map back
    # through the ordinary Create validators.  This keeps authority, size,
    # depth, addressing, and lifecycle checks in one place and prevents a
    # linked Create from becoming an arbitrary remote fetch primitive.
    #
    case Activity.get_by_ap_id(data["id"]) do
      %Activity{} = activity ->
        {:ok, activity}

      nil ->
        with :ok <- Containment.contain_origin(object_id, %{"actor" => actor}),
             {:ok, %{"id" => ^object_id, "type" => _type} = object} <-
               Fetcher.fetch_and_contain_remote_object_from_id(object_id) do
          data
          |> Map.put("object", object)
          |> handle_incoming(options)
        else
          _reason -> :error
        end
    end
  end

  def handle_incoming(
        %{"type" => "Create", "object" => %{"type" => objtype, "id" => obj_id}} = data,
        options
      )
      when objtype in ~w{Question Answer ChatMessage Audio Video Event Article Document Note Page Image Track} do
    fetch_options = Keyword.put(options, :depth, (options[:depth] || 0) + 1)

    object =
      data["object"]
      |> strip_internal_fields()
      |> preserve_remote_document_language(data["object"])
      |> fix_type(fetch_options)
      |> fix_in_reply_to(fetch_options)
      |> fix_quote_url_and_maybe_fetch(fetch_options)
      |> maybe_add_language_from_activity(data)

    data = Map.put(data, "object", object)
    options = Keyword.put(options, :local, false)

    with {:ok, %User{}} <- ObjectValidator.fetch_actor(data),
         :ok <- maybe_prepare_event_attribution(data["object"]),
         :new <- existing_create_for_actor(obj_id, data),
         {:ok, activity, _} <- Pipeline.common_pipeline(data, options) do
      {:ok, activity}
    else
      {:existing, %Activity{} = activity} -> {:ok, activity}
      e -> e
    end
  end

  def handle_incoming(
        %{"type" => "Create", "object" => %{"type" => _type, "id" => obj_id}} = data,
        options
      )
      when is_binary(obj_id) do
    if CustomObject.custom_object?(data["object"]) do
      fetch_options = Keyword.put(options, :depth, (options[:depth] || 0) + 1)

      object =
        data["object"]
        |> strip_internal_fields()
        |> maybe_fix_custom_reply(fetch_options)
        |> maybe_add_language_from_activity(data)

      data = Map.put(data, "object", object)
      options = Keyword.put(options, :local, false)

      with {:ok, %User{}} <- ObjectValidator.fetch_actor(data),
           :new <- existing_create_for_actor(obj_id, data),
           {:ok, activity, _} <- Pipeline.common_pipeline(data, options) do
        {:ok, activity}
      else
        {:existing, %Activity{} = activity} ->
          maybe_upgrade_custom_compatibility(activity, object, data)

        e ->
          e
      end
    else
      :error
    end
  end

  def handle_incoming(
        %{"type" => "Announce", "object" => %{"type" => _type} = object} = announce,
        options
      ) do
    if CustomActivity.custom_activity?(object) do
      # The wrapper's signature authenticates the announcer, not the process
      # activity's author. Resolve a foreign author's canonical activity before
      # recording it, just as we do for ordinary group-wrapped activities.
      with {:ok, canonical} <-
             Pleroma.Web.ActivityPub.GroupActivityVerifier.canonicalize(announce, object) do
        handle_incoming(canonical, options)
      end
    else
      handle_object_action(announce, options)
    end
  end

  def handle_incoming(%{"type" => type} = data, options)
      when type in ~w{Like EmojiReact Announce Add Remove Lock ChooseAnswer} do
    handle_object_action(data, options)
  end

  def handle_incoming(
        %{"type" => "Block"} = data,
        _options
      ) do
    with {:ok, %User{}} <- ObjectValidator.fetch_actor(data),
         {:ok, %User{}} <- fetch_blocked_actor(data),
         :ok <- maybe_fetch_block_target(data),
         {:ok, activity, _} <-
           Pipeline.common_pipeline(data, local: false) do
      {:ok, activity}
    end
  end

  def handle_incoming(
        %{
          "type" => "Update",
          "actor" => actor,
          "object" => actor
        } = data,
        options
      )
      when is_binary(actor) do
    #
    # Federails and Manyfold use a linked object for self-updates of actor
    # entities. Resolve exactly that actor once, through the normal bounded
    # fetch and containment path, before applying the usual Update validator.
    # A linked Update for any other object remains unsupported because fetching
    # an arbitrary target here would weaken both authority and resource bounds.
    #
    case Activity.get_by_ap_id(data["id"]) do
      %Activity{} = activity ->
        {:ok, activity}

      nil ->
        with {:ok, %{"id" => ^actor, "type" => type} = object} <-
               Fetcher.fetch_and_contain_remote_object_from_id(actor),
             true <- type in Pleroma.Constants.actor_types() do
          data
          |> Map.put("object", object)
          |> handle_incoming(options)
        else
          _ -> :error
        end
    end
  end

  def handle_incoming(
        %{
          "type" => "Update",
          "actor" => actor,
          "object" => object_id
        } = data,
        options
      )
      when is_binary(actor) and is_binary(object_id) do
    #
    # A linked non-actor Update is safe only for an object already stored with
    # this exact authority.  ActivityPods uses this form after changing a Pod
    # resource.  Requiring the known object before dereferencing preserves the
    # stricter unknown-linked-Update boundary used for arbitrary targets.
    #
    case Activity.get_by_ap_id(data["id"]) do
      %Activity{} = activity ->
        {:ok, activity}

      nil ->
        with %Object{data: existing} <- Object.get_by_ap_id(object_id),
             true <- CustomObject.authorized?(existing, actor),
             :ok <- Containment.contain_origin(object_id, %{"actor" => actor}),
             {:ok, %{"id" => ^object_id, "type" => _type} = object} <-
               Fetcher.fetch_and_contain_remote_object_from_id(object_id) do
          data
          |> Map.put("object", object)
          |> handle_incoming(Keyword.put(options, :allow_unversioned_custom_update, true))
        else
          _reason -> handle_actor_activity(data, options)
        end
    end
  end

  def handle_incoming(
        %{
          "type" => "Accept",
          "actor" => accepting_actor,
          "object" => %{
            "id" => follow_id,
            "type" => "Follow",
            "actor" => follow_actor,
            "object" => follow_object
          }
        } = data,
        options
      )
      when is_binary(accepting_actor) and is_binary(follow_id) do
    stored_follow = Pleroma.Activity.get_by_ap_id(follow_id)

    with follower_actor when is_binary(follower_actor) <- Utils.get_ap_id(follow_actor),
         followed_actor when is_binary(followed_actor) <- Utils.get_ap_id(follow_object),
         %User{local: true} = follower <- User.get_cached_by_ap_id(follower_actor),
         %User{local: false} = followed <- User.get_cached_by_ap_id(followed_actor),
         true <-
           accepting_actor == followed.ap_id or
             (followed.actor_type == "Library" and
                followed.attributed_to_address == accepting_actor),
         %Pleroma.Activity{
           data: %{
             "type" => "Follow",
             "id" => stored_follow_id,
             "state" => "pending",
             "actor" => stored_follower,
             "object" => stored_followed
           }
         } <- stored_follow || Utils.fetch_latest_follow(follower, followed),
         true <- not is_nil(stored_follow) or stored_follow_id != follow_id,
         true <- Utils.get_ap_id(stored_follower) == follower.ap_id,
         true <- Utils.get_ap_id(stored_followed) == followed.ap_id do
      data
      |> Map.put("object", stored_follow_id)
      |> handle_incoming(options)
    else
      _ -> handle_actor_activity(data, options)
    end
  end

  def handle_incoming(
        %{
          "type" => "Accept",
          "actor" => accepting_actor,
          "object" => %{"id" => local_actor_id, "type" => object_type}
        } = data,
        options
      )
      when is_binary(accepting_actor) and is_binary(local_actor_id) do
    # Some relays return the followed local actor instead of the Follow. A
    # pending Follow to the signer is the only safe way to recover its ID.
    if object_type in Pleroma.Constants.actor_types() do
      with %User{local: true} = follower <- User.get_cached_by_ap_id(local_actor_id),
           %User{local: false} = followed <- User.get_cached_by_ap_id(accepting_actor),
           %Activity{data: %{"id" => follow_id, "state" => "pending"}} <-
             Utils.fetch_latest_follow(follower, followed) do
        data
        |> Map.put("object", follow_id)
        |> handle_incoming(options)
      else
        _ -> handle_actor_activity(data, options)
      end
    else
      handle_actor_activity(data, options)
    end
  end

  def handle_incoming(
        %{"type" => type} = data,
        options
      )
      when type in ~w{Update Follow Accept Reject Join FeatureRequest QuoteRequest} do
    handle_actor_activity(data, options)
  end

  def handle_incoming(
        %{"type" => "Delete"} = data,
        _options
      ) do
    with {:ok, activity, _} <-
           Pipeline.common_pipeline(data, local: false) do
      {:ok, activity}
    else
      {:error, {:validate, _}} = e ->
        # A missing object can still have a retained Create activity after
        # pruning. Only that state may synthesize a Tombstone and retry. Using
        # this recovery for an ordinary validation error could turn an
        # unauthorized Delete into a live-object replacement attempt.
        case DeleteValidator.classify_target(data) do
          %{
            state: :pruned_object_with_create,
            object_id: object_id,
            create_activity: %Activity{data: %{"actor" => actor}}
          } ->
            with :ok <- Containment.contain_origin(object_id, %{"actor" => data["actor"]}),
                 {:ok, tombstone_data, _} <- Builder.tombstone(actor, object_id),
                 {:ok, _tombstone} <- Object.create(tombstone_data) do
              handle_incoming(data)
            else
              _ -> e
            end

          _target ->
            e
        end

      e ->
        {:error, e}
    end
  end

  def handle_incoming(
        %{
          "type" => "Undo",
          "object" => %{"type" => "Follow", "object" => followed} = follow,
          "actor" => follower,
          "id" => id
        } = _data,
        _options
      ) do
    follow_actor =
      case follow["actor"] do
        %{"id" => actor} when is_binary(actor) -> actor
        actor when is_binary(actor) -> actor
        nil -> follower
        _actor -> nil
      end

    followed_ap_id =
      case followed do
        %{"id" => actor} when is_binary(actor) -> actor
        actor when is_binary(actor) -> actor
        _actor -> nil
      end

    with true <- follow_actor == follower,
         followed_ap_id when is_binary(followed_ap_id) <- followed_ap_id,
         %User{local: true} = followed_user <- User.get_cached_by_ap_id(followed_ap_id),
         {:ok, %User{} = follower_user} <- User.get_or_fetch_by_ap_id(follower),
         {:ok, activity} <- ActivityPub.unfollow(follower_user, followed_user, id, false),
         {:ok, _follower, _follow_activity} <- User.unfollow(follower_user, followed_user),
         {:ok, _membership} <-
           GroupMembership.sync_federated_unfollow(followed_user, follower_user) do
      {:ok, activity}
    else
      _e -> :error
    end
  end

  def handle_incoming(
        %{
          "type" => "Undo",
          "object" => %{"type" => type}
        } = data,
        _options
      )
      when type in ["Like", "EmojiReact", "Announce", "Block", "Join", "Lock"] do
    data = fix_undo_object_id(data)

    with {:ok, activity, _} <- Pipeline.common_pipeline(data, local: false) do
      {:ok, activity}
    else
      _ -> {:ok, :ignored}
    end
  end

  # For Undos that don't have the complete object attached, try to find it in our database.
  def handle_incoming(
        %{
          "type" => "Undo",
          "object" => object
        } = activity,
        options
      )
      when is_binary(object) do
    with %Activity{data: data} <- Activity.get_by_ap_id(object) do
      activity
      |> Map.put("object", data)
      |> handle_incoming(options)
    else
      _e -> {:ok, :ignored}
    end
  end

  def handle_incoming(
        %{
          "type" => "Move",
          "actor" => origin_actor,
          "object" => origin_actor,
          "target" => target_actor
        },
        _options
      ) do
    with %User{} = origin_user <- User.get_cached_by_ap_id(origin_actor),
         true <- is_binary(target_actor) and origin_user.ap_id != target_actor,
         {:ok, %User{} = target_user} <- resolve_move_target(target_actor, origin_actor),
         true <- origin_user.ap_id != target_user.ap_id,
         true <- origin_actor in List.wrap(target_user.also_known_as) do
      ActivityPub.move(origin_user, target_user, false)
    else
      _e -> :error
    end
  end

  def handle_incoming(%{"type" => _type} = data, _options) do
    if CustomActivity.custom_activity?(data), do: handle_actor_activity(data), else: :error
  end

  def handle_incoming(_, _), do: :error

  defp resolve_move_target(target_actor, origin_actor) do
    case User.get_cached_by_ap_id(target_actor) do
      %User{local: false} = target ->
        # A Move can arrive immediately after the destination adds the alias.
        # Refresh the cached destination once through normal actor containment.
        if origin_actor in List.wrap(target.also_known_as) do
          {:ok, target}
        else
          case User.fetch_by_ap_id(target_actor) do
            {:ok, %User{ap_id: ^target_actor}} = result -> result
            _ -> :error
          end
        end

      %User{} = target ->
        {:ok, target}

      nil ->
        User.get_or_fetch_by_ap_id(target_actor)
    end
  end

  # Mobilizon signs group events as the organizing member while attributing
  # the Event to the Group. Accept that useful distinction only inside one
  # remote host and only after the attributed actor resolves as a Group. This
  # avoids treating an arbitrary cross-host attribution as group authority.
  defp maybe_prepare_event_attribution(%{
         "type" => "Event",
         "actor" => actor,
         "attributedTo" => attributed_to
       })
       when is_binary(actor) and is_binary(attributed_to) and actor != attributed_to do
    with :ok <- Containment.contain_origin(attributed_to, %{"actor" => actor}),
         {:ok, %User{actor_type: "Group"}} <- User.get_or_fetch_by_ap_id(attributed_to) do
      :ok
    else
      _ -> {:error, :invalid_event_attribution}
    end
  end

  defp maybe_prepare_event_attribution(_object), do: :ok

  defp maybe_fix_custom_reply(object, options) do
    if CustomObject.timeline_object?(object) do
      fix_in_reply_to(object, options)
    else
      object
    end
  end

  defp handle_incoming_track_listen(data, track_ap_id, options) do
    actor = Containment.get_actor(data)
    data = data |> Map.put("actor", actor) |> fix_addressing()

    with {:ok, %User{} = user} <- User.get_or_fetch_by_ap_id(actor),
         {:ok, %Object{}} <- Pleroma.Object.Fetcher.fetch_object_from_id(track_ap_id, options) do
      params = %{
        to: data["to"],
        object: track_ap_id,
        actor: user,
        context: nil,
        local: false,
        published: data["published"],
        additional: Map.take(data, ["cc", "id"])
      }

      ActivityPub.listen(params)
    else
      _ -> :error
    end
  end

  defp handle_object_action(data, options \\ []) do
    with {:ok, data} <- resolve_object_action_reference(data, options),
         :ok <- ObjectValidator.fetch_actor_and_object(data),
         {:ok, activity, _meta} <-
           Pipeline.common_pipeline(data, local: false) do
      {:ok, activity}
    else
      e -> {:error, e}
    end
  end

  defp resolve_object_action_reference(
         %{"type" => type, "object" => object_id} = data,
         options
       )
       when type in @canonical_object_action_types and is_binary(object_id) do
    case Object.get_cached_by_ap_id(object_id) do
      %Object{} ->
        {:ok, data}

      nil ->
        case Fetcher.resolve_object_reference(object_id, options) do
          {:ok, %Object{data: %{"id" => canonical_id}}} when is_binary(canonical_id) ->
            {:ok, Map.put(data, "object", canonical_id)}

          {:error, _reason} = error ->
            error

          _ ->
            {:error, :remote_object_unavailable}
        end
    end
  end

  defp resolve_object_action_reference(data, _options), do: {:ok, data}

  defp existing_create_for_actor(object_id, data) do
    case Activity.get_create_by_object_ap_id(object_id) do
      nil ->
        :new

      %Activity{} = activity ->
        incoming_actor = Containment.get_actor(data)
        existing_actor = Containment.get_actor(activity.data)

        if is_binary(incoming_actor) and incoming_actor == existing_actor do
          {:existing, activity}
        else
          {:error, {:reject, :object_actor_mismatch}}
        end
    end
  end

  defp maybe_upgrade_custom_compatibility(activity, incoming_object, data) do
    actor = Containment.get_actor(data)

    with %Object{} = stored_object <- Object.get_by_ap_id(incoming_object["id"]),
         {:ok, _object, _updated?} <-
           Pleroma.Object.Updater.do_custom_compatibility_upgrade(
             stored_object,
             incoming_object,
             actor
           ) do
      {:ok, activity}
    else
      nil -> {:ok, activity}
      {:error, _reason} = error -> error
    end
  end

  defp maybe_preserve_group_announce(
         announce,
         %Activity{} = activity,
         object_id,
         mode
       ) do
    with %User{actor_type: "Group"} = group <- User.get_cached_by_ap_id(announce["actor"]),
         %Object{} = object <- Object.get_by_ap_id(object_id),
         true <- CustomObject.timeline_object?(object.data),
         true <- group_announce_required?(mode, activity, group.ap_id),
         {:ok, %Activity{} = group_announce} <-
           announce
           |> Map.put("object", object_id)
           |> Map.put_new("audience", group.ap_id)
           |> Map.put_new("published", object.data["published"] || object.data["updated"])
           |> handle_object_action() do
      {:ok, group_announce}
    else
      _ -> {:ok, activity}
    end
  end

  # Some forum servers send the post's Create before the category Announce.
  # Retain that late wrapper only when it adds group association; otherwise the
  # first-contact Create and its wrapper would render as duplicate group posts.
  defp group_announce_required?(:late_create, activity, group_ap_id) do
    activity.data
    |> embedded_recipient_set()
    |> MapSet.member?(group_ap_id)
    |> Kernel.not()
  end

  defp group_announce_required?(:initial_update, _activity, _group_ap_id), do: true
  defp group_announce_required?(_mode, _activity, _group_ap_id), do: false

  defp maybe_fix_embedded_group_create_addressing(
         %{"actor" => group_ap_id},
         %{"type" => "Create", "object" => %{} = created_object} = activity
       ) do
    with %User{actor_type: "Group"} <- User.get_cached_by_ap_id(group_ap_id),
         true <- group_is_only_added_recipient?(activity, created_object, group_ap_id) do
      created_object =
        Enum.reduce(~w[to cc bto bcc audience], created_object, fn field, object ->
          Map.put(object, field, Map.get(activity, field, []))
        end)

      Map.put(activity, "object", created_object)
    else
      _ -> activity
    end
  end

  defp maybe_fix_embedded_group_create_addressing(_announce, activity), do: activity

  defp group_is_only_added_recipient?(activity, object, group_ap_id) do
    activity_recipients = embedded_recipient_set(activity)
    object_recipients = embedded_recipient_set(object)

    MapSet.subset?(object_recipients, activity_recipients) and
      MapSet.difference(activity_recipients, object_recipients) == MapSet.new([group_ap_id])
  end

  defp embedded_recipient_set(data) do
    ~w[to cc bto bcc audience]
    |> Enum.flat_map(&embedded_recipient_values(data[&1]))
    |> MapSet.new()
  end

  defp embedded_recipient_values(values) when is_list(values) do
    Enum.filter(values, &is_binary/1)
  end

  defp embedded_recipient_values(value) when is_binary(value), do: [value]
  defp embedded_recipient_values(_value), do: []

  defp handle_actor_activity(data, options \\ []) do
    options = Keyword.put(options, :local, false)

    with {:ok, %User{}} <- ObjectValidator.fetch_actor(data),
         {:ok, activity, _} <-
           Pipeline.common_pipeline(data, options) do
      {:ok, activity}
    end
  end

  @spec get_obj_helper(String.t(), Keyword.t()) :: {:ok, Object.t()} | nil
  def get_obj_helper(id, options \\ []) do
    options = Keyword.put(options, :fetch, true)

    case Object.normalize(id, options) do
      %Object{} = object -> {:ok, object}
      _ -> nil
    end
  end

  @spec get_embedded_obj_helper(String.t() | Object.t(), User.t()) :: {:ok, Object.t()} | nil
  def get_embedded_obj_helper(%{"attributedTo" => attributed_to, "id" => object_id} = data, %User{
        ap_id: ap_id
      })
      when attributed_to == ap_id do
    with {:ok, activity} <-
           handle_incoming(%{
             "type" => "Create",
             "to" => data["to"],
             "cc" => data["cc"],
             "actor" => attributed_to,
             "object" => data
           }) do
      {:ok, Object.normalize(activity, fetch: false)}
    else
      _ -> get_obj_helper(object_id)
    end
  end

  def get_embedded_obj_helper(object_id, _) do
    get_obj_helper(object_id)
  end

  def set_reply_to_uri(%{"inReplyTo" => in_reply_to} = object) when is_binary(in_reply_to) do
    with false <- String.starts_with?(in_reply_to, "http"),
         {:ok, %{data: replied_to_object}} <- get_obj_helper(in_reply_to) do
      Map.put(object, "inReplyTo", replied_to_object["external_url"] || in_reply_to)
    else
      _e -> object
    end
  end

  def set_reply_to_uri(obj), do: obj

  @doc """
  Fedibird compatibility
  https://github.com/fedibird/mastodon/commit/dbd7ae6cf58a92ec67c512296b4daaea0d01e6ac
  """
  def set_quote_url(%{"quoteUrl" => quote_url} = object) when is_binary(quote_url) do
    object
    |> Map.put("quoteUri", quote_url)
    |> Map.put("_misskey_quote", quote_url)
    |> maybe_add_quote_fallback()
  end

  def set_quote_url(obj), do: obj

  # Structured quote fields are authoritative for capable peers. A small
  # visible link keeps the post meaningful when another implementation strips
  # unknown quote properties. This is added only to the serialized local
  # object, so the stored content and Unfathomably's own rich quote renderer do
  # not show a duplicate link.
  defp maybe_add_quote_fallback(%{"actor" => actor, "quoteUrl" => quote_url} = object)
       when is_binary(actor) and is_binary(quote_url) do
    with %Pleroma.User{local: true} <- Pleroma.User.get_cached_by_ap_id(actor),
         %URI{scheme: scheme, host: host} when scheme in ["http", "https"] and is_binary(host) <-
           URI.parse(quote_url),
         content when is_binary(content) <- object["content"] || "" do
      if String.contains?(content, quote_url) do
        object
      else
        escaped_url =
          quote_url
          |> Phoenix.HTML.html_escape()
          |> Phoenix.HTML.safe_to_string()

        fallback =
          ~s(<p class="quote-inline"><a href="#{escaped_url}" rel="nofollow noopener noreferrer">RE: #{escaped_url}</a></p>)

        separator = if String.trim(content) == "", do: "", else: "\n"
        Map.put(object, "content", content <> separator <> fallback)
      end
    else
      _ -> object
    end
  rescue
    URI.Error -> object
  end

  defp maybe_add_quote_fallback(object), do: object

  @doc """
  Inline first page of the `replies` collection,
  containing any replies in chronological order.
  """
  def set_replies(obj_data) do
    with object_ap_id when not is_nil(object_ap_id) <- obj_data["id"],
         limit when limit > 0 <-
           Pleroma.Config.get([:activitypub, :note_replies_output_limit], 0),
         collection <-
           Pleroma.Web.ActivityPub.ObjectView.render("object_replies.json", %{
             render_params: %{object_ap_id: object_ap_id, limit: limit, skip_ap_ctx: true}
           }) do
      Map.put(obj_data, "replies", collection)
    else
      0 -> Map.put(obj_data, "replies", obj_data["id"] <> "/replies")
      _ -> obj_data
    end
  end

  defp set_voters_count(%{"voters" => [_ | _] = voters} = obj) do
    obj
    |> Map.merge(%{"votersCount" => length(voters)})
    |> Map.delete("voters")
  end

  defp set_voters_count(obj), do: obj

  # ActivityStreams permits an object's id to serve as its canonical link.
  # Keep that link explicit for local objects because some video-oriented
  # peers retain `url`, rather than `id`, as the target for later comments.
  defp set_canonical_url(%{"id" => id} = object) when is_binary(id) do
    if String.starts_with?(id, Pleroma.Web.Endpoint.url() <> "/") and
         Map.get(object, "url") in [nil, ""] do
      Map.put(object, "url", id)
    else
      object
    end
  end

  defp set_canonical_url(object), do: object

  # Prepares the object of an outgoing create activity.
  def prepare_object(object) do
    original_object = object

    object
    |> add_hashtags
    |> add_mention_tags
    |> add_emoji_tags
    |> add_attributed_to
    |> maybe_add_content_map
    |> prepare_attachments
    |> set_conversation
    |> set_reply_to_uri
    |> set_quote_url
    |> set_canonical_url
    |> set_replies
    |> set_emoji_reactions
    |> set_voters_count
    |> strip_internal_fields
    # Blind delivery addresses are retained locally for routing and validation,
    # but must not be exposed in the federated or publicly rendered object.
    |> Map.drop(["bto", "bcc"])
    |> strip_internal_tags
    |> set_type
    |> maybe_process_history
    |> restore_zenpub_document_license(original_object)
    |> restore_mobilizon_event_attribution(original_object)
    |> restore_peertube_video_attribution(original_object)
    |> VideoCommentPolicy.prepare()
    |> restore_funkwhale_audio_upload(original_object)
    |> restore_wanderer_route_location(original_object)
    |> restore_wanderer_gpx_attachment(original_object)
    |> normalize_native_valueflows_proposal(original_object)
  end

  # FEP-c0e0 gives peers one bounded collection to discover reactions that
  # arrived while they were offline. Keep the collection on local post-like
  # objects only; copying a remote collection URL into an outgoing object
  # would incorrectly make this server authoritative for another origin.
  defp set_emoji_reactions(%{"id" => id, "type" => type} = object)
       when is_binary(id) and type in ["Note", "Question", "Article"] do
    if String.starts_with?(id, Pleroma.Web.Endpoint.url() <> "/objects/") do
      context =
        object
        |> Map.get("@context", "https://www.w3.org/ns/activitystreams")
        |> List.wrap()
        |> Kernel.++([
          %{"emojiReactions" => "https://w3id.org/fep/c0e0#emojiReactions"}
        ])
        |> Enum.uniq()

      object
      |> Map.put("@context", context)
      |> Map.put("emojiReactions", id <> "/emojiReactions")
    else
      object
    end
  end

  defp set_emoji_reactions(object), do: object

  # The internal media validator separates a playable representation from an
  # Audio object's browser page. Microblog clients need the browser page first;
  # library consumers need the playable Link first. Keep the generic status
  # representation browser-first and adapt explicit library representations.
  # Private Audio keeps only the playable Link to avoid advertising a page
  # that cannot be opened anonymously. It also expands the compact
  # Library, Track, Album, and ArtistCredit terms through its own JSON-LD
  # vocabulary. Preserve both pieces only for complete Funkwhale-style Audio
  # objects so unrelated native object families keep their existing terms.
  defp restore_funkwhale_audio_upload(
         prepared_object,
         %{"type" => "Audio", "library" => library, "track" => track}
       )
       when is_binary(library) and is_map(track) do
    prepared_object = put_funkwhale_audio_context(prepared_object)

    case first_prepared_audio_link(prepared_object) do
      %{} = link ->
        links =
          if public_addressed?(prepared_object) and is_binary(prepared_object["id"]) do
            # Mastodon uses the first Audio URL as the status link. The object
            # ID negotiates to JSON for peers and redirects browsers to the post.
            [
              %{"type" => "Link", "href" => prepared_object["id"], "mediaType" => "text/html"},
              link
            ]
          else
            [link]
          end

        Map.put(prepared_object, "url", links)

      nil ->
        prepared_object
    end
  end

  defp restore_funkwhale_audio_upload(prepared_object, _original_object),
    do: prepared_object

  @doc false
  def prefer_playable_audio_url(
        %{"type" => "Audio", "library" => library, "track" => %{}, "url" => urls} = object
      )
      when is_binary(library) and is_list(urls) do
    # Funkwhale selects the first URL rather than searching for an audio MIME
    # type. Reorder only existing valid links, retaining the browser URL and
    # every other representation. Generic post rendering does not call this.
    {audio, other} =
      Enum.split_with(urls, fn
        %{"href" => href, "mediaType" => media_type}
        when is_binary(href) and is_binary(media_type) ->
          not is_nil(make_prepared_audio_link(href, media_type))

        _ ->
          false
      end)

    if audio == [], do: object, else: Map.put(object, "url", audio ++ other)
  end

  def prefer_playable_audio_url(object), do: object

  defp put_funkwhale_audio_context(object) do
    context =
      object
      |> Map.get("@context", "https://www.w3.org/ns/activitystreams")
      |> List.wrap()
      |> Kernel.++(["https://funkwhale.audio/ns"])
      |> Enum.uniq()

    Map.put(object, "@context", context)
  end

  defp first_prepared_audio_link(%{"attachment" => attachments}) do
    attachments
    |> List.wrap()
    |> Enum.find_value(&prepared_audio_link/1)
  end

  defp first_prepared_audio_link(_object), do: nil

  defp prepared_audio_link(%{"url" => url, "mediaType" => media_type})
       when is_binary(url) and is_binary(media_type) do
    make_prepared_audio_link(url, media_type)
  end

  defp prepared_audio_link(%{"url" => urls}) when is_list(urls) do
    Enum.find_value(urls, fn
      %{"href" => href, "mediaType" => media_type}
      when is_binary(href) and is_binary(media_type) ->
        make_prepared_audio_link(href, media_type)

      _candidate ->
        nil
    end)
  end

  defp prepared_audio_link(_attachment), do: nil

  defp make_prepared_audio_link(href, "audio/" <> _subtype = media_type) do
    case URI.parse(href) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        %{"type" => "Link", "href" => href, "mediaType" => media_type}

      _uri ->
        nil
    end
  rescue
    _exception -> nil
  end

  defp make_prepared_audio_link(_href, _media_type), do: nil

  defp normalize_native_valueflows_proposal(prepared_object, original_object) do
    prepared_object =
      if native_top_level_valueflows_proposal?(original_object) do
        # ValueFlows uses ActivityPub's object-level context as inScopeOf. The
        # ordinary post pipeline creates a local conversation context even when a
        # coordination proposal has no economic scope. Keep that context on the
        # stored local object, but do not make a peer resolve the synthetic
        # conversation and replies collection as economic objects.
        Map.drop(prepared_object, ["context", "conversation", "replies"])
      else
        prepared_object
      end

    put_native_valueflows_wire_summary(prepared_object, original_object)
  end

  # ActivityStreams clients conventionally present summary as a content
  # warning, while ValueFlows peers use it as the Proposal or Commitment note.
  # Keep the local object free of a false spoiler and reconstruct the semantic
  # note only in the outgoing representation.
  defp put_native_valueflows_wire_summary(prepared_object, original_object) do
    if native_coordination_valueflows_object?(original_object) and
         is_binary(original_object["content"]) and original_object["content"] != "" do
      Map.put(prepared_object, "summary", original_object["content"])
    else
      prepared_object
    end
  end

  defp native_coordination_valueflows_object?(object) do
    Enum.any?(List.wrap(object["type"]), fn
      "ValueFlows:" <> _name -> true
      _type -> false
    end) and object["https://unfathomably.social/ns#family"] == "coordination"
  end

  defp normalize_native_valueflows_activity(data, object) do
    if native_top_level_valueflows_proposal?(object) do
      # Some ActivityPub transformers copy the Create activity's context back
      # onto its object. ValueFlows then interprets that value as inScopeOf, so
      # the enclosing synthetic thread context must stay local as well.
      Map.drop(data, ["context", "conversation"])
    else
      data
    end
  end

  defp native_top_level_valueflows_proposal?(object) do
    "ValueFlows:Proposal" in List.wrap(object["type"]) and
      object["https://unfathomably.social/ns#family"] == "coordination" and
      is_nil(object["inReplyTo"])
  end

  # Native routes retain bounded scalar coordinate copies for discovery and
  # editing. Rebuild the public Place from those copies when an older or partial
  # cache entry contains only its human-readable name. Wanderer consumes the
  # numeric Place values when importing the GPX Trail into its route catalogue.
  defp restore_wanderer_route_location(
         prepared_object,
         %{"https://unfathomably.social/ns#family" => "routes"} = original_object
       ) do
    location =
      case prepared_object["location"] do
        %{} = location -> location
        _location -> %{}
      end

    name = location["name"] || original_object["https://unfathomably.social/ns#location"]

    with name when is_binary(name) and name != "" <- name,
         {:ok, latitude} <-
           bounded_wanderer_coordinate(
             location["latitude"] ||
               original_object["https://unfathomably.social/ns#latitude"],
             -90.0,
             90.0
           ),
         {:ok, longitude} <-
           bounded_wanderer_coordinate(
             location["longitude"] ||
               original_object["https://unfathomably.social/ns#longitude"],
             -180.0,
             180.0
           ) do
      location =
        location
        |> Map.put("type", "Place")
        |> Map.put("name", name)
        |> Map.put("latitude", latitude)
        |> Map.put("longitude", longitude)

      Map.put(prepared_object, "location", location)
    else
      _incomplete_location -> prepared_object
    end
  end

  defp restore_wanderer_route_location(prepared_object, _original_object),
    do: prepared_object

  # Upload validation records XML files with their detected generic media
  # type. Stock Wanderer only imports a Trail's GPX attachment when the public
  # ActivityPub Document uses its historical application/xml+gpx type. Restore
  # that wire-level type from the trusted native route URL after the ordinary
  # attachment normalization has finished.
  defp restore_wanderer_gpx_attachment(
         prepared_object,
         %{"https://unfathomably.social/ns#family" => "routes"} = original_object
       ) do
    gpx_url = original_object["gpxUrl"] || prepared_object["gpxUrl"]

    if is_binary(gpx_url) and gpx_url != "" do
      attachments = List.wrap(prepared_object["attachment"])

      matching_attachment? =
        Enum.any?(attachments, fn attachment -> wanderer_attachment_url(attachment) == gpx_url end)

      attachments =
        Enum.map(attachments, fn
          %{} = attachment ->
            if wanderer_attachment_url(attachment) == gpx_url do
              attachment
              |> Map.put("type", "Document")
              |> Map.put("mediaType", "application/xml+gpx")
            else
              attachment
            end

          attachment ->
            attachment
        end)

      attachments =
        if matching_attachment? do
          attachments
        else
          attachments ++
            [
              %{
                "type" => "Document",
                "mediaType" => "application/xml+gpx",
                "url" => gpx_url
              }
            ]
        end

      Map.put(prepared_object, "attachment", attachments)
    else
      prepared_object
    end
  end

  defp restore_wanderer_gpx_attachment(prepared_object, _original_object),
    do: prepared_object

  defp wanderer_attachment_url(%{"url" => url}) when is_binary(url), do: url
  defp wanderer_attachment_url(%{"url" => url}), do: wanderer_attachment_url(url)
  defp wanderer_attachment_url(%{"href" => href}) when is_binary(href), do: href

  defp wanderer_attachment_url(values) when is_list(values),
    do: Enum.find_value(values, &wanderer_attachment_url/1)

  defp wanderer_attachment_url(_attachment), do: nil

  defp bounded_wanderer_coordinate(value, minimum, maximum) when is_number(value) do
    value = value * 1.0

    if value >= minimum and value <= maximum,
      do: {:ok, value},
      else: :error
  end

  defp bounded_wanderer_coordinate(value, minimum, maximum) when is_binary(value) do
    case Float.parse(String.trim(value)) do
      {coordinate, ""} -> bounded_wanderer_coordinate(coordinate, minimum, maximum)
      _invalid_coordinate -> :error
    end
  end

  defp bounded_wanderer_coordinate(_value, _minimum, _maximum), do: :error

  # Mobilizon authorizes an Event through its Person actor while attributing
  # the calendar entry to the organizer Group. Internal authorization remains
  # scalar and user-owned; the native organizer is reconstructed only for the
  # outgoing representation from verified local Group addressing.
  defp restore_mobilizon_event_attribution(
         %{"type" => "Event", "actor" => actor_ap_id} = prepared_object,
         original_object
       )
       when is_binary(actor_ap_id) and is_map(original_object) do
    with %User{} = author <- User.get_cached_by_ap_id(actor_ap_id),
         %User{} = organizer <- managed_local_group(original_object, author) do
      Map.put(prepared_object, "attributedTo", organizer.ap_id)
    else
      _ -> prepared_object
    end
  end

  defp restore_mobilizon_event_attribution(prepared_object, _original_object),
    do: prepared_object

  # PeerTube authorizes a Video through its Person actor but associates it with
  # a channel by serializing attributedTo as [Group, Person]. Internally we keep
  # attributedTo scalar so object authorization cannot be confused by a Group
  # entry. A locally managed addressed Group is authoritative evidence that the
  # author selected a channel, so reconstruct the native wire shape only after
  # internal addressing metadata has been stripped.
  defp restore_peertube_video_attribution(
         %{"type" => "Video", "actor" => actor_ap_id} = prepared_object,
         original_object
       )
       when is_binary(actor_ap_id) and is_map(original_object) do
    with %User{} = author <- User.get_cached_by_ap_id(actor_ap_id),
         %User{} = channel <- managed_local_group(original_object, author) do
      prepared_object
      |> Map.put("attributedTo", [
        %{"id" => channel.ap_id, "type" => "Group"},
        %{"id" => author.ap_id, "type" => author.actor_type || "Person"}
      ])
      # ActivityStreams permits one or many audience values. PeerTube's Video
      # validator accepts only the scalar channel URL, so narrow it here after
      # internal addressing and stream fanout have consumed the stored list.
      |> Map.put("audience", channel.ap_id)
      # Ordinary ActivityStreams objects use their canonical page as `url`.
      # PeerTube instead requires a top-level array of playable Link objects,
      # even though the same media is also present in `attachment`.
      |> restore_peertube_video_link()
      # PeerTube requires an updated timestamp even on an initial Video Create.
      # Keep it off the stored object so local streamers do not misclassify the
      # new status as an edit before clients have received its first update.
      |> Map.put_new("updated", prepared_object["published"])
    else
      _ -> prepared_object
    end
  end

  defp restore_peertube_video_attribution(prepared_object, _original_object),
    do: prepared_object

  defp restore_peertube_video_link(%{"attachment" => attachments} = prepared_object) do
    case Enum.find_value(List.wrap(attachments), &prepared_peertube_video_link/1) do
      %{} = link ->
        prepared_object
        |> Map.put("url", [link])
        |> put_peertube_rate_collections()

      nil ->
        prepared_object
    end
  end

  defp restore_peertube_video_link(prepared_object), do: prepared_object

  defp put_peertube_rate_collections(%{"id" => object_id} = object)
       when is_binary(object_id) do
    object
    |> Map.put("likes", object_id <> "/likes")
    |> Map.put("dislikes", object_id <> "/dislikes")
  end

  defp put_peertube_rate_collections(object), do: object

  defp prepared_peertube_video_link(
         %{"url" => href, "mediaType" => "video/" <> _subtype = media_type} = attachment
       )
       when is_binary(href) do
    case URI.parse(href) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        %{
          "type" => "Link",
          "href" => href,
          "mediaType" => media_type,
          "height" => non_negative_integer(attachment["height"]),
          "size" => non_negative_integer(attachment["size"])
        }

      _uri ->
        nil
    end
  rescue
    _exception -> nil
  end

  defp prepared_peertube_video_link(_attachment), do: nil

  defp non_negative_integer(value) when is_integer(value) and value >= 0, do: value
  defp non_negative_integer(_value), do: 0

  defp managed_local_group(original_object, %User{} = author) do
    original_object
    |> Addressing.addressed_group_ap_ids()
    |> Enum.find_value(fn ap_id ->
      case User.get_cached_by_ap_id(ap_id) do
        %User{actor_type: "Group", local: true} = group ->
          if GroupMembership.manager?(author, group), do: group

        _ ->
          nil
      end
    end)
  end

  # ZenPub's licence is a scalar `tag`, not a social hashtag. Validation records
  # the platform identity before storage, so use that classification to restore
  # the native wire shape after ordinary ActivityStreams tag preparation.
  defp restore_zenpub_document_license(prepared_object, original_object) do
    if CustomObject.zenpub_document?(original_object) do
      case Enum.find(List.wrap(original_object["tag"]), &is_binary/1) do
        license when is_binary(license) -> Map.put(prepared_object, "tag", license)
        _missing_license -> prepared_object
      end
    else
      prepared_object
    end
  end

  defp maybe_process_history(%{"formerRepresentations" => %{"orderedItems" => history}} = object) do
    # A former representation describes content history, not current action
    # authorization. Keeping a nested interactionPolicy here is misleading and
    # also exceeds the shallow JSON depth accepted by otherwise compatible
    # Pixelfed inbox workers once media metadata is present.
    processed_history =
      Enum.map(
        history,
        fn
          item when is_map(item) -> item |> prepare_object() |> Map.delete("interactionPolicy")
          item -> item
        end
      )

    put_in(object, ["formerRepresentations", "orderedItems"], processed_history)
  end

  defp maybe_process_history(object) do
    object
  end

  #  @doc
  #  """
  #  internal -> Mastodon
  #  """

  def prepare_outgoing(
        %{
          "type" => "Listen",
          "object" => object_id,
          "_pleroma_listen_track_ap_id" => track_ap_id
        } = data
      )
      when is_binary(object_id) and is_binary(track_ap_id) do
    data =
      data
      |> Map.put("object", %{"id" => track_ap_id, "type" => "Track"})
      |> Map.delete("_pleroma_listen_track_ap_id")
      |> Map.merge(Utils.make_json_ld_header(data))
      |> Map.delete("bcc")

    {:ok, data}
  end

  def prepare_outgoing(
        %{"type" => activity_type, "object" => %{"id" => _id, "type" => _type} = object} = data
      )
      when activity_type == "Create" do
    # A queued event may carry its original object rather than a reference.
    # Re-fetching it here would replace that event with a later edit.
    object = prepare_object(object)

    {:ok,
     data
     |> Map.put("object", object)
     |> normalize_native_valueflows_activity(object)
     |> Map.merge(Utils.make_json_ld_header(data))
     |> Map.delete("bcc")}
  end

  def prepare_outgoing(%{"type" => activity_type, "object" => object_id} = data)
      when activity_type in ["Create", "Listen"] do
    object =
      object_id
      |> Object.normalize(fetch: false)
      |> Map.get(:data)
      |> prepare_object

    data =
      data
      |> Map.put("object", object)
      |> normalize_native_valueflows_activity(object)
      |> Map.merge(Utils.make_json_ld_header(data))
      |> Map.delete("bcc")

    {:ok, data}
  end

  def prepare_outgoing(%{"type" => "Update", "object" => %{"type" => objtype} = object} = data)
      when objtype in Pleroma.Constants.updatable_object_types() do
    object =
      object
      |> prepare_object

    data =
      data
      |> Map.put("object", object)
      |> Map.merge(Utils.make_json_ld_header(data))
      |> Map.delete("bcc")

    {:ok, data}
  end

  def prepare_outgoing(%{"type" => "Update", "object" => %{"type" => objtype} = object} = data)
      when objtype in Pleroma.Constants.actor_types() do
    object =
      object
      |> maybe_fix_user_object()
      |> strip_internal_fields()

    data =
      data
      |> Map.put("object", object)
      |> strip_internal_fields()
      |> Map.merge(Utils.make_json_ld_header(object))
      |> Map.delete("bcc")

    {:ok, data}
  end

  def prepare_outgoing(%{"type" => "Update", "object" => %{"type" => objtype} = object} = data) do
    if CustomObject.custom_object?(object) do
      object = prepare_object(object)

      data =
        data
        |> Map.put("object", object)
        |> normalize_native_valueflows_activity(object)
        |> Map.merge(Utils.make_json_ld_header(data))
        |> Map.delete("bcc")

      {:ok, data}
    else
      raise "refusing to serve Update activity for non-updateable object type #{inspect(objtype)}"
    end
  end

  def prepare_outgoing(%{"type" => "Announce", "actor" => ap_id, "object" => _object_id} = data) do
    data =
      data
      |> maybe_expand_group_announce_object()

    data =
      case data do
        %{"object" => %{} = _object} ->
          data

        %{"object" => object_id} ->
          object =
            object_id
            |> Object.normalize(fetch: false)

          if Visibility.is_private?(object) && object.data["actor"] == ap_id do
            data |> Map.put("object", object |> Map.get(:data) |> prepare_object)
          else
            data |> maybe_fix_object_url
          end
      end

    data =
      data
      |> strip_internal_fields
      |> Map.merge(Utils.make_json_ld_header(data))
      |> Map.delete("bcc")

    {:ok, data}
  end

  # FEP-044f revocations must not disclose the grant's quote or target. Keep
  # the validated document internally for side effects, but publish its URI
  # rather than the relationship-bearing authorization document.
  def prepare_outgoing(
        %{"type" => "Delete", "object" => %{"type" => "QuoteAuthorization", "id" => id}} =
          data
      )
      when is_binary(id) do
    data
    |> Map.put("object", id)
    |> Map.delete("bcc")
    |> prepare_generic_outgoing()
  end

  #
  # A string-valued Delete object is a valid Link, but some applications use
  # that shape only for actor deletion. An embedded Tombstone is equally valid
  # ActivityStreams and lets those peers distinguish a deleted post without
  # fetching a resource that has intentionally gone away.
  #
  def prepare_outgoing(
        %{"type" => "Delete", "object" => object_id, "deleted_activity_id" => _} = data
      )
      when is_binary(object_id) do
    data
    |> Map.put("object", outgoing_tombstone(object_id))
    |> prepare_generic_outgoing()
  end

  # Mastodon requires Follow responses to embed the Follow. Other protocols,
  # including ForgeFed, require the response to retain the referenced activity.
  def prepare_outgoing(%{"type" => type} = data) when type in ["Accept", "Reject"] do
    case Activity.normalize(data["object"]) do
      %Activity{data: %{"type" => "Follow"}} = follow_activity ->
        object = %{
          "actor" => follow_activity.actor,
          "object" => follow_activity.data["object"],
          "id" => follow_activity.data["id"],
          "type" => "Follow"
        }

        data =
          data
          |> Map.put("object", object)
          |> Map.merge(Utils.make_json_ld_header(data))

        {:ok, data}

      _activity ->
        prepare_generic_outgoing(data)
    end
  end

  def prepare_outgoing(%{"type" => "Flag"} = data) do
    with {:ok, stripped_activity} <- Utils.strip_report_status_data(data),
         stripped_activity <- Utils.maybe_anonymize_reporter(stripped_activity),
         stripped_activity <- Map.merge(stripped_activity, Utils.make_json_ld_header()) do
      {:ok, stripped_activity}
    end
  end

  # Smithereen's JSON-LD converter currently fails to compact its own
  # board transaction types when the activity carries our broad shared
  # context. This activity is a Smithereen-specific transaction, so retain the
  # small vocabulary context used by Smithereen itself instead of advertising
  # unrelated extension terms that its converter cannot consume.
  def prepare_outgoing(%{"type" => type} = data)
      when type in ["TopicCreationRequest", "TopicRenameRequest"] do
    with {:ok, data} <- prepare_generic_outgoing(data) do
      smithereen_terms = %{"sm" => "http://smithereen.software/ns#", type => "sm:#{type}"}

      smithereen_terms =
        if type == "TopicRenameRequest" do
          Map.merge(smithereen_terms, %{
            "BoardTopic" => "sm:BoardTopic",
            "author" => %{"@id" => "sm:author", "@type" => "@id"},
            "firstComment" => %{"@id" => "sm:firstComment", "@type" => "@id"},
            "isLocked" => "sm:isLocked",
            "pinnedAt" => "sm:pinnedAt"
          })
        else
          smithereen_terms
        end

      context = [
        "https://www.w3.org/ns/activitystreams",
        "https://w3id.org/security/v1",
        smithereen_terms
      ]

      {:ok, Map.put(data, "@context", context)}
    end
  end

  def prepare_outgoing(%{"type" => _type} = data) do
    prepare_generic_outgoing(data)
  end

  defp prepare_generic_outgoing(data) do
    data =
      data
      |> maybe_expand_group_announce_object()
      |> maybe_expand_undo_object()
      |> prepare_native_resource_action()
      |> prepare_native_dislike()
      |> strip_internal_fields
      |> normalize_threadiverse_audience()
      |> maybe_fix_object_url
      |> Map.merge(Utils.make_json_ld_header(data))

    {:ok, data}
  end

  defp outgoing_tombstone(object_id) do
    case Object.normalize(object_id, fetch: false) do
      %Object{data: %{"id" => ^object_id, "type" => "Tombstone"} = tombstone} ->
        Map.take(tombstone, ["id", "type", "formerType", "deleted"])

      _ ->
        %{"id" => object_id, "type" => "Tombstone"}
    end
  end

  defp prepare_native_dislike(
         %{"type" => "EmojiReact", "_pleroma_reaction_type" => "Dislike"} = data
       ) do
    data
    |> Map.put("type", "Dislike")
    |> Map.drop(["content", "tag", "_misskey_reaction", "_pleroma_reaction_type"])
  end

  defp prepare_native_dislike(%{"type" => "Undo", "object" => %{} = object} = data) do
    Map.put(data, "object", prepare_native_dislike(object))
  end

  defp prepare_native_dislike(data), do: data

  # Manyfold exposes a model as an actor and also publishes a compatibility
  # Note for status-oriented clients. A favourite on that Note means a Like of
  # the model. Retarget only when the Note's canonical URL resolves to a cached
  # 3DModel actor on the same origin.
  defp prepare_native_resource_action(%{"type" => "Like", "object" => object_id} = data)
       when is_binary(object_id) do
    case native_resource_target(object_id) do
      target when is_binary(target) -> retarget_native_resource_action(data, target)
      _other -> data
    end
  end

  defp prepare_native_resource_action(
         %{
           "type" => "Undo",
           "object" => %{"type" => "Like", "object" => object_id} = object
         } = data
       )
       when is_binary(object_id) do
    case native_resource_target(object_id) do
      target when is_binary(target) ->
        data
        |> Map.put("object", retarget_native_resource_action(object, target))
        |> Map.put("to", [target])

      _other ->
        data
    end
  end

  defp prepare_native_resource_action(data), do: data

  defp retarget_native_resource_action(data, target) do
    # Manyfold applies an activity once for every local inbox that receives it.
    # Address the translated action only to the native model actor so the
    # compatibility Note author and the local user's followers do not cause the
    # same Like identifier to be counted more than once.
    data
    |> Map.put("object", target)
    |> Map.put("to", [target])
  end

  defp native_resource_target(object_id) do
    with %Object{
           data: %{
             "type" => "Note",
             "actor" => actor,
             "context" => resource_url,
             "url" => resource_url
           }
         } <- Object.get_by_ap_id(object_id),
         %User{local: false, ap_id: target, actor_extensions: extensions} <-
           User.get_by_uri(resource_url),
         "3DModel" <- ActorExtensions.concrete_type(extensions),
         true <- same_uri_origin?(object_id, actor),
         true <- same_uri_origin?(object_id, target) do
      target
    else
      _other -> nil
    end
  end

  defp same_uri_origin?(left, right) when is_binary(left) and is_binary(right) do
    left = URI.parse(left)
    right = URI.parse(right)

    is_binary(left.scheme) and is_binary(left.host) and is_binary(right.scheme) and
      is_binary(right.host) and left.scheme == right.scheme and
      String.downcase(left.host) == String.downcase(right.host) and
      (left.port || URI.default_port(left.scheme)) ==
        (right.port || URI.default_port(right.scheme))
  rescue
    URI.Error -> false
  end

  defp same_uri_origin?(_left, _right), do: false

  defp normalize_threadiverse_audience(%{"object" => %{} = object} = data) do
    data
    |> normalize_threadiverse_audience_for_activity()
    |> Map.put("object", normalize_threadiverse_audience(object))
  end

  defp normalize_threadiverse_audience(data),
    do: normalize_threadiverse_audience_for_activity(data)

  defp normalize_threadiverse_audience_for_activity(%{"audience" => []} = data) do
    Map.delete(data, "audience")
  end

  defp normalize_threadiverse_audience_for_activity(%{"audience" => [audience]} = data)
       when is_binary(audience) do
    Map.put(data, "audience", audience)
  end

  defp normalize_threadiverse_audience_for_activity(data), do: data

  defp owncast_stream_lifecycle?(%{"type" => "Offer"} = data) do
    data
    |> Map.keys()
    |> Enum.any?(&(is_binary(&1) and String.starts_with?(&1, "https://owncast.online/ns#")))
  end

  defp owncast_stream_lifecycle?(%{"type" => "Leave", "actor" => actor, "object" => object})
       when is_binary(actor) and is_binary(object) do
    actor_uri = URI.parse(actor)
    object_uri = URI.parse(object)

    is_binary(actor_uri.host) and actor_uri.host == object_uri.host and
      object_uri.path in [nil, "", "/"]
  end

  defp owncast_stream_lifecycle?(_), do: false

  defp maybe_expand_undo_object(%{"type" => "Undo", "object" => object_id} = data)
       when is_binary(object_id) do
    case Activity.get_by_ap_id(object_id) do
      %Activity{data: object} -> Map.put(data, "object", object)
      _ -> data
    end
  end

  defp maybe_expand_undo_object(data), do: data

  defp maybe_expand_group_announce_object(
         %{"type" => "Announce", "actor" => group_ap_id, "object" => object_id} = data
       )
       when is_binary(group_ap_id) and is_binary(object_id) do
    with %User{actor_type: "Group"} = group <- User.get_by_ap_id(group_ap_id),
         %Object{data: %{"type" => type} = object_data} when type in ["Article", "Note", "Page"] <-
           Object.get_by_ap_id(object_id),
         true <- group_root_object?(object_data, group_ap_id),
         author when is_binary(author) <- object_author(object_data) do
      Map.put(data, "object", group_root_create_activity(object_data, author, group))
    else
      _ -> data
    end
  end

  defp maybe_expand_group_announce_object(data), do: data

  defp group_root_object?(object_data, group_ap_id) do
    is_nil(object_data["inReplyTo"]) and
      (object_data["audience"] == group_ap_id or group_ap_id in List.wrap(object_data["to"]) or
         group_ap_id in List.wrap(object_data["cc"]))
  end

  defp object_author(%{"attributedTo" => author}) when is_binary(author), do: author
  defp object_author(%{"actor" => author}) when is_binary(author), do: author
  defp object_author(_), do: nil

  defp valid_reply_approval_uri?(uri) when is_binary(uri) and byte_size(uri) <= 2048 do
    case URI.parse(uri) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _uri ->
        false
    end
  end

  defp valid_reply_approval_uri?(_uri), do: false

  defp local_reply_to_parent?(%Object{data: data}, parent_id) do
    with ^parent_id <- data["inReplyTo"],
         actor_id when is_binary(actor_id) <- object_author(data),
         %User{local: true} <- User.get_cached_by_ap_id(actor_id) do
      true
    else
      _error -> false
    end
  end

  defp authorized_reply_approver?(approver_id, %Object{data: data}) do
    case object_author(data) do
      ^approver_id ->
        true

      channel_id when is_binary(channel_id) ->
        channel_id
        |> User.get_cached_by_ap_id()
        |> actor_advertises_attribution?(approver_id)

      _actor ->
        false
    end
  end

  defp actor_advertises_attribution?(%User{actor_extensions: extensions}, approver_id)
       when is_map(extensions) do
    extensions
    |> Map.get("attributedTo", [])
    |> List.wrap()
    |> Enum.any?(fn
      ^approver_id -> true
      %{"id" => ^approver_id} -> true
      _attribution -> false
    end)
  end

  defp actor_advertises_attribution?(_user, _approver_id), do: false

  defp persist_reply_approval(
         %Object{data: %{"replyAuthorization" => approval_id}} = reply,
         approval_id
       ),
       do: {:ok, reply}

  defp persist_reply_approval(%Object{} = reply, approval_id) do
    reply
    |> Object.change(%{data: Map.put(reply.data, "replyAuthorization", approval_id)})
    |> Object.update_and_set_cache()
  end

  defp group_root_create_activity(object_data, author, %User{} = group) do
    %{
      "id" => group_root_create_id(object_data),
      "type" => "Create",
      "actor" => author,
      "object" => group_root_post_object(object_data, author, group),
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.ap_id],
      "audience" => group.ap_id
    }
  end

  defp group_root_create_id(%{"id" => object_id}) do
    case Activity.get_create_by_object_ap_id(object_id) do
      %Activity{data: %{"id" => activity_id}} when is_binary(activity_id) -> activity_id
      _ -> object_id <> "/activity"
    end
  end

  defp group_root_post_object(object_data, author, %User{} = group) do
    object_data
    |> Map.put("type", group_root_post_type(group))
    |> Map.put("attributedTo", author)
    |> Map.delete("actor")
    |> Map.delete("bto")
    |> Map.delete("bcc")
  end

  defp group_root_post_type(%User{} = group) do
    if discourse_group_actor?(group), do: "Article", else: "Page"
  end

  defp discourse_group_actor?(%User{} = group) do
    host = uri_host(group.ap_id)

    actor_paths =
      [group.ap_id, group.inbox, group.shared_inbox]
      |> Enum.map(&uri_path/1)
      |> Enum.reject(&is_nil/1)

    profile_paths =
      [group.uri]
      |> Enum.map(&uri_path/1)
      |> Enum.reject(&is_nil/1)

    String.contains?(host || "", "discourse") or
      (Enum.any?(profile_paths, &String.starts_with?(&1, "/c/")) and
         Enum.any?(actor_paths, &String.contains?(&1, "/ap/actor/")))
  end

  defp uri_host(uri) when is_binary(uri) do
    uri
    |> URI.parse()
    |> Map.get(:host)
    |> case do
      host when is_binary(host) -> String.downcase(host)
      _ -> nil
    end
  rescue
    URI.Error -> nil
  end

  defp uri_host(_), do: nil

  defp uri_path(uri) when is_binary(uri) do
    uri
    |> URI.parse()
    |> Map.get(:path)
    |> case do
      path when is_binary(path) -> String.downcase(path)
      _ -> nil
    end
  rescue
    URI.Error -> nil
  end

  defp uri_path(_), do: nil

  def maybe_fix_object_url(%{"object" => object} = data) when is_binary(object) do
    with false <- String.starts_with?(object, "http"),
         {:fetch, {:ok, relative_object}} <- {:fetch, get_obj_helper(object)},
         %{data: %{"external_url" => external_url}} when not is_nil(external_url) <-
           relative_object do
      Map.put(data, "object", external_url)
    else
      {:fetch, e} ->
        Logger.error("Couldn't fetch #{object} #{inspect(e)}")
        data

      _ ->
        data
    end
  end

  def maybe_fix_object_url(data), do: data

  defp fix_undo_object_id(
         %{"object" => %{"type" => "Like", "actor" => actor, "object" => object}} = data
       ) do
    actor_id = embedded_actor_id(actor)
    object_id = embedded_ap_id(object)

    data =
      data
      |> maybe_put_in(["actor"], embedded_actor_id(data["actor"]))
      |> maybe_put_in(["object", "actor"], actor_id)
      |> maybe_put_in(["object", "object"], object_id)

    if is_binary(actor_id) and is_binary(object_id) do
      case Utils.get_existing_like(actor_id, %{data: %{"id" => object_id}}) do
        %Activity{data: %{"id" => like_id}} ->
          put_in(data, ["object", "id"], like_id)

        _ ->
          data
      end
    else
      data
    end
  end

  defp fix_undo_object_id(
         %{
           "object" => %{
             "type" => "EmojiReact",
             "actor" => actor,
             "object" => object_id,
             "content" => content
           }
         } = data
       ) do
    actor_id = embedded_actor_id(actor)
    object_id = embedded_ap_id(object_id)

    data =
      data
      |> maybe_put_in(["actor"], embedded_actor_id(data["actor"]))
      |> maybe_put_in(["object", "actor"], actor_id)
      |> maybe_put_in(["object", "object"], object_id)

    if is_binary(actor_id) and is_binary(object_id) do
      case Utils.get_existing_emoji_reaction(actor_id, %{data: %{"id" => object_id}}, content) do
        %Activity{data: %{"id" => reaction_id}} ->
          put_in(data, ["object", "id"], reaction_id)

        _ ->
          data
      end
    else
      data
    end
  end

  defp fix_undo_object_id(data), do: data

  defp embedded_actor_id(actor) when is_binary(actor), do: actor

  defp embedded_actor_id(%{} = actor) do
    Containment.get_actor(%{"actor" => actor})
  rescue
    _ -> nil
  end

  defp embedded_actor_id(_), do: nil

  defp embedded_ap_id(id) when is_binary(id), do: id
  defp embedded_ap_id(%{"id" => id}) when is_binary(id), do: id
  defp embedded_ap_id(_), do: nil

  defp maybe_put_in(data, _path, nil), do: data
  defp maybe_put_in(data, path, value), do: put_in(data, path, value)

  def add_hashtags(object) do
    tags =
      object
      |> Map.get("tag", [])
      |> tag_values()
      |> Enum.map(fn
        # Expand internal representation tags into AS2 tags.
        tag when is_binary(tag) ->
          %{
            "href" => Pleroma.Web.Endpoint.url() <> "/tags/#{tag}",
            "name" => "##{tag}",
            "type" => "Hashtag"
          }

        # Do not process tags which are already AS2 tag objects.
        tag when is_map(tag) ->
          tag
      end)

    Map.put(object, "tag", tags)
  end

  defp tag_values(tags) when is_list(tags) do
    Enum.filter(tags, &(is_binary(&1) or is_map(&1)))
  end

  defp tag_values(tag) when is_binary(tag) or is_map(tag), do: [tag]
  defp tag_values(_), do: []

  # Mention tags are generated during outgoing transformation so older stored
  # objects that predate mention tag persistence still federate correctly.
  def add_mention_tags(object) do
    mentioned =
      object["to"]
      |> ap_id_values()
      |> User.get_users_from_set(local_only: false)
      |> Enum.reject(fn user ->
        if FederatedTarget.group?(user) do
          not explicit_group_root_recipient?(user, object)
        else
          Addressing.suppress_implicit_mention_user?(user, object)
        end
      end)

    mentions = Enum.map(mentioned, &build_mention_tag/1)

    tags =
      object["tag"]
      |> tag_values()
      |> Enum.reject(&group_mention_tag?/1)

    Map.put(object, "tag", Enum.uniq(tags ++ mentions))
  end

  # Forum relays can require a Mention on an opening post before accepting it
  # for their Group. That is protocol addressing, not a human-visible mention:
  # API rendering still suppresses Group recipients. Require both the explicit
  # audience and a direct recipient, and leave replies and cc-only delivery
  # unchanged so this cannot turn incidental recipients into new forum roots.
  defp explicit_group_root_recipient?(%User{actor_type: "Group", ap_id: ap_id}, object) do
    object["inReplyTo"] in [nil, ""] and
      ap_id in ap_id_values(object["audience"]) and
      ap_id in ap_id_values(object["to"])
  end

  defp explicit_group_root_recipient?(_user, _object), do: false

  defp group_mention_tag?(%{"type" => "Mention", "href" => href}) when is_binary(href) do
    href
    |> User.get_cached_by_ap_id()
    |> FederatedTarget.group?()
  end

  defp group_mention_tag?(_), do: false

  defp ap_id_values(values) when is_list(values), do: Enum.flat_map(values, &ap_id_values/1)
  defp ap_id_values(value) when is_binary(value), do: [value]
  defp ap_id_values(%{"id" => value}) when is_binary(value), do: [value]
  defp ap_id_values(%{"href" => value}) when is_binary(value), do: [value]
  defp ap_id_values(_), do: []

  defp build_mention_tag(%{ap_id: ap_id, nickname: nickname} = _) do
    %{"type" => "Mention", "href" => ap_id, "name" => "@#{nickname}"}
  end

  def take_emoji_tags(%User{emoji: emoji}) do
    emoji
    |> Map.to_list()
    |> Enum.map(&Pleroma.Emoji.build_emoji_tag/1)
  end

  # Emoji tags use the stable timestamp supplied by Pleroma.Emoji.build_emoji_tag/1
  # because custom emoji packs do not consistently expose per-file mtimes.
  def add_emoji_tags(%{"emoji" => emoji} = object) do
    tags = tag_values(object["tag"])

    out =
      emoji
      |> emoji_values()
      |> Enum.map(&Pleroma.Emoji.build_emoji_tag/1)

    Map.put(object, "tag", tags ++ out)
  end

  def add_emoji_tags(object), do: object

  defp emoji_values(emoji) when is_map(emoji) do
    emoji
    |> Map.to_list()
    |> emoji_values()
  end

  defp emoji_values(emoji) when is_list(emoji) do
    Enum.filter(emoji, fn
      {name, url} when is_binary(name) and is_binary(url) -> true
      _ -> false
    end)
  end

  defp emoji_values(_), do: []

  def set_conversation(object) do
    Map.put(object, "conversation", object["context"])
  end

  def set_type(%{"type" => "Answer"} = object) do
    Map.put(object, "type", "Note")
  end

  def set_type(object), do: object

  def add_attributed_to(%{"actor" => actor} = object) when is_binary(actor) do
    object
    |> Map.put("actor", actor)
    |> Map.put("attributedTo", object["attributedTo"] || actor)
  end

  def add_attributed_to(%{"attributedTo" => attributed_to} = object)
      when is_binary(attributed_to) do
    object
    |> Map.put("actor", attributed_to)
    |> Map.put("attributedTo", attributed_to)
  end

  def add_attributed_to(object), do: object

  # ChatMessage attachments already use their client-facing shape and should not
  # be flattened like status attachments.
  def prepare_attachments(%{"type" => "ChatMessage"} = object), do: object

  def prepare_attachments(object) do
    attachments =
      object
      |> Map.get("attachment", [])
      |> List.wrap()
      |> Enum.map(&prepare_attachment/1)
      |> Enum.reject(&is_nil/1)

    Map.put(object, "attachment", attachments)
  end

  defp prepare_attachment(%{"url" => [%{"href" => href} = url | _]} = data)
       when is_binary(href) do
    if valid_http_url?(href) do
      media_type =
        Enum.find([url["mediaType"], data["mediaType"]], &valid_media_type?/1)

      %{
        "url" => href,
        "name" => data["name"],
        "type" => "Document"
      }
      |> Maps.put_if_present("mediaType", media_type)
      |> Maps.put_if_present("width", url["width"])
      |> Maps.put_if_present("height", url["height"])
      |> Maps.put_if_present("size", url["size"] || data["size"])
      |> Maps.put_if_present("blurhash", data["blurhash"])
    end
  end

  defp prepare_attachment(_), do: nil

  def strip_internal_fields(object) do
    Map.drop(object, Pleroma.Constants.object_internal_fields())
  end

  # CommonsPub/ZenPub uses an explicit language label as native publishing
  # metadata on Document resources. `language` is otherwise an internal field,
  # so retain it only in this remote standard-Document ingestion path. The
  # ordinary validator still applies the language-code and object-size bounds.
  defp preserve_remote_document_language(
         stripped_object,
         %{"type" => "Document", "language" => language}
       )
       when is_binary(language),
       do: Map.put(stripped_object, "language", language)

  defp preserve_remote_document_language(stripped_object, _original_object),
    do: stripped_object

  defp strip_internal_tags(%{"tag" => tags} = object) do
    tags = Enum.filter(tags, fn x -> is_map(x) end)

    Map.put(object, "tag", tags)
  end

  defp strip_internal_tags(object), do: object

  def maybe_fix_user_url(%{"url" => url} = data) when is_map(url) do
    Map.put(data, "url", url["href"])
  end

  def maybe_fix_user_url(data), do: data

  def maybe_fix_user_object(data), do: maybe_fix_user_url(data)

  defp fetch_blocked_actor(%{"object" => object}) when is_binary(object) do
    with {:ok, object} <- ObjectValidators.ObjectID.cast(object) do
      User.get_or_fetch_by_ap_id(object)
    end
  end

  defp fetch_blocked_actor(_), do: {:error, :not_found}

  defp maybe_fetch_block_target(%{"target" => target}) when is_binary(target) do
    case ObjectValidators.ObjectID.cast(target) do
      {:ok, target} -> User.get_or_fetch_by_ap_id(target)
      _ -> :ok
    end

    :ok
  end

  defp maybe_fetch_block_target(_), do: :ok

  defp maybe_add_content_map(%{"language" => language, "content" => content} = object)
       when not_empty_string(language) do
    Map.put(object, "contentMap", Map.put(%{}, language, content))
  end

  defp maybe_add_content_map(object), do: object

  def maybe_add_language(object) do
    language =
      get_language_from_context(object) |> get_valid_language() ||
        get_language_from_content_map(object) |> get_valid_language() ||
        get_language_from_content(object) |> get_valid_language()

    if language do
      Map.put(object, "language", language)
    else
      object
    end
  end

  def maybe_add_language_from_activity(object, activity) do
    language = get_language_from_context(activity) |> get_valid_language()

    if language do
      Map.put(object, "language", language)
    else
      object
    end
  end

  defp get_language_from_context(%{"@context" => context}) when is_list(context) do
    case context
         |> Enum.find(fn
           %{"@language" => language} -> language != "und"
           _ -> nil
         end) do
      %{"@language" => language} -> language
      _ -> nil
    end
  end

  defp get_language_from_context(_), do: nil

  defp get_language_from_content_map(%{"contentMap" => content_map, "content" => source_content})
       when is_map(content_map) do
    content_groups = Map.to_list(content_map)

    case Enum.find(content_groups, fn {_, content} -> content == source_content end) do
      {language, _} -> language
      _ -> nil
    end
  end

  defp get_language_from_content_map(_), do: nil

  defp get_language_from_content(%{"content" => content}) do
    LanguageDetector.detect(content)
  end

  defp get_language_from_content(_), do: nil
end

# end of transmogrifier.ex
