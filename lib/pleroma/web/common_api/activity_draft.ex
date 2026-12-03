# Unfathomably CommonAPI: activity_draft.ex
# Build a validated local draft with persisted reply identity and audience checks.
# Owns draft transformations, not activity persistence or federation delivery.
# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.CommonAPI.ActivityDraft do
  alias Pleroma.Activity
  alias Pleroma.Conversation.Participation
  alias Pleroma.GroupMembership
  alias Pleroma.Language.LanguageDetector
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.ContentLinks
  alias Pleroma.Web.ActivityPub.QuotePolicy
  alias Pleroma.Web.ActivityPub.ReplyPolicy
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.Utils

  import Pleroma.Web.Gettext
  import Pleroma.Web.Utils.Guards, only: [not_empty_string: 1]

  # A draft carries one status through the CommonAPI validation pipeline. Splitting
  # this state would obscure the invariant that every stage returns the same draft.
  # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
  defstruct valid?: true,
            errors: [],
            user: nil,
            params: %{},
            status: nil,
            summary: nil,
            full_payload: nil,
            attachments: [],
            in_reply_to: nil,
            in_reply_to_conversation: nil,
            quote_post: nil,
            visibility: nil,
            expires_at: nil,
            extra: nil,
            emoji: %{},
            content_html: nil,
            mentions: [],
            addressed_groups: [],
            tags: [],
            to: [],
            cc: [],
            context: nil,
            sensitive: false,
            language: nil,
            object: nil,
            preview?: false,
            changes: %{},
            location: nil,
            start_time: nil,
            end_time: nil,
            location_id: nil,
            location_provider: nil

  def new(user, params) do
    %__MODULE__{user: user}
    |> put_params(params)
  end

  def create(user, params) do
    user
    |> new(params)
    |> status()
    |> summary()
    |> with_valid(&attachments/1)
    |> expires_at()
    |> poll()
    |> with_valid(&in_reply_to/1)
    |> with_valid(&in_reply_to_conversation/1)
    |> with_valid(&quote_post/1)
    |> with_valid(&full_payload/1)
    |> with_valid(&visibility/1)
    |> with_valid(&quoting_visibility/1)
    |> with_valid(&content/1)
    |> with_valid(&to_and_cc/1)
    |> with_valid(&context/1)
    |> with_valid(&language/1)
    |> sensitive()
    |> with_valid(&object/1)
    |> preview?()
    |> with_valid(&changes/1)
    |> validate()
  end

  def listen(user, params) do
    user
    |> new(params)
    |> visibility()
    |> to_and_cc()
    |> context()
    |> listen_object()
    |> listen_target()
    |> with_valid(&changes/1)
    |> validate()
  end

  defp listen_object(%__MODULE__{} = draft) do
    object =
      case draft.params[:track_ap_id] do
        track_ap_id when is_binary(track_ap_id) and track_ap_id != "" ->
          track_ap_id

        _ ->
          external_link = draft.params[:externalLink] || draft.params[:url]

          draft.params
          |> Map.take([:album, :artist, :title, :length])
          |> Map.new(fn {key, value} -> {to_string(key), value} end)
          |> maybe_put_external_link(external_link)
          |> Map.put("type", "Audio")
          |> Map.put("to", draft.to)
          |> Map.put("cc", draft.cc)
          |> Map.put("actor", draft.user.ap_id)
      end

    %__MODULE__{draft | object: object}
  end

  defp listen_target(
         %__MODULE__{
           params: %{track_ap_id: track_ap_id},
           visibility: visibility
         } = draft
       )
       when not_empty_string(track_ap_id) and visibility in ["public", "unlisted"] do
    case listen_target_object(draft, track_ap_id) do
      %Object{data: %{"actor" => actor}} when is_binary(actor) and actor != draft.user.ap_id ->
        %__MODULE__{draft | cc: Enum.uniq([actor | draft.cc])}

      _ ->
        draft
    end
  end

  defp listen_target(%__MODULE__{} = draft), do: draft

  # A playable Audio can reference a Track that is not cached independently.
  # CommonAPI supplies the already-authorized source object internally; JSON
  # input cannot construct this Ecto struct. Require an exact Track reference
  # before using its publisher, and never fetch a remote object here.
  defp listen_target_object(
         %__MODULE__{params: %{listen_source_object: %Object{data: data} = object}},
         track_ap_id
       )
       when is_map(data) do
    reference =
      case data["track"] do
        %{"id" => id} -> id
        id when is_binary(id) -> id
        _ -> nil
      end

    if data["id"] == track_ap_id or reference == track_ap_id,
      do: object,
      else: Object.get_cached_by_ap_id(track_ap_id)
  end

  defp listen_target_object(_draft, track_ap_id), do: Object.get_cached_by_ap_id(track_ap_id)

  defp maybe_put_external_link(object, nil), do: object

  defp maybe_put_external_link(object, external_link),
    do: Map.put(object, "externalLink", external_link)

  @spec event(any, map) :: {:error, any} | {:ok, %{:valid? => true, optional(any) => any}}
  def event(user, params, location \\ nil) do
    user
    |> new(params)
    |> status()
    |> visibility()
    |> content()
    |> with_valid(&event_organizer/1)
    |> to_and_cc()
    |> context()
    |> with_valid(&language/1)
    |> with_valid(&event_banner/1)
    |> event_location(location)
    |> with_valid(&event_date/1)
    |> event_object()
    |> with_valid(&changes/1)
    |> validate()
  end

  defp event_object(%__MODULE__{} = draft) do
    emoji = Map.merge(Pleroma.Emoji.Formatter.get_emoji_map(draft.full_payload), draft.emoji)

    {:ok, event_data, _meta} = Builder.event(draft)

    object =
      event_data
      |> Addressing.put_addressed_groups(draft.addressed_groups)
      |> Map.put("emoji", emoji)
      |> Map.put("source", source_representation(draft))
      |> Map.put("generator", draft.params[:generator])
      |> Map.put("content_type", draft.params[:content_type])
      |> Map.put("language", draft.language)

    %__MODULE__{draft | object: object}
  end

  defp event_organizer(%__MODULE__{addressed_groups: []} = draft), do: draft

  defp event_organizer(%__MODULE__{addressed_groups: [group_ap_id]} = draft) do
    case User.get_cached_by_ap_id(group_ap_id) do
      %User{actor_type: "Group", local: true} = group ->
        case GroupMembership.require_manager(draft.user, group) do
          :ok -> draft
          _ -> add_error(draft, dgettext("errors", "Only group managers can host an event"))
        end

      %User{actor_type: "Group"} ->
        draft

      _ ->
        add_error(draft, dgettext("errors", "The selected event organizer is unavailable"))
    end
  end

  defp event_organizer(%__MODULE__{} = draft) do
    add_error(draft, dgettext("errors", "An event can have only one organizer"))
  end

  defp put_params(%__MODULE__{} = draft, params) do
    params = Map.put_new(params, :in_reply_to_status_id, params[:in_reply_to_id])
    %__MODULE__{draft | params: params}
  end

  defp status(%__MODULE__{params: params} = draft) do
    case Map.get(params, :status, "") do
      status when is_binary(status) -> %__MODULE__{draft | status: String.trim(status)}
      nil -> %__MODULE__{draft | status: ""}
      _other -> add_error(draft, dgettext("errors", "The status must be text"))
    end
  end

  defp summary(%__MODULE__{params: params} = draft) do
    %__MODULE__{draft | summary: Map.get(params, :spoiler_text, "")}
  end

  defp full_payload(%__MODULE__{status: status, summary: summary} = draft) do
    full_payload = String.trim(status <> summary)

    case Utils.validate_character_limit(
           full_payload,
           draft.attachments,
           structured_content?(draft)
         ) do
      :ok -> %__MODULE__{draft | full_payload: full_payload}
      {:error, message} -> add_error(draft, message)
    end
  end

  defp structured_content?(%__MODULE__{quote_post: %Activity{}}), do: true

  defp structured_content?(%__MODULE__{extra: extra}) when is_map(extra) do
    Enum.any?(["oneOf", "anyOf", :oneOf, :anyOf], fn key ->
      case Map.get(extra, key) do
        [_first | _rest] -> true
        _other -> false
      end
    end)
  end

  defp structured_content?(%__MODULE__{}), do: false

  defp attachments(%__MODULE__{params: params} = draft) do
    attachments = Utils.attachments_from_ids(params, draft.user)
    draft = %__MODULE__{draft | attachments: attachments}

    case Utils.validate_attachments_count(attachments) do
      :ok -> draft
      {:error, message} -> add_error(draft, message)
    end
  end

  defp in_reply_to(%__MODULE__{params: %{in_reply_to_status_id: ""}} = draft), do: draft

  defp in_reply_to(%__MODULE__{params: %{in_reply_to_status_id: id}} = draft)
       when is_binary(id) do
    with %Activity{} = activity <- Activity.get_by_id(id),
         true <- Visibility.visible_for_user?(activity, draft.user),
         {_, type} when type in ["Create", "Announce"] <- {:type, activity.data["type"]},
         :ok <- ReplyPolicy.allowed?(activity, draft.user) do
      %__MODULE__{draft | in_reply_to: activity}
    else
      nil ->
        add_error(draft, dgettext("errors", "The post being replied to was deleted"))

      false ->
        add_error(draft, dgettext("errors", "Record not found"))

      {:type, type} ->
        add_error(
          draft,
          dgettext("errors", "Can only reply to posts, not %{type} activities",
            type: inspect(type)
          )
        )

      {:error, :locked} ->
        add_error(draft, dgettext("errors", "The discussion is locked"))
    end
  end

  defp in_reply_to(%__MODULE__{params: %{in_reply_to_status_id: %Activity{id: id}}} = draft)
       when not_empty_string(id) do
    # Protocol adapters may already hold a parent struct. Its cached fields
    # are not authority: use the persisted identity and the same visibility,
    # activity-type and reply-policy checks as an ordinary status-ID request.
    in_reply_to(%__MODULE__{draft | params: Map.put(draft.params, :in_reply_to_status_id, id)})
  end

  defp in_reply_to(%__MODULE__{params: %{in_reply_to_status_id: %Activity{}}} = draft),
    do: add_error(draft, dgettext("errors", "The post being replied to was deleted"))

  defp in_reply_to(%__MODULE__{} = draft), do: draft

  defp quote_post(%__MODULE__{params: %{quoted_status_id: id}} = draft)
       when not_empty_string(id) do
    case Activity.get_by_id_with_object(id) do
      %Activity{} = activity ->
        %__MODULE__{draft | quote_post: activity}

      _ ->
        draft
    end
  end

  defp quote_post(%__MODULE__{params: %{quote_id: id}} = draft) when not_empty_string(id) do
    quote_post(%__MODULE__{draft | params: Map.put(draft.params, :quoted_status_id, id)})
  end

  defp quote_post(%__MODULE__{} = draft), do: draft

  defp in_reply_to_conversation(%__MODULE__{} = draft) do
    in_reply_to_conversation = Participation.get(draft.params[:in_reply_to_conversation_id])
    %__MODULE__{draft | in_reply_to_conversation: in_reply_to_conversation}
  end

  defp visibility(%__MODULE__{params: params} = draft) do
    case CommonAPI.get_visibility(params, draft.in_reply_to, draft.in_reply_to_conversation) do
      {visibility, "direct"} when visibility != "direct" ->
        add_error(draft, dgettext("errors", "The message visibility must be direct"))

      {visibility, _} ->
        %__MODULE__{draft | visibility: visibility}
    end
  end

  defp quoting_visibility(%__MODULE__{quote_post: %Activity{}} = draft) do
    with %Object{} = object <- Object.normalize(draft.quote_post, fetch: false),
         decision when decision in [:automatic, :manual] <-
           QuotePolicy.decision(object, draft.user) do
      quoted_visibility = Pleroma.Web.ActivityPub.Visibility.get_visibility(object)

      %__MODULE__{
        draft
        | visibility: CommonAPI.restrict_visibility(draft.visibility, quoted_visibility)
      }
    else
      _ -> add_error(draft, dgettext("errors", "This post cannot be quoted"))
    end
  end

  defp quoting_visibility(%__MODULE__{} = draft), do: draft

  defp expires_at(%__MODULE__{} = draft) do
    case CommonAPI.check_expiry_date(draft.params[:expires_in]) do
      {:ok, expires_at} -> %__MODULE__{draft | expires_at: expires_at}
      {:error, message} -> add_error(draft, message)
    end
  end

  defp poll(%__MODULE__{} = draft) do
    case Utils.make_poll_data(draft.params) do
      {:ok, {poll, poll_emoji}} ->
        %__MODULE__{draft | extra: poll, emoji: Map.merge(draft.emoji, poll_emoji)}

      {:error, message} ->
        add_error(draft, message)
    end
  end

  defp content(%__MODULE__{mentions: mentions} = draft) do
    {content_html, mentioned_users, tags} = Utils.make_content_html(draft)

    mentioned_ap_ids =
      Enum.map(mentioned_users, fn {_, mentioned_user} -> mentioned_user.ap_id end)

    with {:ok, explicit_group_ap_ids} <-
           Utils.get_addressed_group_ap_ids(draft.params, draft.user),
         group_ap_ids <-
           Enum.uniq(explicit_group_ap_ids ++ replied_to_group_ap_ids(draft)),
         {:ok, group_ap_ids} <-
           Utils.validate_addressed_group_ap_ids(group_ap_ids, draft.user) do
      mentions =
        mentions
        |> Kernel.++(mentioned_ap_ids)
        |> Kernel.++(quote_mentions(draft))
        |> Utils.get_addressed_users(draft.params[:to])
        |> Enum.uniq()

      %__MODULE__{
        draft
        | content_html: content_html,
          mentions: mentions,
          addressed_groups: group_ap_ids,
          tags: tags
      }
    else
      {:error, :group_not_found} ->
        add_error(draft, dgettext("errors", "Group target was not found"))

      {:error, :group_forbidden} ->
        add_error(draft, dgettext("errors", "You cannot post to this group"))
    end
  end

  defp quote_mentions(%__MODULE__{quote_post: %Activity{} = quote_post}) do
    with %Object{data: %{"actor" => actor}} when is_binary(actor) <-
           Object.normalize(quote_post, fetch: false) do
      [actor]
    else
      _ -> []
    end
  end

  defp quote_mentions(%__MODULE__{}), do: []

  # A private reply may retain its parent without addressing the parent's group.
  # Explicit group targets still go through the ordinary permission checks.
  defp replied_to_group_ap_ids(%__MODULE__{visibility: "direct"}), do: []

  defp replied_to_group_ap_ids(%__MODULE__{in_reply_to: %Activity{} = activity}) do
    with %Object{data: data} <- Object.normalize(activity, fetch: false) do
      Addressing.addressed_group_ap_ids(data)
    else
      _ -> []
    end
  end

  defp replied_to_group_ap_ids(%__MODULE__{}), do: []

  defp to_and_cc(%__MODULE__{} = draft) do
    {to, cc} = Utils.get_to_and_cc(draft)
    %__MODULE__{draft | to: to, cc: cc}
  end

  defp context(%__MODULE__{} = draft) do
    context = Utils.make_context(draft.in_reply_to, draft.in_reply_to_conversation)
    %__MODULE__{draft | context: context}
  end

  defp sensitive(%__MODULE__{} = draft) do
    sensitive =
      Pleroma.Web.Utils.Params.truthy_param?(
        Map.get(draft.params, :sensitive, Pleroma.User.PostingDefaults.sensitive(draft.user))
      ) ||
        Enum.any?(draft.tags, &nsfw_tag?/1)

    %__MODULE__{draft | sensitive: sensitive}
  end

  defp nsfw_tag?({_tag_text, "nsfw"}), do: true
  defp nsfw_tag?({_tag_text, tag}) when is_binary(tag), do: String.downcase(tag) == "nsfw"
  defp nsfw_tag?(_), do: false

  defp language(%__MODULE__{} = draft) do
    language =
      Utils.get_valid_language(
        Map.get(draft.params, :language, Pleroma.User.PostingDefaults.language(draft.user))
      ) ||
        LanguageDetector.detect(
          draft.content_html <> " " <> (draft.summary || draft.params[:name])
        )

    %__MODULE__{draft | language: language}
  end

  defp object(%__MODULE__{} = draft) do
    emoji = Map.merge(Pleroma.Emoji.Formatter.get_emoji_map(draft.full_payload), draft.emoji)

    # Sometimes people create posts with subject containing emoji,
    # since subjects are usually copied this will result in a broken
    # subject when someone replies from an instance that does not have
    # the emoji or has it under different shortcode. This is an attempt
    # to mitigate this by copying emoji from inReplyTo if they are present
    # in the subject.
    summary_emoji =
      with %Activity{} <- draft.in_reply_to,
           %Object{data: %{"tag" => [_ | _] = tag}} <- Object.normalize(draft.in_reply_to) do
        Enum.reduce(tag, %{}, fn
          %{"type" => "Emoji", "name" => name, "icon" => %{"url" => url}}, acc ->
            if String.contains?(draft.summary, name) do
              Map.put(acc, name, url)
            else
              acc
            end

          _, acc ->
            acc
        end)
      else
        _ -> %{}
      end

    emoji = Map.merge(emoji, summary_emoji)

    media_type = Utils.get_content_type(draft.params[:content_type])
    {:ok, note_data, _meta} = Builder.note(draft)

    object =
      note_data
      |> Addressing.put_addressed_groups(draft.addressed_groups)
      |> maybe_put_group_wall_target(draft)
      |> maybe_put_board_topic_reply_target(draft)
      |> Map.put("emoji", emoji)
      |> Map.put("source", source_representation(draft, media_type))
      |> maybe_put("htmlMfm", true, media_type == "text/x.misskeymarkdown")
      |> Map.put("generator", draft.params[:generator])
      |> Map.put("content_type", draft.params[:content_type])
      |> Map.put("language", draft.language)
      |> maybe_put_group_root_post_type(draft)

    %__MODULE__{draft | object: object}
  end

  defp source_representation(draft, media_type \\ nil) do
    media_type = media_type || Utils.get_content_type(draft.params[:content_type])

    %{
      "content" =>
        ContentLinks.normalize_source(draft.status, media_type, Pleroma.Web.Endpoint.url()),
      "mediaType" => media_type
    }
  end

  # Threadiverse software expects group roots to have a concise title even
  # when the local client only supplied body text.
  @group_root_name_limit 200

  defp maybe_put_group_root_post_type(
         object,
         %__MODULE__{addressed_groups: [_ | _] = group_ap_ids}
       )
       when is_map(object) do
    if is_nil(Map.get(object, "inReplyTo")) do
      object_type =
        if Enum.any?(group_ap_ids, &discourse_group_ap_id?/1), do: "Article", else: "Page"

      object
      |> Map.put("type", object_type)
      |> put_group_root_name()
    else
      object
    end
  end

  defp maybe_put_group_root_post_type(object, _draft), do: object

  # FEP-400e wall owners advertise the collection that accepts top-level
  # posts. Addressing the Group alone is not enough: Smithereen deliberately
  # drops a root without this target because it cannot distinguish a wall post
  # from an unrelated delivery to the Group inbox.
  defp maybe_put_group_wall_target(
         object,
         %__MODULE__{addressed_groups: [group_ap_id], in_reply_to: nil}
       )
       when is_map(object) do
    with %User{local: false, actor_type: "Group", actor_extensions: extensions}
         when is_map(extensions) <- User.get_cached_by_ap_id(group_ap_id),
         wall when is_binary(wall) and wall != "" <- extensions["wall"] do
      Map.put(object, "target", %{
        "id" => wall,
        "type" => "Collection",
        "attributedTo" => group_ap_id
      })
    else
      _ -> object
    end
  end

  defp maybe_put_group_wall_target(object, _draft), do: object

  # A Smithereen board reply is a Note whose target is the Group-owned
  # BoardTopic. The authoritative topic is learned asynchronously after the
  # group accepts TopicCreationRequest and is retained on its first comment by
  # SpecializedSideEffects. Smithereen requires replies to carry a bounded
  # embedded BoardTopic: a bare URI is classified as an ordinary wall reply
  # before Smithereen attempts to resolve its parent. Copy only the protocol
  # fields needed to retain the reply in the board.
  defp maybe_put_board_topic_reply_target(
         object,
         %__MODULE__{in_reply_to: %Activity{} = parent_activity}
       )
       when is_map(object) do
    with %Object{data: parent_data} <- Object.normalize(parent_activity, fetch: false),
         %{"id" => topic_id, "type" => type, "attributedTo" => group_id} <-
           parent_data["target"],
         "BoardTopic" <- Pleroma.Web.ActivityPub.CustomObject.short_type(type),
         true <- is_binary(topic_id) and topic_id != "",
         %User{local: false, actor_type: "Group"} <- User.get_cached_by_ap_id(group_id) do
      Map.put(object, "target", %{
        "attributedTo" => group_id,
        "id" => topic_id,
        "type" => "BoardTopic"
      })
    else
      _not_a_board_reply -> object
    end
  end

  defp maybe_put_board_topic_reply_target(object, _draft), do: object

  defp put_group_root_name(object) do
    name =
      [object["name"], object["summary"], object["content"]]
      |> Enum.find_value(&normalize_group_root_name/1)

    if is_binary(name), do: Map.put(object, "name", name), else: object
  end

  defp normalize_group_root_name(value) when is_binary(value) do
    value =
      value
      |> Pleroma.HTML.strip_non_content()
      |> String.trim()

    if value == "", do: nil, else: String.slice(value, 0, @group_root_name_limit)
  end

  defp normalize_group_root_name(_), do: nil

  defp discourse_group_ap_id?(ap_id) when is_binary(ap_id) do
    case User.get_cached_by_ap_id(ap_id) do
      %User{actor_type: "Group"} = group -> discourse_group_actor?(group)
      _ -> false
    end
  end

  defp discourse_group_ap_id?(_), do: false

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

  defp maybe_put(map, key, value, true), do: Map.put(map, key, value)
  defp maybe_put(map, _key, _value, _condition), do: map

  defp preview?(%__MODULE__{} = draft) do
    preview? = Pleroma.Web.Utils.Params.truthy_param?(draft.params[:preview])
    %__MODULE__{draft | preview?: preview?}
  end

  defp changes(%__MODULE__{} = draft) do
    direct? = draft.visibility == "direct"

    additional = %{"cc" => draft.cc, "directMessage" => direct?}
    additional = maybe_put_listen_audience(additional, draft)

    additional =
      case draft.params[:track_ap_id] do
        track_ap_id when is_binary(track_ap_id) and track_ap_id != "" ->
          Map.put(additional, "_pleroma_listen_track_ap_id", track_ap_id)

        _ ->
          additional
      end

    additional =
      case draft.expires_at do
        %DateTime{} = expires_at -> Map.put(additional, "expires_at", expires_at)
        _ -> additional
      end

    changes =
      %{
        to: draft.to,
        actor: draft.user,
        context: draft.context,
        object: draft.object,
        additional: additional
      }
      |> Utils.maybe_add_list_data(draft.user, draft.visibility)

    %__MODULE__{draft | changes: changes}
  end

  # Funkwhale publishes its privacy level in the ActivityStreams audience
  # field. Matching those stable values lets it validate federated Listen
  # activities while the ordinary to/cc fields retain Pleroma visibility.
  defp maybe_put_listen_audience(additional, %__MODULE__{
         params: %{track_ap_id: track_ap_id},
         visibility: visibility
       })
       when not_empty_string(track_ap_id) do
    Map.put(additional, "audience", listen_audience(visibility))
  end

  defp maybe_put_listen_audience(additional, %__MODULE__{
         object: %{"type" => "Audio"},
         visibility: visibility
       }) do
    Map.put(additional, "audience", listen_audience(visibility))
  end

  defp maybe_put_listen_audience(additional, %__MODULE__{}), do: additional

  defp listen_audience(visibility) when visibility in ["public", "unlisted"], do: "everyone"
  defp listen_audience("local"), do: "instance"
  defp listen_audience("private"), do: "followers"
  defp listen_audience(_), do: "me"

  defp event_date(%__MODULE__{} = draft) do
    case draft.params[:start_time] do
      %DateTime{} = start_time ->
        case draft.params[:end_time] do
          %DateTime{} = end_time ->
            if DateTime.compare(end_time, start_time) == :lt do
              add_error(draft, dgettext("errors", "Event can't end before its start"))
            else
              start_time = start_time |> DateTime.to_iso8601()
              end_time = end_time |> DateTime.to_iso8601()

              %__MODULE__{draft | start_time: start_time, end_time: end_time}
            end

          _ ->
            start_time = start_time |> DateTime.to_iso8601()

            %__MODULE__{draft | start_time: start_time}
        end

      _ ->
        add_error(draft, dgettext("errors", "Start date is required"))
    end
  end

  defp event_location(%__MODULE__{} = draft, %Geospatial.Address{} = address) do
    location = %{
      "type" => "Place",
      "name" => address.description,
      "address" => %{
        "type" => "PostalAddress",
        "streetAddress" => address.street,
        "postalCode" => address.postal_code,
        "addressLocality" => address.locality,
        "addressRegion" => address.region,
        "addressCountry" => address.country
      }
    }

    location =
      case event_place_url(address) do
        url when is_binary(url) -> Map.put(location, "id", url)
        _missing_url -> location
      end

    location =
      if is_nil(address.geom) do
        location
      else
        {longitude, latitude} = address.geom.coordinates

        location
        |> Map.put("longitude", longitude)
        |> Map.put("latitude", latitude)
      end

    %__MODULE__{
      draft
      | location: location,
        location_id: address.origin_id,
        location_provider: address.origin_provider
    }
  end

  defp event_location(%__MODULE__{} = draft, _), do: draft

  defp event_place_url(%Geospatial.Address{} = address) do
    event_place_url(address.url) ||
      nominatim_place_url(address.origin_provider, address.origin_id)
  end

  defp event_place_url(url) when is_binary(url) and byte_size(url) in 1..2_048 do
    url = String.trim(url)

    case URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        url

      _invalid_url ->
        nil
    end
  end

  defp event_place_url(_url), do: nil

  defp nominatim_place_url("nominatim", origin_id)
       when is_binary(origin_id) and byte_size(origin_id) <= 24 do
    case Regex.run(~r/\A([NRW])([1-9][0-9]{0,19})\z/i, origin_id) do
      [_, osm_type, osm_id] ->
        object_type =
          case String.upcase(osm_type) do
            "N" -> "node"
            "W" -> "way"
            "R" -> "relation"
          end

        "https://www.openstreetmap.org/#{object_type}/#{osm_id}"

      _untyped_id ->
        if Regex.match?(~r/\A[1-9][0-9]{0,19}\z/, origin_id) do
          "https://www.openstreetmap.org/search?query=#{origin_id}"
        end
    end
  end

  defp nominatim_place_url(_provider, _origin_id), do: nil

  defp event_banner(%__MODULE__{} = draft) do
    case draft.params[:banner_id] do
      nil ->
        draft

      media_id when is_binary(media_id) and byte_size(media_id) <= 19 ->
        # Reuse the status upload authority/type rules. A database object ID
        # alone is not permission to publish another account's media as a banner.
        # PostgreSQL signed bigint IDs have at most 19 decimal digits. Bound
        # parsing and casting so an oversized input cannot raise in Repo.get.
        with {id, ""} when id > 0 and id <= 9_223_372_036_854_775_807 <- Integer.parse(media_id),
             [data] <- Utils.attachments_from_ids(%{media_ids: [id]}, draft.user) do
          %__MODULE__{draft | attachments: [Map.put(data, "name", "Banner")]}
        else
          _ -> add_error(draft, dgettext("errors", "Invalid event banner"))
        end

      _ ->
        add_error(draft, dgettext("errors", "Invalid event banner"))
    end
  end

  defp with_valid(%__MODULE__{valid?: true} = draft, func), do: func.(draft)
  defp with_valid(%__MODULE__{} = draft, _func), do: draft

  defp add_error(%__MODULE__{} = draft, message) do
    %__MODULE__{draft | valid?: false, errors: [message | draft.errors]}
  end

  defp validate(%__MODULE__{valid?: true} = draft), do: {:ok, draft}
  defp validate(%__MODULE__{errors: [message | _]}), do: {:error, message}
end

# end of activity_draft.ex
