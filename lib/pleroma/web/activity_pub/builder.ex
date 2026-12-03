# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.Builder do
  @moduledoc """
  This module builds the objects. Meant to be used for creating local objects.

  This module encodes our addressing policies and general shape of our objects.
  """

  alias Pleroma.Emoji
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI.ActivityDraft
  alias Pleroma.Web.Endpoint

  require Pleroma.Constants

  def accept_or_reject(%User{ap_id: ap_id}, activity, type) do
    data = %{
      "id" => response_activity_id(ap_id, activity.data["id"], type),
      "actor" => ap_id,
      "type" => type,
      "object" => activity.data["id"],
      "to" => [activity.actor]
    }

    {:ok, data, []}
  end

  def accept_or_reject(%Object{data: %{"actor" => actor}}, activity, type) do
    data = %{
      "id" => response_activity_id(actor, activity.data["id"], type),
      "actor" => actor,
      "type" => type,
      "object" => activity.data["id"],
      "to" => [activity.actor]
    }

    {:ok, data, []}
  end

  # A Follow or Join response is one protocol decision. Its identifier must
  # remain stable when an incoming worker retries after relationship state was
  # committed but before delivery work was durably inserted.
  defp response_activity_id(actor, source_id, type)
       when is_binary(actor) and is_binary(source_id) and is_binary(type) do
    digest =
      {actor, source_id, type}
      |> :erlang.term_to_binary([:deterministic])
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.url_encode64(padding: false)

    String.trim_trailing(Endpoint.url(), "/") <>
      "/activities/" <> String.downcase(type) <> "-" <> digest
  end

  defp response_activity_id(_actor, _source_id, _type), do: Utils.generate_activity_id()

  @spec reject(User.t() | Object.t(), Activity.t()) :: {:ok, map(), keyword()}
  def reject(object, rejected_activity) do
    accept_or_reject(object, rejected_activity, "Reject")
  end

  @spec accept(User.t() | Object.t(), Activity.t()) :: {:ok, map(), keyword()}
  def accept(object, accepted_activity) do
    accept_or_reject(object, accepted_activity, "Accept")
  end

  @spec follow(User.t(), User.t()) :: {:ok, map(), keyword()}
  def follow(follower, followed) do
    data = %{
      "id" => Utils.generate_activity_id(),
      "actor" => follower.ap_id,
      "type" => "Follow",
      "object" => followed.ap_id,
      "to" => [followed.ap_id]
    }

    {:ok, data, []}
  end

  defp unicode_emoji_react(_object, data, emoji) do
    data
    |> Map.put("content", emoji)
    |> Map.put("_misskey_reaction", emoji)
    |> Map.put("type", "EmojiReact")
  end

  defp add_emoji_content(data, emoji, url) do
    tag = [Emoji.build_emoji_tag({emoji, url})]
    reaction = Emoji.maybe_quote(emoji)

    data
    |> Map.put("content", reaction)
    |> Map.put("_misskey_reaction", reaction)
    |> Map.put("type", "EmojiReact")
    |> Map.put("tag", tag)
  end

  defp remote_custom_emoji_react(
         %{data: %{"reactions" => existing_reactions}},
         data,
         emoji
       ) do
    [emoji_code, instance] = String.split(Emoji.maybe_strip_name(emoji), "@")

    matching_reaction =
      Enum.find(
        existing_reactions,
        fn [name, _, url] ->
          if url != nil do
            url = URI.parse(url)
            url.host == instance && name == emoji_code
          end
        end
      )

    if matching_reaction do
      [name, _, url] = matching_reaction
      add_emoji_content(data, name, url)
    else
      {:error, "Could not react"}
    end
  end

  defp remote_custom_emoji_react(_object, _data, _emoji) do
    {:error, "Could not react"}
  end

  defp local_custom_emoji_react(data, emoji) do
    with %{file: path} = emojo <- Emoji.get(emoji) do
      url = Emoji.local_url(path)
      add_emoji_content(data, emojo.code, url)
    else
      _ -> {:error, "Emoji does not exist"}
    end
  end

  defp custom_emoji_react(object, data, emoji) do
    if String.contains?(emoji, "@") do
      remote_custom_emoji_react(object, data, emoji)
    else
      local_custom_emoji_react(data, emoji)
    end
  end

  @spec emoji_react(User.t(), Object.t(), String.t()) :: {:ok, map(), keyword()}
  def emoji_react(actor, object, emoji) do
    with {:ok, data, meta} <- object_action(actor, object) do
      reaction =
        if Emoji.is_unicode_emoji?(emoji) do
          unicode_emoji_react(object, data, emoji)
        else
          custom_emoji_react(object, data, emoji)
        end

      case reaction do
        %{} = reaction -> {:ok, strip_public_recipients(reaction), meta}
        {:error, _reason} = error -> error
      end
    end
  end

  @spec dislike(User.t(), Object.t()) :: {:ok, map(), keyword()}
  def dislike(actor, object) do
    with {:ok, data, meta} <- emoji_react(actor, object, "👎") do
      {:ok, Map.put(data, "_pleroma_reaction_type", "Dislike"), meta}
    end
  end

  @spec undo(User.t(), Activity.t()) :: {:ok, map(), keyword()}
  def undo(actor, object) do
    {:ok,
     %{
       "id" => announce_activity_id(actor, object),
       "actor" => actor.ap_id,
       "type" => "Undo",
       # A retraction describes a new event, not its target's publication time.
       "published" => Utils.make_date(),
       "object" => object.data["id"],
       "to" => object.data["to"] || [],
       "cc" => object.data["cc"] || []
     }, []}
  end

  # A Group may announce a canonical object only once at a time. Stable IDs
  # make retries, late reconciliation, and wrapped Delete delivery converge on
  # the same protocol activity instead of generating parallel announcements.
  defp announce_activity_id(
         %User{actor_type: "Group", ap_id: actor_id},
         %{data: %{"id" => object_id}}
       )
       when is_binary(actor_id) and is_binary(object_id) do
    digest =
      {actor_id, object_id, "Announce"}
      |> :erlang.term_to_binary([:deterministic])
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.url_encode64(padding: false)

    String.trim_trailing(Endpoint.url(), "/") <> "/activities/announce-" <> digest
  end

  defp announce_activity_id(_actor, _object), do: Utils.generate_activity_id()

  @spec delete(User.t(), String.t(), keyword()) :: {:ok, map(), keyword()}
  def delete(actor, object_id, opts \\ []) do
    object = Object.normalize(object_id, fetch: false)

    user = !object && User.get_cached_by_ap_id(object_id)

    bcc =
      opts
      |> Keyword.get(:bcc, [])
      |> ap_id_list()

    to =
      case {object, user} do
        {%Object{}, _} ->
          # We are deleting an object, address everyone who was originally mentioned
          ap_id_list(object.data["to"]) ++ ap_id_list(object.data["cc"])

        {_, %User{follower_address: follower_address}} ->
          # We are deleting a user, address the followers of that user
          [follower_address]

        {_, _} ->
          []
      end

    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "actor" => actor.ap_id,
       "bcc" => bcc,
       "object" => object_id,
       "to" => to,
       "type" => "Delete"
     }, []}
  end

  def create(actor, object, recipients) do
    context =
      if is_map(object) do
        object["context"]
      else
        nil
      end

    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "actor" => actor.ap_id,
       "to" => recipients,
       "object" => object,
       "type" => "Create",
       "published" => DateTime.utc_now() |> DateTime.to_iso8601()
     }
     |> Pleroma.Maps.put_if_present("context", context), []}
  end

  @spec note(ActivityDraft.t()) :: {:ok, map(), keyword()}
  def note(%ActivityDraft{} = draft) do
    data =
      %{
        "type" => "Note",
        "to" => draft.to,
        "cc" => draft.cc,
        "content" => draft.content_html,
        "summary" => draft.summary,
        "sensitive" => draft.sensitive,
        "context" => draft.context,
        "attachment" => draft.attachments,
        "actor" => draft.user.ap_id,
        "tag" => Keyword.values(draft.tags) |> Enum.uniq()
      }
      |> add_in_reply_to(draft.in_reply_to)
      |> add_quote(draft.quote_post)
      |> Map.put(
        "interactionPolicy",
        Pleroma.Web.ActivityPub.QuotePolicy.build(
          draft.user,
          effective_quote_policy(draft.visibility, draft.params[:quote_approval_policy])
        )
      )
      |> Map.merge(draft.extra)

    {:ok, data, []}
  end

  defp default_quote_policy(visibility) when visibility in ["direct", "private"], do: "nobody"
  defp default_quote_policy("unlisted"), do: "followers"
  defp default_quote_policy(_visibility), do: "public"

  defp effective_quote_policy(visibility, _requested)
       when visibility in ["direct", "private"],
       do: "nobody"

  defp effective_quote_policy(visibility, requested),
    do: requested || default_quote_policy(visibility)

  defp add_in_reply_to(object, nil), do: object

  defp add_in_reply_to(object, in_reply_to) do
    with %Object{} = in_reply_to_object <- Object.normalize(in_reply_to, fetch: false) do
      Map.put(object, "inReplyTo", in_reply_to_object.data["id"])
    else
      _ -> object
    end
  end

  defp add_quote(object, nil), do: object

  defp add_quote(object, quote_post) do
    with %Object{} = quote_object <- Object.normalize(quote_post, fetch: false) do
      object
      |> Map.put("quote", quote_object.data["id"])
      |> Map.put("quoteUrl", quote_object.data["id"])
    else
      _ -> object
    end
  end

  def quote_request(actor, quote_object, quoted_object) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "type" => "QuoteRequest",
       "actor" => actor.ap_id,
       "object" => quoted_object.data["id"],
       "instrument" => Pleroma.Web.ActivityPub.Transmogrifier.prepare_object(quote_object.data),
       "to" => [quoted_object.data["actor"]],
       "cc" => []
     }, []}
  end

  def accept_quote_request(actor, request, authorization) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "type" => "Accept",
       "actor" => actor.ap_id,
       "object" => request.data["id"],
       "result" => authorization,
       "to" => [request.data["actor"]],
       "cc" => []
     }, []}
  end

  def reject_quote_request(actor, request) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "type" => "Reject",
       "actor" => actor.ap_id,
       "object" => request.data["id"],
       "to" => [request.data["actor"]],
       "cc" => []
     }, []}
  end

  def delete_quote_authorization(actor, authorization, quote_actor) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "type" => "Delete",
       "actor" => actor.ap_id,
       "object" => authorization,
       "to" => [quote_actor],
       "cc" => []
     }, []}
  end

  def chat_message(actor, recipient, content, opts \\ []) do
    basic = %{
      "id" => Utils.generate_object_id(),
      "actor" => actor.ap_id,
      "type" => "ChatMessage",
      "to" => [recipient],
      "content" => content,
      "published" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "emoji" => Emoji.Formatter.get_emoji_map(content)
    }

    case opts[:attachment] do
      %Object{data: attachment_data} ->
        {
          :ok,
          Map.put(basic, "attachment", attachment_data),
          []
        }

      _ ->
        {:ok, basic, []}
    end
  end

  def answer(user, object, name) do
    {:ok,
     %{
       "type" => "Answer",
       "actor" => user.ap_id,
       "attributedTo" => user.ap_id,
       "cc" => [object.data["actor"]],
       "to" => [],
       "name" => name,
       "inReplyTo" => object.data["id"],
       "context" => object.data["context"],
       "published" => DateTime.utc_now() |> DateTime.to_iso8601(),
       "id" => Utils.generate_object_id()
     }, []}
  end

  @spec tombstone(String.t(), String.t()) :: {:ok, map(), keyword()}
  def tombstone(actor, id) do
    {:ok,
     %{
       "id" => id,
       "actor" => actor,
       "type" => "Tombstone"
     }, []}
  end

  @spec like(User.t(), Object.t()) :: {:ok, map(), keyword()}
  def like(actor, object) do
    with {:ok, data, meta} <- object_action(actor, object) do
      object_id = object.data["id"]

      data =
        if is_binary(object_id) do
          # A human permalink may differ from the ActivityPub object identity.
          Map.put(data, "object", object_id)
        else
          data
        end

      data =
        data
        |> Map.put("type", "Like")
        |> strip_public_recipients()

      {:ok, data, meta}
    end
  end

  defp strip_public_recipients(data) do
    public = Pleroma.Constants.as_public()

    data
    |> Map.update("to", [], &strip_recipient(&1, public))
    |> Map.update("cc", [], &strip_recipient(&1, public))
  end

  defp strip_recipient(recipients, public) when is_list(recipients) do
    Enum.reject(recipients, fn recipient -> recipient == public end)
  end

  defp strip_recipient(_recipients, _public), do: []

  @spec update(User.t(), Object.t()) :: {:ok, map(), keyword()}
  def update(actor, object) do
    # Envelope revision time is distinct from the object's content-edit date.
    # In particular, a quote authorization can change without editing content.
    published = Utils.make_date()

    {to, cc, bcc} =
      if object["type"] in Pleroma.Constants.actor_types() do
        # User updates, always public
        {[Pleroma.Constants.as_public(), actor.follower_address], [], []}
      else
        # Status updates, follow the recipients in the object
        {object["to"] || [], object["cc"] || [], update_bcc_recipients(object)}
      end

    {:ok,
     %{
       "id" => update_activity_id(actor, object),
       "type" => "Update",
       "published" => published,
       "updated" => published,
       "actor" => actor.ap_id,
       "object" => object,
       "to" => to,
       "cc" => cc,
       "bcc" => bcc
     }, []}
  end

  # Re-rendering the same edit must not create a second logical ActivityPub
  # activity at receiving servers. Include both the object identity and its
  # revision timestamp so two objects edited at the same instant remain
  # distinct. The identifier must be a real local activity route: URL fragments
  # are never sent in HTTP requests, so a peer dereferencing an actor#updates
  # identifier would receive the actor document instead of this Update.
  # Actor and profile updates without revision metadata keep the historical
  # random identifier because there is no stable revision to name.
  defp update_activity_id(
         %User{ap_id: actor_ap_id},
         %{"id" => object_ap_id, "updated" => updated}
       )
       when is_binary(actor_ap_id) and is_binary(object_ap_id) and object_ap_id != "" and
              is_binary(updated) and updated != "" do
    revision =
      :sha256
      |> :crypto.hash([object_ap_id, 0, updated])
      |> Base.url_encode64(padding: false)

    "#{Pleroma.Web.Endpoint.url()}/activities/#{revision}"
  end

  defp update_activity_id(_actor, _object), do: Utils.generate_activity_id()

  # Event participants and poll voters are intentionally blind-copy recipients.
  # A Question result must reach voters without exposing the complete voter list
  # to every recipient of the Update activity.
  defp update_bcc_recipients(object) do
    ["participations", "voters"]
    |> Enum.flat_map(fn field -> object |> Map.get(field, []) |> List.wrap() end)
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
  end

  @spec block(User.t(), User.t()) :: {:ok, map(), keyword()}
  def block(blocker, blocked) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "type" => "Block",
       "actor" => blocker.ap_id,
       "object" => blocked.ap_id,
       "to" => [blocked.ap_id]
     }, []}
  end

  @spec announce(User.t(), Object.t(), keyword()) :: {:ok, map(), keyword()}
  def announce(actor, object, options \\ []) do
    actor = refresh_group_announce_actor(actor)
    visibility = announce_visibility(object, options)

    {to, cc} =
      if actor.ap_id == Relay.ap_id() do
        {[actor.follower_address], []}
      else
        announce_recipients(actor, object, visibility)
      end

    {:ok,
     %{
       "id" => announce_activity_id(actor, object),
       "actor" => actor.ap_id,
       "object" => object.data["id"],
       "to" => to,
       "cc" => cc,
       "context" => object.data["context"],
       "type" => "Announce",
       "published" => Utils.make_date()
     }, []}
  end

  defp announce_visibility(object, options) do
    cond do
      Keyword.has_key?(options, :visibility) ->
        Keyword.fetch!(options, :visibility)

      Keyword.get(options, :public) == true ->
        "public"

      true ->
        Visibility.get_visibility(object)
    end
  end

  defp refresh_group_announce_actor(%User{ap_id: ap_id} = actor) when is_binary(ap_id) do
    case User.get_by_ap_id(ap_id) do
      %User{actor_type: "Group"} = fresh_actor -> fresh_actor
      _ -> actor
    end
  end

  defp refresh_group_announce_actor(actor), do: actor

  defp announce_recipients(
         %User{actor_type: "Group", follower_address: followers},
         _object,
         "public"
       ) do
    # Threadiverse community delivery:
    #
    # Lemmy, PieFed, Mbin, and Lotide-style communities announce accepted
    # posts to the public collection and to the community followers
    # collection. They do not address the original author directly.
    #
    # Addressing the author directly causes loops with stricter receivers:
    # the author's instance may fetch its own object while validating our
    # Announce and reject the packet because its local object shape is not
    # the same shape it expects to receive from another server.
    {[Pleroma.Constants.as_public()], [followers]}
  end

  defp announce_recipients(%User{follower_address: followers}, object, "public") do
    {[Pleroma.Constants.as_public(), object.data["actor"]], [followers]}
  end

  defp announce_recipients(
         %User{actor_type: "Group", follower_address: followers},
         _object,
         "local"
       ) do
    {[Utils.as_local_public()], [followers]}
  end

  defp announce_recipients(%User{follower_address: followers}, object, "local") do
    recipients =
      [object.data["actor"]]
      |> Enum.filter(fn addr -> String.starts_with?(addr, Pleroma.Web.Endpoint.url() <> "/") end)

    {[Utils.as_local_public() | recipients], [followers]}
  end

  defp announce_recipients(
         %User{actor_type: "Group", follower_address: followers},
         _object,
         "unlisted"
       ) do
    {[followers], [Pleroma.Constants.as_public()]}
  end

  defp announce_recipients(%User{follower_address: followers}, object, "unlisted") do
    {[followers, object.data["actor"]], [Pleroma.Constants.as_public()]}
  end

  defp announce_recipients(
         %User{actor_type: "Group", follower_address: followers},
         _object,
         "private"
       ) do
    {[followers], []}
  end

  defp announce_recipients(%User{follower_address: followers}, object, "private") do
    {[followers, object.data["actor"]], []}
  end

  defp announce_recipients(_actor, object, "direct") do
    {[object.data["actor"]], []}
  end

  defp announce_recipients(actor, object, _visibility) do
    announce_recipients(actor, object, Visibility.get_visibility(object))
  end

  @spec object_action(User.t(), Object.t()) :: {:ok, map(), keyword()}
  defp object_action(actor, object) do
    object_actor_id =
      object.data["actor"] |> ap_id_list() |> List.first() ||
        object.data
        |> CustomObject.authorities()
        |> List.first()

    object_actor = User.get_cached_by_ap_id(object_actor_id)

    # Address the actor of the object, and our actor's follower collection if the post is public.
    to =
      if Visibility.is_public?(object) do
        [actor.follower_address, object_actor_id]
      else
        [object_actor_id]
      end
      |> ap_id_list()

    # CC everyone who's been addressed in the object, except ourself and the object actor's
    # follower collection
    cc =
      (ap_id_list(object.data["to"]) ++ ap_id_list(object.data["cc"]))
      |> List.delete(actor.ap_id)
      |> List.delete(object_actor && object_actor.follower_address)

    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "actor" => actor.ap_id,
       "object" => object.data["id"],
       "to" => to,
       "cc" => cc,
       "context" => object.data["context"] || object.data["conversation"] || object.data["id"]
     }, []}
  end

  defp ap_id_list(values) when is_list(values) do
    Enum.filter(values, &is_binary/1)
  end

  defp ap_id_list(value) when is_binary(value), do: [value]
  defp ap_id_list(_), do: []

  @spec pin(User.t(), Object.t()) :: {:ok, map(), keyword()}
  def pin(%User{} = user, object) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "target" => pinned_url(user.nickname),
       "object" => object.data["id"],
       "actor" => user.ap_id,
       "type" => "Add",
       "to" => [Pleroma.Constants.as_public()],
       "cc" => [user.follower_address]
     }, []}
  end

  @spec unpin(User.t(), Object.t()) :: {:ok, map, keyword()}
  def unpin(%User{} = user, object) do
    {:ok,
     %{
       "id" => Utils.generate_activity_id(),
       "target" => pinned_url(user.nickname),
       "object" => object.data["id"],
       "actor" => user.ap_id,
       "type" => "Remove",
       "to" => [Pleroma.Constants.as_public()],
       "cc" => [user.follower_address]
     }, []}
  end

  defp pinned_url(nickname) when is_binary(nickname) do
    Pleroma.Web.Router.Helpers.activity_pub_url(Pleroma.Web.Endpoint, :pinned, nickname)
  end

  def join(actor, object, participation_message \\ nil) do
    with {:ok, data, meta} <- object_action(actor, object) do
      data =
        data
        |> Map.put("type", "Join")
        |> Map.put("participationMessage", participation_message)
        |> address_event_organizer(object)

      {:ok, data, meta}
    end
  end

  defp address_event_organizer(data, %Object{data: %{"type" => "Event"} = event}) do
    case event_actor_id(event["actor"] || event["attributedTo"]) do
      organizer when is_binary(organizer) ->
        Map.update(data, "to", [organizer], fn recipients ->
          [organizer | event_recipient_ids(recipients)] |> Enum.uniq()
        end)

      _missing ->
        data
    end
  end

  defp address_event_organizer(data, _object), do: data

  defp event_actor_id(actor) when is_binary(actor), do: actor
  defp event_actor_id(%{"id" => actor}) when is_binary(actor), do: actor
  defp event_actor_id(actors) when is_list(actors), do: Enum.find_value(actors, &event_actor_id/1)
  defp event_actor_id(_actor), do: nil

  defp event_recipient_ids(recipient) when is_binary(recipient), do: [recipient]

  defp event_recipient_ids(recipients) when is_list(recipients) do
    Enum.flat_map(recipients, &event_recipient_ids/1)
  end

  defp event_recipient_ids(%{"id" => recipient}) when is_binary(recipient), do: [recipient]
  defp event_recipient_ids(_recipients), do: []

  @spec leave(User.t(), Object.t()) :: {:ok, map(), keyword()}
  def leave(actor, object) do
    with {:ok, data, meta} <- object_action(actor, object) do
      {:ok, Map.put(data, "type", "Leave"), meta}
    end
  end

  @spec event(ActivityDraft.t()) :: {:ok, map(), keyword()}
  def event(%ActivityDraft{} = draft) do
    data =
      %{
        "type" => "Event",
        "to" => draft.to,
        "cc" => draft.cc,
        "name" => draft.params[:name],
        "content" => draft.content_html,
        "context" => draft.context,
        "attachment" => draft.attachments,
        "actor" => draft.user.ap_id,
        "tag" => Keyword.values(draft.tags) |> Enum.uniq(),
        "joinMode" => draft.params[:join_mode] || "free",
        "location" => draft.location,
        "location_id" => draft.location_id,
        "location_provider" => draft.location_provider,
        "startTime" => draft.start_time,
        "endTime" => draft.end_time,
        "timezone" => draft.params[:timezone]
      }
      |> Map.reject(fn {_key, value} -> is_nil(value) end)

    {:ok, data, []}
  end
end
