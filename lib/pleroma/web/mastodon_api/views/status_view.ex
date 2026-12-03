# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# Project: Unfathomably backend
# File: status_view.ex
# Purpose: Render authorized activities for HTTP and streaming clients.
# Responsibilities: Status metadata, media presentation and viewer context.
# This file does not fetch timeline pages or grant ActivityPub authority.

defmodule Pleroma.Web.MastodonAPI.StatusView do
  use Pleroma.Web, :view

  require Pleroma.Constants

  import Ecto.Query, only: [where: 3]

  alias Pleroma.Activity
  alias Pleroma.Filter
  alias Pleroma.HTML
  alias Pleroma.Maps
  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.QuoteHydration
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.NativeFeedFilters
  alias Pleroma.Web.ActivityPub.QuotePolicy
  alias Pleroma.Web.ActivityPub.ReplyPolicy
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.Utils
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.MastodonAPI.FederatedTargetView
  alias Pleroma.Web.MastodonAPI.FilterView
  alias Pleroma.Web.MastodonAPI.LocalReference
  alias Pleroma.Web.MastodonAPI.PollView
  alias Pleroma.Web.MastodonAPI.StatusTimestamp
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.MediaProxy
  alias Pleroma.Web.PleromaAPI.EmojiReactionController
  alias Pleroma.Web.RichMedia.Card
  alias Pleroma.Workers.PurgeExpiredActivity

  @quote_hydration_depth 1

  import Pleroma.Web.ActivityPub.Visibility,
    only: [get_visibility: 1, load_publication_authors: 2, visible_for_user?: 4]

  # Look up misses once too. A card miss can query PostgreSQL and enqueue a
  # backfill, so checking it again while rendering a status adds request work.
  defp rich_media_cards_by_activity(activities, opts) do
    Map.new(activities, fn activity ->
      {activity.id, lookup_rich_media_card(activity, opts)}
    end)
  end

  # Reply targets are loaded in one query for the page. Keeping this uncached
  # avoids stale relationship context when statuses are deleted or refetched.
  defp get_replied_to_activities([]), do: %{}

  defp get_replied_to_activities(activities) do
    activities
    |> Enum.map(fn
      %{data: %{"type" => "Create"}} = activity ->
        object = Object.normalize(activity, fetch: false)
        object && object.data["inReplyTo"] != "" && object.data["inReplyTo"]

      _ ->
        nil
    end)
    |> Enum.filter(& &1)
    |> Activity.create_by_object_ap_id_with_object()
    |> Repo.all()
    |> Enum.reduce(%{}, fn activity, acc ->
      object = Object.normalize(activity, fetch: false)
      if object, do: Map.put(acc, object.data["id"], activity), else: acc
    end)
  end

  defp get_quoted_activities([]), do: %{}

  defp get_quoted_activities(activities) do
    activities
    |> Enum.map(fn
      %{data: %{"type" => "Create"}} = activity ->
        object = Object.normalize(activity, fetch: false)

        object && QuoteAuthorization.visible_state?(object.data) &&
          object.data["quoteUrl"] != "" && object.data["quoteUrl"]

      _ ->
        nil
    end)
    |> Enum.filter(& &1)
    |> Activity.create_by_object_ap_id_with_object()
    |> Repo.all()
    |> Enum.reduce(%{}, fn activity, acc ->
      object = Object.normalize(activity, fetch: false)
      if object, do: Map.put(acc, object.data["id"], activity), else: acc
    end)
  end

  defp get_quoted_activities_by_object_ids(object_ids) do
    object_ids = object_ids |> Enum.filter(&is_binary/1) |> Enum.uniq()

    if object_ids == [] do
      %{}
    else
      object_ids
      |> Activity.create_by_object_ap_id_with_object()
      |> Repo.all()
      |> Enum.reduce(%{}, fn activity, acc ->
        case Object.normalize(activity, fetch: false) do
          %Object{} = object -> Map.put(acc, object.data["id"], activity)
          _ -> acc
        end
      end)
    end
  end

  defp get_status_groups_by_address(activities, reading_user) do
    addresses =
      activities
      |> Enum.flat_map(&status_group_candidate_ap_ids/1)
      |> Enum.uniq()

    if addresses == [] do
      %{}
    else
      User
      |> where([user], user.ap_id in ^addresses or user.follower_address in ^addresses)
      |> Repo.all()
      |> Enum.filter(&FederatedTarget.group?/1)
      |> Enum.reduce(%{}, fn group, acc ->
        rendered_group = render_status_group(group, reading_user)

        acc
        |> maybe_put_group_address(group.ap_id, rendered_group)
        |> maybe_put_group_address(group.follower_address, rendered_group)
      end)
    end
  end

  defp maybe_put_group_address(map, address, rendered_group) when is_binary(address) do
    Map.put(map, address, rendered_group)
  end

  defp maybe_put_group_address(map, _address, _rendered_group), do: map

  defp status_group(%Activity{} = activity, %Object{} = object, opts) do
    cond do
      match?(%User{}, opts[:group]) ->
        render_status_group(opts[:group], opts[:for])

      is_map(opts[:groups_by_address]) ->
        activity
        |> status_group_candidate_ap_ids(object)
        |> Enum.find_value(&Map.get(opts[:groups_by_address], &1))

      true ->
        activity
        |> status_group_candidate_ap_ids(object)
        |> find_status_group()
        |> case do
          %User{} = group -> render_status_group(group, opts[:for])
          _ -> nil
        end
    end
  end

  defp status_group(_activity, _object, _opts), do: nil

  defp render_status_group(%User{} = group, reading_user) do
    FederatedTargetView.render("group.json", %{
      group: group,
      for: reading_user,
      include_interaction_score: false,
      refresh_counts: false
    })
  end

  defp find_status_group([]), do: nil

  defp find_status_group(addresses) do
    User
    |> where([user], user.ap_id in ^addresses or user.follower_address in ^addresses)
    |> Repo.all()
    |> Enum.find(&FederatedTarget.group?/1)
  end

  def get_mention_users(activities) when is_list(activities) do
    ap_ids =
      activities
      |> Enum.flat_map(&mention_candidate_ap_ids/1)
      |> Enum.uniq()

    case ap_ids do
      [] ->
        %{}

      ap_ids ->
        User
        |> where([user], user.ap_id in ^ap_ids)
        |> Repo.all()
        |> Map.new(&{&1.ap_id, &1})
    end
  end

  defp mention_candidate_ap_ids(%Activity{} = activity) do
    object_data =
      case Object.normalize(activity, fetch: false) do
        %Object{data: data} -> data
        _ -> %{}
      end

    tag_mentions =
      object_data
      |> Map.get("tag", [])
      |> List.wrap()
      |> Enum.flat_map(fn
        %{"type" => "Mention", "href" => href} when is_binary(href) -> [href]
        _ -> []
      end)

    activity.recipients
    |> List.wrap()
    |> Kernel.++(List.wrap(object_data["to"]))
    |> Kernel.++(tag_mentions)
    |> Enum.filter(&is_binary/1)
  end

  defp mention_candidate_ap_ids(_activity), do: []

  defp status_group_candidate_ap_ids(%Activity{} = activity) do
    object = Object.normalize(activity, fetch: false)
    status_group_candidate_ap_ids(activity, object)
  end

  defp status_group_candidate_ap_ids(%Activity{} = activity, %Object{} = object) do
    [activity.data, object.data]
    |> Enum.flat_map(&status_group_candidate_ap_ids_from_data/1)
    |> Enum.uniq()
  end

  defp status_group_candidate_ap_ids(_activity, _object), do: []

  defp status_group_candidate_ap_ids_from_data(data) when is_map(data) do
    addressing_values =
      ["to", "cc", "bto", "bcc", "audience", "target", "context"]
      |> Enum.flat_map(&data_address_values(Map.get(data, &1)))

    tag_values =
      data
      |> Map.get("tag", [])
      |> List.wrap()
      |> Enum.flat_map(fn
        %{"type" => "Mention", "href" => href} -> data_address_values(href)
        _ -> []
      end)

    addressing_values ++ tag_values
  end

  defp status_group_candidate_ap_ids_from_data(_data), do: []

  defp data_address_values(values) when is_list(values) do
    Enum.flat_map(values, &data_address_values/1)
  end

  defp data_address_values(value) when is_binary(value), do: [value]
  defp data_address_values(_value), do: []

  # DEPRECATED This field seems to be a left-over from the StatusNet era.
  # If your application uses `pleroma.conversation_id`: this field is deprecated.
  # It is currently stubbed instead by doing a CRC32 of the context, and
  # clearing the MSB to avoid overflow exceptions with signed integers on the
  # different clients using this field (Java/Kotlin code, mostly; see Husky.)
  # This should be removed in a future version of Pleroma. Pleroma-FE currently
  # depends on this field, as well.
  defp get_context_id(%{data: %{"context" => context}}) when is_binary(context) do
    import Bitwise

    context
    |> :erlang.crc32()
    |> band(bnot(0x8000_0000))
  end

  defp get_context_id(_), do: nil

  # Check if the user reblogged this status
  defp reblogged?(activity, %User{ap_id: ap_id}) do
    with %Object{data: %{"announcements" => announcements}} when is_list(announcements) <-
           Object.normalize(activity, fetch: false) do
      ap_id in announcements
    else
      _ -> false
    end
  end

  # False if the user is logged out
  defp reblogged?(_activity, _user), do: false

  # Only the authenticated AdminAPI calls this explicit moderation entry point.
  # Do not propagate a permission-bypass option into ordinary rendering or
  # nested quotes. Moderators can inspect an ordinary private stored post;
  # boosts still use the normal original/envelope checks.
  def render_for_moderation(%{activity: %Activity{data: %{"type" => "Announce"}}} = opts),
    do: render("show.json", opts)

  def render_for_moderation(%{activity: %Activity{data: %{"object" => _}} = activity} = opts) do
    if valid_status_actor?(status_envelope_actor(activity)),
      do: render_status_with_object(activity, Object.normalize(activity, fetch: false), opts),
      else: nil
  end

  def render_for_moderation(_opts), do: nil

  def render("index.json", opts) do
    reading_user = opts[:for]
    following = opts[:following] || (reading_user && User.following(reading_user))
    opts = Map.put(opts, :following, following)

    # Cached query envelopes are not an authorization grant. Check both
    # audiences before any preview work, and never hydrate over the network
    # from an HTTP or socket renderer.
    prepared =
      Enum.flat_map(opts.activities, fn
        %Activity{} = activity ->
          [%{activity | object: Object.normalize(activity, fetch: false)}]

        _ ->
          []
      end)

    authors = load_publication_authors(prepared, %{})
    opts = Map.put(opts, :publication_authors, authors)
    activities = Enum.filter(prepared, &cached_status_visible_to_reader?(&1, &1.object, opts))

    # Only authorized activities can schedule URL backfills.
    rich_media_cards = rich_media_cards_by_activity(activities, opts)
    replied_to_activities = get_replied_to_activities(activities)
    quoted_activities = get_quoted_activities(activities)

    parent_activities = announce_parent_activities(activities, reading_user)

    related_activities =
      parent_activities ++ Map.values(replied_to_activities) ++ Map.values(quoted_activities)

    opts =
      Map.put(opts, :publication_authors, load_publication_authors(related_activities, authors))

    relationships_opt =
      cond do
        Map.has_key?(opts, :relationships) ->
          opts[:relationships]

        is_nil(reading_user) ->
          UserRelationship.view_relationships_option(nil, [])

        true ->
          # Note: unresolved users are filtered out
          actors =
            (activities ++ parent_activities)
            |> Enum.map(&status_envelope_actor/1)
            |> Enum.filter(&valid_status_actor?/1)
            |> Enum.uniq()
            |> Enum.map(fn actor ->
              Map.get(opts.publication_authors, actor) || CommonAPI.get_user(actor, false)
            end)
            |> Enum.filter(& &1)

          UserRelationship.view_relationships_option(reading_user, actors, subset: :source_mutes)
      end

    opts =
      opts
      |> Map.put(:replied_to_activities, replied_to_activities)
      |> Map.put(
        :status_reader_state,
        Activity.status_reader_state(activities ++ related_activities, reading_user)
      )
      |> Map.put(:quoted_activities, quoted_activities)
      |> Map.put(:parent_activities, parent_activities)
      |> Map.put(:rich_media_cards_by_activity, rich_media_cards)
      |> Map.put(:rendered_accounts, render_index_accounts(activities, opts))
      |> Map.put(
        :status_expirations,
        get_status_expirations(activities ++ parent_activities, reading_user)
      )
      |> Map.put(
        :groups_by_address,
        get_status_groups_by_address(activities ++ parent_activities, reading_user)
      )
      |> Map.put(
        :local_references_by_activity,
        local_references_by_activity(activities ++ parent_activities, reading_user)
      )
      |> Map.put(:relationships, relationships_opt)
      |> Map.put_new(
        :status_filters,
        get_filters_for_context(reading_user, opts[:filter_context])
      )

    safe_render_many(activities, StatusView, "show.json", opts)
  end

  def render(
        "show.json",
        %{activity: %{data: %{"type" => "Announce", "object" => _object}} = activity} = opts
      ) do
    # A queued boost can outlive its object or parent activity. Do not fetch
    # remotely from a socket renderer or emit an empty status in its place.
    with %Object{data: %{"id" => object_id, "type" => type}} = object
         when type != "Tombstone" <- Object.normalize(activity, fetch: false),
         true <- cached_status_visible_to_reader?(activity, object, opts),
         %User{} = user <- resolved_status_author(status_envelope_actor(activity), opts),
         %Activity{} = reblogged_parent_activity <- announce_parent_activity(object_id, opts),
         reblogged_parent_activity =
           Activity.apply_status_reader_state(
             reblogged_parent_activity,
             opts[:status_reader_state]
           ),
         true <-
           status_visible_for_reader?(reblogged_parent_activity, opts),
         true <- status_visible_for_reader?(object, opts),
         %{} = reblogged <-
           render("show.json", Map.put(opts, :activity, reblogged_parent_activity)) do
      created_at = Utils.to_masto_date(activity.data["published"])

      favorited = opts[:for] && opts[:for].ap_id in (object.data["likes"] || [])

      bookmark = Activity.get_bookmark(reblogged_parent_activity, opts[:for])
      bookmarked = bookmark != nil
      bookmark_folder = status_bookmark_folder(bookmark)

      mentions =
        activity.recipients
        |> Enum.map(&mention_user(&1, opts))
        |> Enum.filter(& &1)
        |> Enum.map(fn user -> AccountView.render("mention.json", %{user: user}) end)

      {pinned?, pinned_at} = pin_data(object, user)

      %{
        id: to_string(activity.id),
        uri: object.data["id"],
        url: object.data["id"],
        account: rendered_account(user, opts),
        in_reply_to_id: nil,
        in_reply_to_account_id: nil,
        reblog: reblogged,
        content: reblogged[:content] || "",
        created_at: StatusTimestamp.created_at(created_at, nil, activity.inserted_at),
        reblogs_count: 0,
        replies_count: 0,
        favourites_count: 0,
        reblogged: reblogged?(reblogged_parent_activity, opts[:for]),
        favourited: present?(favorited),
        bookmarked: present?(bookmarked),
        muted: false,
        pinned: pinned?,
        sensitive: reblogged[:sensitive] || false,
        spoiler_text: reblogged[:spoiler_text] || "",
        visibility: get_visibility(activity),
        media_attachments: reblogged[:media_attachments] || [],
        mentions: mentions,
        tags: reblogged[:tags] || [],
        application: build_application(object.data["generator"]),
        language: get_language(object),
        emojis: [],
        filtered: reblogged[:filtered] || [],
        group: reblogged[:group] || status_group(activity, object, opts),
        pleroma: %{
          local: activity.local,
          local_references: get_in(reblogged, [:pleroma, :local_references]) || %{},
          native: get_in(reblogged, [:pleroma, :native]),
          nostr: get_in(reblogged, [:pleroma, :nostr]),
          atproto: get_in(reblogged, [:pleroma, :atproto]),
          diaspora: get_in(reblogged, [:pleroma, :diaspora]),
          comments_enabled: ReplyPolicy.open?(object),
          pinned_at: pinned_at,
          bookmark_folder: bookmark_folder
        }
      }
    else
      _ -> nil
    end
  end

  # Report-owned snapshots are not live statuses. This explicit internal
  # template requires a staff identity supplied by the authorized report
  # controller; ordinary renderers still enforce audience and Tombstone checks.
  def render(
        "staff_snapshot.json",
        %{activity: %Activity{} = activity, for: %User{is_active: true} = reviewer} = opts
      )
      when reviewer.is_admin or reviewer.is_moderator do
    case Object.normalize(activity, fetch: false) do
      %Object{data: %{"type" => "Tombstone"}} ->
        nil

      %Object{} = object ->
        if valid_status_actor?(status_envelope_actor(activity)) and
             valid_status_actor?(object.data["actor"] || activity.actor),
           do:
             render_status_with_object(
               activity,
               object,
               staff_snapshot_options(activity, object, opts)
             ),
           else: nil

      _ ->
        nil
    end
  end

  def render("staff_snapshot.json", _opts), do: nil

  # Report evidence is only rendered after the explicit staff-role check.
  def render("show.json", %{activity: %Activity{id: "pleroma:fake:" <> _}}), do: nil

  def render("show.json", %{activity: %Activity{data: %{"object" => _}} = activity} = opts) do
    object = Object.normalize(activity, fetch: false)

    if cached_status_visible_to_reader?(activity, object, opts) do
      activity = Activity.apply_status_reader_state(activity, opts[:status_reader_state])
      render_status_with_object(activity, object, opts)
    end
  end

  def render("show.json", _) do
    nil
  end

  def render("history.json", opts), do: render_history(opts)

  def render("history_item.json", opts), do: render_history_item(opts)

  def render("source.json", opts), do: render_source(opts)

  def render("card.json", %Card{} = card), do: render_card(card)

  def render("card.json", %{embed: %Card{} = card}), do: render_card(card)

  def render("card.json", _), do: nil

  def render("attachment.json", opts), do: render_attachment(opts)

  def render("attachment_meta.json", opts), do: render_attachment_meta(opts)

  def render("context.json", opts), do: render_context(opts)

  def render("translation.json", opts), do: render_translation(opts)

  defp announce_parent_activity(object_id, opts) do
    if opts[:parent_activities] do
      Activity.Queries.find_by_object_ap_id(opts[:parent_activities], object_id)
    else
      object_id
      |> load_announce_parent_activities(opts[:for])
      |> List.first()
    end
  end

  defp announce_parent_activities(activities, reading_user) do
    activities
    |> Enum.filter(&(&1.data["type"] == "Announce" && &1.data["object"]))
    |> Enum.map(&announce_parent_object_id/1)
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
    |> load_announce_parent_activities(reading_user)
  end

  defp load_announce_parent_activities([], _reading_user), do: []

  defp load_announce_parent_activities(object_id, reading_user) when is_binary(object_id) do
    load_announce_parent_activities([object_id], reading_user)
  end

  defp load_announce_parent_activities(object_ids, reading_user) do
    create_activities =
      load_announce_parent_activities_by_type(object_ids, "Create", reading_user)

    create_object_ids =
      create_activities
      |> Enum.map(&announce_parent_object_id/1)
      |> MapSet.new()

    missing_object_ids = Enum.reject(object_ids, &MapSet.member?(create_object_ids, &1))

    update_activities =
      missing_object_ids
      |> load_announce_parent_activities_by_type("Update", reading_user)
      |> Enum.sort_by(& &1.id, :desc)
      |> Enum.uniq_by(&announce_parent_object_id/1)

    create_activities ++ update_activities
  end

  defp load_announce_parent_activities_by_type([], _type, _reading_user), do: []

  defp load_announce_parent_activities_by_type(object_ids, type, reading_user) do
    object_ids
    |> Activity.Queries.by_object_id()
    |> Activity.Queries.by_type(type)
    |> Activity.with_preloaded_object(:left)
    |> Activity.with_preloaded_bookmark(reading_user)
    |> Activity.with_set_thread_muted_field(reading_user)
    |> Repo.all()
  end

  defp announce_parent_object_id(%Activity{} = activity) do
    case Object.normalize(activity, fetch: false) do
      %Object{data: %{"id" => id}} -> id
      _ -> nil
    end
  end

  defp render_status_with_object(_activity, %Object{data: %{"type" => "Tombstone"}}, _opts),
    do: nil

  defp render_status_with_object(activity, %Object{} = object, opts) do
    case status_author(activity, object, opts) do
      %User{} = user -> render_status_with_author(activity, object, user, opts)
      _ -> nil
    end
  end

  defp render_status_with_object(_activity, _object, _opts), do: nil

  defp render_status_with_author(activity, object, user, opts) do
    like_count = object.data["like_count"] || 0
    announcement_count = object.data["announcement_count"] || 0

    hashtags = Object.hashtags(object)
    sensitive = object.data["sensitive"] || Enum.member?(hashtags, "nsfw")

    tags = Object.tags(object)

    mentions = status_mentions(object, tags, user, opts)

    favorited = status_favorited?(object, opts)

    bookmark = Activity.get_bookmark(activity, opts[:for])
    bookmarked = bookmark != nil
    bookmark_folder = status_bookmark_folder(bookmark)

    expires_at = status_expiration(activity, user, opts)

    thread_muted? = status_thread_muted?(activity, opts)

    attachment_data = media_attachment_data(object.data["attachment"])
    attachments = render_many(attachment_data, StatusView, "attachment.json", as: :attachment)

    created_at = Utils.to_masto_date(object.data["published"])

    edited_at = status_edited_at(object)

    reply_to = get_reply_to(activity, opts)
    reply_to_user = status_reply_author(reply_to)

    quote_activity = get_quote(activity, opts)

    quote_visible = visible_quote_target?(quote_activity, opts)
    quote_id = if quote_visible, do: status_quote_id(quote_activity)

    quote_post = render_visible_quote(quote_activity, quote_visible, opts)

    content =
      object
      |> render_content()

    chrono_order = current_chrono_order(object)
    content_html = cached_content_html(content, object, activity, opts[:for])

    content_plaintext =
      content
      |> Activity.HTML.get_cached_stripped_html_for_activity(
        activity,
        "mastoapi:content:#{chrono_order}"
      )

    content_plaintext = Pleroma.EventText.plain(object.data, content_plaintext)

    summary = object.data["summary"] || ""

    summary_plaintext =
      summary
      |> Activity.HTML.get_cached_stripped_html_for_activity(
        activity,
        "mastoapi:summary:#{chrono_order}"
      )

    filter_text =
      [content_plaintext, summary_plaintext | poll_option_labels(object.data)]
      |> Enum.reject(&(&1 in [nil, ""]))
      |> Enum.join("\n")

    card = status_card(activity, object, opts)

    url = status_url(activity, object, user)

    direct_conversation_id = status_direct_conversation_id(activity, opts)

    emoji_reactions =
      object
      |> Object.get_emoji_reactions()
      |> EmojiReactionController.filter_allowed_users(
        opts[:for],
        Map.get(opts, :with_muted, false)
      )
      |> Stream.map(fn {emoji, users, url} ->
        build_emoji_map(emoji, users, url, opts[:for])
      end)
      |> Stream.reject(&(&1.count == 0))
      |> Enum.to_list()

    dislike = Enum.find(emoji_reactions, %{count: 0, me: false}, &(&1.name == "👎"))

    # Status muted state (would do 1 request per status unless user mutes are preloaded)
    muted = status_muted?(thread_muted?, user, opts)

    {pinned?, pinned_at} = pin_data(object, user)

    %{
      id: to_string(activity.id),
      uri: object.data["id"],
      url: url,
      account: rendered_account(user, opts),
      in_reply_to_id: status_reference_id(reply_to),
      in_reply_to_account_id: status_reference_id(reply_to_user),
      reblog: nil,
      card: card,
      content: content_html,
      text: status_source_text(object, opts),
      created_at: StatusTimestamp.created_at(created_at, object, activity.inserted_at),
      edited_at: edited_at,
      reblogs_count: announcement_count,
      replies_count: replies_count(object),
      favourites_count: like_count,
      dislikes_count: dislike.count,
      reblogged: reblogged?(activity, opts[:for]),
      favourited: present?(favorited),
      disliked: dislike.me,
      bookmarked: present?(bookmarked),
      muted: muted,
      pinned: pinned?,
      sensitive: sensitive,
      spoiler_text: native_spoiler_text(object, summary),
      visibility: get_visibility(object),
      media_attachments: attachments,
      poll: render(PollView, "show.json", object: object, for: opts[:for]),
      mentions: mentions,
      tags: build_tags(tags),
      application: build_application(object.data["generator"]),
      language: get_language(object),
      emojis: build_emojis(object.data["emoji"]),
      filtered: render_filter_results(opts, filter_text),
      quotes_count: object.data["quotesCount"] || 0,
      group: status_group(activity, object, opts),
      pleroma: %{
        local: activity.local,
        local_references: local_references_for_activity(activity, opts),
        conversation_id: get_context_id(activity),
        context: object.data["context"],
        in_reply_to_account_acct: status_reply_nickname(reply_to_user),
        quote: quote_post,
        quote_id: quote_id,
        quote_url: object.data["quoteUrl"],
        quote_visible: quote_visible,
        quote_state: object.data["quoteState"],
        quote_authorization: object.data["quoteAuthorization"],
        quote_approval_required: object.data["quoteState"] == "pending",
        quote_approval_policy: QuotePolicy.name(object.data["interactionPolicy"], object),
        quote_manageable: QuoteAuthorization.manageable?(object, opts[:for]),
        quote_allowed: Pleroma.Web.ActivityPub.QuotePolicy.allowed?(object, opts[:for]),
        interaction_policy: object.data["interactionPolicy"],
        comments_enabled: ReplyPolicy.open?(object),
        distinguished: object.data["distinguished"] == true,
        answer: object.data["answer"] == true,
        content: %{"text/plain" => content_plaintext},
        spoiler_text: %{"text/plain" => native_spoiler_text(object, summary_plaintext)},
        expires_at: expires_at,
        direct_conversation_id: direct_conversation_id,
        thread_muted: thread_muted?,
        emoji_reactions: emoji_reactions,
        parent_visible: status_visible_for_reader?(reply_to, opts),
        pinned_at: pinned_at,
        bookmark_folder: bookmark_folder,
        content_type: status_source_content_type(object, opts),
        quotes_count: object.data["quotesCount"] || 0,
        event: build_event(object.data, opts[:for], attachments),
        native: native_presentation(object.data),
        nostr: nostr_provenance(object.data["unfathomably:nostr"]),
        atproto: atproto_provenance(object.data["unfathomably:atproto"]),
        diaspora: diaspora_provenance(object.data["unfathomably:diaspora"])
      }
    }
  end

  # SQL pagination and live status payloads share the exact media semantics.
  # Recompute this bounded field from stored object data, never peer metadata.
  defp native_presentation(data) do
    case CustomObject.presentation(data) do
      %{fields: fields} = presentation when is_map(fields) ->
        %{
          presentation
          | fields: Map.put(fields, :media_types, NativeFeedFilters.media_types(data))
        }

      presentation ->
        presentation
    end
  end

  @filter_contexts ~w(home notifications public thread)

  def get_filters_for_context(%User{} = user, context) when context in @filter_contexts do
    Filter
    |> Filter.get_active()
    |> Filter.get_filters(user)
  end

  def get_filters_for_context(_user, _context), do: []

  defp render_filter_results(%{for: %User{}, filter_context: context} = opts, text)
       when context in @filter_contexts do
    filters =
      case opts[:status_filters] do
        filters when is_list(filters) -> filters
        _ -> get_filters_for_context(opts[:for], context)
      end

    filters
    |> Filter.matching(text, context)
    |> Enum.map(fn {filter, match} ->
      %{
        filter: FilterView.render("show.json", %{filter: filter}),
        keyword_matches: [match],
        status_matches: []
      }
    end)
  end

  defp render_filter_results(_opts, _text), do: []

  defp poll_option_labels(data) do
    [data["oneOf"], data["anyOf"]]
    |> Enum.flat_map(&List.wrap/1)
    |> Enum.flat_map(fn
      %{"name" => name} when is_binary(name) -> [name]
      _option -> []
    end)
  end

  defp mention_user(ap_id, %{mention_users: mention_users}) when is_map(mention_users) do
    Map.get(mention_users, ap_id)
  end

  defp mention_user(ap_id, _opts), do: User.get_cached_by_ap_id(ap_id)

  defp render_index_accounts(activities, opts) do
    # Timeline posts often share one author. Resolve and render each author
    # once for this reader after the page's audience check. Boosts and quotes
    # still render their accounts only after their own visibility checks.
    existing = opts[:rendered_accounts] || %{}

    activities
    |> Enum.flat_map(fn
      %Activity{data: %{"type" => "Create"}, object: %Object{data: data}} = activity ->
        [data["actor"] || activity.actor]

      _activity ->
        []
    end)
    |> Enum.frequencies()
    |> Enum.reduce(existing, fn
      {actor, count}, accounts when count > 1 ->
        reuse_index_account(accounts, actor, opts)

      {_actor, _count}, accounts ->
        accounts
    end)
  end

  defp reuse_index_account(accounts, actor, opts) do
    with %User{id: id} = user when not is_nil(id) <- resolved_status_author(actor, opts),
         false <- Map.has_key?(accounts, id),
         %{} = account <- safe_render(AccountView, "show.json", %{user: user, for: opts[:for]}) do
      Map.put(accounts, id, account)
    else
      _ -> accounts
    end
  end

  defp rendered_account(user, opts) do
    Map.get(opts[:rendered_accounts] || %{}, user.id) ||
      AccountView.render("show.json", %{user: user, for: opts[:for]})
  end

  defp nostr_provenance(%{"event_id" => event_id, "pubkey" => pubkey, "relay" => relay})
       when is_binary(event_id) and is_binary(pubkey) and is_binary(relay) do
    relay_uri = URI.parse(relay)

    if Regex.match?(~r/\A[0-9a-fA-F]{64}\z/, event_id) and
         Regex.match?(~r/\A[0-9a-fA-F]{64}\z/, pubkey) and
         relay_uri.scheme in ["ws", "wss"] and is_binary(relay_uri.host) do
      %{
        event_id: String.downcase(event_id),
        pubkey: String.downcase(pubkey),
        relay: relay
      }
    end
  end

  defp nostr_provenance(_provenance), do: nil

  defp atproto_provenance(%{"uri" => "at://" <> _rest = uri, "cid" => cid} = provenance)
       when is_binary(cid) do
    %{uri: uri, cid: cid, url: provenance["url"]}
  end

  defp atproto_provenance(_provenance), do: nil

  defp diaspora_provenance(%{"guid" => guid, "author" => author})
       when is_binary(guid) and is_binary(author) do
    %{guid: guid, author: author}
  end

  defp diaspora_provenance(_provenance), do: nil

  defp render_history(%{activity: %{data: %{"object" => _object}} = activity} = opts) do
    object = Object.normalize(activity, fetch: false)

    hashtags = Object.hashtags(object)

    user = CommonAPI.get_user(activity.data["actor"])

    past_history =
      object.data
      |> Object.Updater.history_for()
      |> Map.get("orderedItems")
      |> Enum.map(&Map.put(&1, "id", object.data["id"]))
      |> Enum.map(&%Object{data: &1, id: object.id})

    history =
      [object | past_history]
      # Mastodon expects the original to be at the first
      |> Enum.reverse()
      |> Enum.with_index()
      |> Enum.map(fn {object, chrono_order} ->
        %{
          # The history is prepended every time there is a new edit.
          # In chrono_order, the oldest item is always at 0, and so on.
          # The chrono_order is an invariant kept between edits.
          chrono_order: chrono_order,
          object: object
        }
      end)

    quoted_activities =
      history
      |> Enum.map(fn %{object: object} -> object.data["quoteUrl"] end)
      |> get_quoted_activities_by_object_ids()

    individual_opts =
      opts
      |> Map.put(:as, :item)
      |> Map.put(:user, user)
      |> Map.put(:hashtags, hashtags)
      |> Map.put(:quoted_activities, quoted_activities)

    render_many(history, StatusView, "history_item.json", individual_opts)
  end

  defp render_history_item(
         %{
           activity: activity,
           user: user,
           item: %{object: object, chrono_order: chrono_order},
           hashtags: hashtags
         } = opts
       ) do
    sensitive = object.data["sensitive"] || Enum.member?(hashtags, "nsfw")

    attachment_data = media_attachment_data(object.data["attachment"])
    attachments = render_many(attachment_data, StatusView, "attachment.json", as: :attachment)

    created_at = Utils.to_masto_date(object.data["updated"] || object.data["published"])

    content =
      object
      |> render_content()

    content_html =
      content
      |> Activity.HTML.get_cached_scrubbed_html_for_activity(
        User.html_filter_policy(opts[:for]),
        activity,
        "mastoapi:content:#{chrono_order}"
      )

    summary = object.data["summary"] || ""

    quote =
      case Map.get(opts[:quoted_activities] || %{}, object.data["quoteUrl"]) do
        %Activity{} = quote_activity ->
          quote_activity
          |> visible_quote_target?(opts)
          |> then(&render_visible_quote(quote_activity, &1, opts))

        _ ->
          nil
      end

    %{
      account: rendered_account(user, opts),
      content: content_html,
      sensitive: sensitive,
      spoiler_text: native_spoiler_text(object, summary),
      created_at: StatusTimestamp.created_at(created_at, object),
      media_attachments: attachments,
      emojis: build_emojis(object.data["emoji"]),
      poll: render(PollView, "show.json", object: object, for: opts[:for]),
      quote: quote
    }
  end

  # PhotoAlbum summary is descriptive metadata. Only an explicit sensitivity
  # flag or the separately retained native warning should conceal an album.
  # Other object types keep their existing summary-as-warning interpretation.
  defp native_spoiler_text(%Object{data: data}, fallback) do
    if Pleroma.Web.ActivityPub.CustomObject.short_type(data["type"]) == "PhotoAlbum" do
      case data do
        %{"https://unfathomably.social/ns#contentWarning" => warning} when is_binary(warning) ->
          Pleroma.HTML.strip_tags(warning)

        %{"sensitive" => true} ->
          fallback

        _ ->
          ""
      end
    else
      fallback
    end
  end

  defp render_source(%{activity: %{data: %{"object" => _object}} = activity} = _opts) do
    object = Object.normalize(activity, fetch: false)

    %{
      id: activity.id,
      text: get_source_text(Map.get(object.data, "source", "")),
      spoiler_text: native_spoiler_text(object, Map.get(object.data, "summary", "")),
      content_type: get_source_content_type(object.data["source"]),
      location: build_source_location(object.data)
    }
  end

  defp render_card(%Card{fields: rich_media}) do
    page_url_data = URI.parse(rich_media["url"])

    page_url = page_url_data |> to_string

    image_url = proxied_url(rich_media["image"], page_url_data)
    thumbnail_url = proxied_url(rich_media["thumbnail_url"], page_url_data)
    audio_url = proxied_url(rich_media["audio"], page_url_data)
    video_url = proxied_url(rich_media["video"], page_url_data)

    %{
      type: "link",
      provider_name: page_url_data.host,
      provider_url: page_url_data.scheme <> "://" <> page_url_data.host,
      url: page_url,
      image: image_url,
      image_description: rich_media["image:alt"] || "",
      title: rich_media["title"] || "",
      description: rich_media["description"] || "",
      pleroma: %{
        opengraph:
          rich_media
          |> Maps.put_if_present("image", image_url)
          |> Maps.put_if_present("thumbnail_url", thumbnail_url)
          |> Maps.put_if_present("audio", audio_url)
          |> Maps.put_if_present("video", video_url)
      }
    }
  end

  defp media_attachment_data(attachments) when is_list(attachments) do
    attachments
    |> Enum.filter(&is_map/1)
    |> Enum.reject(&plain_link_attachment?/1)
  end

  defp media_attachment_data(_), do: []

  defp plain_link_attachment?(%{"type" => "Link"} = attachment) do
    attachment_url =
      attachment_url_data(attachment["url"] || attachment["href"], attachment["mediaType"]) || %{}

    media_type =
      attachment_url["mediaType"] || attachment_url["mimeType"] || attachment["mediaType"] ||
        attachment["mimeType"]

    not is_binary(HTML.link_attachment_url(attachment)) or not media_link_mime_type?(media_type)
  end

  defp plain_link_attachment?(_attachment), do: false

  defp media_link_mime_type?(media_type) when is_binary(media_type) do
    media_type = media_type |> String.trim() |> String.downcase()
    String.starts_with?(media_type, ["image/", "audio/", "video/"])
  end

  defp media_link_mime_type?(_media_type), do: false

  defp local_references_by_activity(activities, reading_user) do
    activities
    |> Enum.uniq_by(& &1.id)
    |> Enum.flat_map(fn activity ->
      case Object.normalize(activity, fetch: false) do
        %Object{} = object ->
          content = render_content(object)
          [{activity, cached_content_html(content, object, activity, reading_user)}]

        _missing_object ->
          []
      end
    end)
    |> LocalReference.for_statuses(reading_user)
  end

  defp local_references_for_activity(%Activity{id: activity_id} = activity, opts) do
    case opts[:local_references_by_activity] do
      references when is_map(references) ->
        Map.get(references, activity_id, %{})

      _not_preloaded ->
        [activity]
        |> local_references_by_activity(opts[:for])
        |> Map.get(activity_id, %{})
    end
  end

  defp cached_content_html(content, object, activity, reading_user) do
    Activity.HTML.get_cached_scrubbed_html_for_activity(
      content,
      User.html_filter_policy(reading_user),
      activity,
      "mastoapi:content:#{current_chrono_order(object)}"
    )
  end

  # Current content has implicit history index zero, so its chronological
  # cache position is the number of stored prior revisions.
  defp current_chrono_order(%Object{data: data}) do
    case Map.get(Object.Updater.history_for(data), "orderedItems") do
      items when is_list(items) -> length(items)
      _missing_or_invalid_history -> 0
    end
  end

  defp fallback_link_card(data) when is_map(data) do
    with url when is_binary(url) <- link_attachment_url(data["attachment"]) do
      fields =
        %{
          "url" => url,
          "title" => link_card_title(data, url),
          "description" => link_card_description(data)
        }
        |> Maps.put_if_present("image", object_image_url(data["image"]))
        |> Maps.put_if_present("image:alt", object_image_description(data["image"]))

      render_card(%Card{fields: fields})
    end
  end

  defp fallback_link_card(_data), do: nil

  defp link_attachment_url(attachments) when is_list(attachments) do
    Enum.find_value(attachments, &HTML.link_attachment_url/1)
  end

  defp link_attachment_url(attachment), do: HTML.link_attachment_url(attachment)

  defp link_card_title(%{"name" => name}, _url) when is_binary(name) do
    case String.trim(HTML.strip_tags(name)) do
      "" -> nil
      title -> title
    end
  end

  defp link_card_title(_data, url), do: url

  defp link_card_description(%{"summary" => summary}) when is_binary(summary) do
    HTML.strip_tags(summary)
  end

  defp link_card_description(_data), do: ""

  defp object_image_url(%{"url" => url}), do: object_image_url(url)
  defp object_image_url(%{"href" => href}) when is_binary(href), do: href
  defp object_image_url([first | rest]), do: object_image_url(first) || object_image_url(rest)
  defp object_image_url(url) when is_binary(url), do: url
  defp object_image_url(_image), do: nil

  defp object_image_description(%{"name" => name}) when is_binary(name), do: name
  defp object_image_description(_image), do: nil

  defp render_attachment(%{attachment: attachment}) do
    attachment_url =
      attachment_url_data(attachment["url"] || attachment["href"], attachment["mediaType"]) || %{}

    href_remote = attachment_url["href"] || ""

    media_type = rendered_attachment_media_type(attachment, attachment_url, href_remote)

    # ActivityStreams Link attachments can point to web pages rather than media.
    # Keep those destinations intact so opening an article does not ask the
    # media proxy to download and serve the page as an attachment.
    non_media_link? =
      attachment["type"] == "Link" and
        (not is_binary(media_type) or
           not String.starts_with?(media_type, ["image/", "audio/", "video/"]))

    href = if non_media_link?, do: href_remote, else: MediaProxy.url(href_remote)

    href_preview =
      if non_media_link?,
        do: href_remote,
        else: MediaProxy.preview_url(attachment_url["href"])

    meta = render("attachment_meta.json", %{attachment: attachment})

    type = rendered_attachment_type(attachment, media_type)

    attachment_id = rendered_attachment_id(attachment, href)

    summary = present_attachment_text(attachment["summary"])
    description = HTML.strip_tags(summary || attachment["name"] || "")
    name = if summary, do: attachment["name"]
    image_sizes = MediaProxy.image_previews(href_remote, media_type, attachment_url)

    pleroma =
      %{mime_type: media_type}
      |> Maps.put_if_present(:name, name)
      |> Maps.put_if_present(:license, attachment_license(attachment, attachment_url))
      |> Maps.put_if_present(:image_sizes, if(image_sizes != [], do: image_sizes))

    %{
      id: attachment_id,
      url: href,
      remote_url: href_remote,
      preview_url: href_preview,
      text_url: href,
      type: type,
      description: description,
      pleroma: pleroma,
      blurhash: attachment["blurhash"]
    }
    |> Maps.put_if_present(:meta, meta)
  end

  defp attachment_url_data(urls, expected_media_type) when is_list(urls) do
    Enum.reduce_while(urls, nil, fn value, first_valid ->
      case attachment_url_data(value, expected_media_type) do
        %{} = url ->
          if same_media_type_family?(url["mediaType"], expected_media_type) do
            {:halt, url}
          else
            {:cont, first_valid || url}
          end

        nil ->
          {:cont, first_valid}
      end
    end)
  end

  defp attachment_url_data(%{"href" => href} = url, _expected_media_type)
       when is_binary(href),
       do: url

  defp attachment_url_data(%{"url" => nested_url} = url, expected_media_type) do
    case attachment_url_data(nested_url, expected_media_type) do
      %{} = nested -> Map.merge(url, nested)
      nil -> nil
    end
  end

  defp attachment_url_data(url, _expected_media_type) when is_binary(url), do: %{"href" => url}
  defp attachment_url_data(_url, _expected_media_type), do: nil

  defp same_media_type_family?(candidate, expected) do
    candidate_family = media_type_family(candidate)
    expected_family = media_type_family(expected)

    is_binary(candidate_family) and candidate_family == expected_family
  end

  defp media_type_family(value) when is_binary(value) do
    case String.split(value, "/", parts: 2) do
      [family, subtype] when family != "" and subtype != "" -> String.downcase(family)
      [family] when family != "" -> String.downcase(family)
      _ -> nil
    end
  end

  defp media_type_family(_value), do: nil

  defp present_attachment_text(value) when is_binary(value) do
    if String.trim(value) == "", do: nil, else: value
  end

  defp present_attachment_text(_value), do: nil

  defp attachment_license(attachment, attachment_url) do
    value =
      attachment["license"] ||
        attachment["licence"] ||
        attachment["spdx:license"] ||
        attachment_url["license"] ||
        attachment_url["licence"] ||
        attachment_url["spdx:license"]

    attachment_license_value(value)
  end

  defp attachment_license_value(value) when is_binary(value) do
    value =
      value
      |> HTML.strip_tags()
      |> String.replace(~r/[\x00-\x1F\x7F]/u, " ")
      |> String.trim()

    if value != "" and byte_size(value) <= 2_048, do: value
  end

  defp attachment_license_value(%{} = value) do
    license = value["spdx:licenseId"] || value["name"] || value["id"] || value["@id"]
    attachment_license_value(license)
  end

  defp attachment_license_value(values) when is_list(values) do
    Enum.find_value(values, &attachment_license_value/1)
  end

  defp attachment_license_value(_value), do: nil

  defp render_attachment_meta(%{
         attachment: %{"url" => [%{"width" => width, "height" => height} | _]}
       })
       when is_integer(width) and is_integer(height) and width > 0 and height > 0 do
    %{
      width: width,
      height: height,
      aspect: width / height,
      original: %{
        width: width,
        height: height,
        aspect: width / height
      }
    }
  end

  defp render_attachment_meta(%{
         attachment: %{"url" => [%{"width" => width, "height" => height} | _]}
       })
       when is_integer(width) and is_integer(height) do
    %{
      width: width,
      height: height,
      original: %{
        width: width,
        height: height
      }
    }
  end

  defp render_attachment_meta(_), do: nil

  defp render_context(%{activity: activity, activities: activities, user: user} = opts) do
    root_object_id = context_object_id(activity)

    activities =
      activities
      |> Enum.reject(fn candidate ->
        candidate.id == activity.id or
          (is_binary(root_object_id) and context_object_id(candidate) == root_object_id)
      end)
      |> Enum.sort_by(&context_activity_sort_key/1)
      |> Enum.uniq_by(&context_activity_identity/1)

    activities_by_object_id = context_activities_by_object_id(activities)
    ancestor_ids = context_ancestor_ids(activity, activities_by_object_id)
    ancestor_id_set = MapSet.new(ancestor_ids)

    ancestors =
      Enum.flat_map(ancestor_ids, fn object_id ->
        case Map.get(activities_by_object_id, object_id) do
          nil -> []
          ancestor -> [ancestor]
        end
      end)

    descendants =
      Enum.reject(activities, fn descendant ->
        case context_object_id(descendant) do
          nil -> false
          object_id -> MapSet.member?(ancestor_id_set, object_id)
        end
      end)

    render_opts =
      opts
      |> Map.take([:filter_context, :status_filters])
      |> Map.merge(%{for: user, as: :activity})

    %{
      ancestors: render("index.json", Map.put(render_opts, :activities, ancestors)),
      descendants: render("index.json", Map.put(render_opts, :activities, descendants))
    }
  end

  # Remote activities can arrive newest-first, so their sortable local IDs do
  # not reliably describe ancestry. ActivityPub inReplyTo links are the source
  # of truth; published time only controls presentation within each side.
  defp context_activity_sort_key(%{id: id, data: data}) when is_map(data) do
    {data["published"] || "", id}
  end

  defp context_activity_sort_key(%{id: id}), do: {"", id}

  defp context_activity_identity(activity) do
    case context_object_id(activity) do
      object_id when is_binary(object_id) -> {:object, object_id}
      _object_id -> {:activity, activity.id}
    end
  end

  defp context_activities_by_object_id(activities) do
    Enum.reduce(activities, %{}, fn activity, indexed ->
      case context_object_id(activity) do
        nil -> indexed
        object_id -> Map.put(indexed, object_id, activity)
      end
    end)
  end

  defp context_object_id(activity) do
    case Object.normalize(activity, fetch: false) do
      %Object{data: %{"id" => object_id}} when is_binary(object_id) -> object_id
      _ -> nil
    end
  end

  defp context_ancestor_ids(activity, activities_by_object_id) do
    case Object.normalize(activity, fetch: false) do
      %Object{data: %{"inReplyTo" => parent_id}} when is_binary(parent_id) ->
        walk_context_ancestors(parent_id, activities_by_object_id, MapSet.new(), [])

      _ ->
        []
    end
  end

  defp walk_context_ancestors(parent_id, activities_by_object_id, seen, ancestors) do
    if MapSet.member?(seen, parent_id) do
      ancestors
    else
      case Map.get(activities_by_object_id, parent_id) do
        nil ->
          ancestors

        parent_activity ->
          seen = MapSet.put(seen, parent_id)
          ancestors = [parent_id | ancestors]

          walk_loaded_context_parent(parent_activity, activities_by_object_id, seen, ancestors)
      end
    end
  end

  defp render_translation(%{
         content: content,
         detected_source_language: detected_source_language,
         poll: poll,
         provider: provider,
         spoiler_text: spoiler_text
       }) do
    %{
      content: content,
      spoiler_text: spoiler_text,
      detected_source_language: detected_source_language,
      provider: provider,
      poll: poll
    }
  end

  defp render_translation(%{
         content: content,
         detected_source_language: detected_source_language,
         provider: provider
       }) do
    %{content: content, detected_source_language: detected_source_language, provider: provider}
  end

  defp attachment_media_type("application/octet-stream", href),
    do: infer_media_type_from_href(href)

  defp attachment_media_type(nil, href), do: infer_media_type_from_href(href)
  defp attachment_media_type("", href), do: infer_media_type_from_href(href)
  defp attachment_media_type(media_type, _href), do: media_type

  defp infer_media_type_from_href(href) when is_binary(href) do
    case URI.parse(href) do
      %URI{path: path} when is_binary(path) ->
        path |> Path.extname() |> String.downcase() |> media_type_for_extension()

      _ ->
        "application/octet-stream"
    end
  end

  defp infer_media_type_from_href(_href), do: "application/octet-stream"

  def get_reply_to(activity, %{replied_to_activities: replied_to_activities}) do
    object = Object.normalize(activity, fetch: false)

    with nil <- replied_to_activities[object.data["inReplyTo"]] do
      # If user didn't participate in the thread
      Activity.get_in_reply_to_activity(activity)
    end
  end

  def get_reply_to(%{data: %{"object" => _object}} = activity, _) do
    object = Object.normalize(activity, fetch: false)

    if object.data["inReplyTo"] && object.data["inReplyTo"] != "" do
      Activity.get_create_by_object_ap_id(object.data["inReplyTo"])
    else
      nil
    end
  end

  def get_quote(activity, %{quoted_activities: quoted_activities} = opts) do
    object = Object.normalize(activity, fetch: false)

    with true <- QuoteAuthorization.visible_state?(object.data),
         quote_url when is_binary(quote_url) and quote_url != "" <- object.data["quoteUrl"] do
      # For when a quote post is inside an Announce
      quote_activity =
        quoted_activities[quote_url] || Activity.get_create_by_object_ap_id_with_object(quote_url)

      usable_quote_target(quote_activity, object, opts)
    else
      _ -> nil
    end
  end

  def get_quote(%{data: %{"object" => _object}} = activity, opts) do
    object = Object.normalize(activity, fetch: false)

    with true <- QuoteAuthorization.visible_state?(object.data),
         quote_url when is_binary(quote_url) and quote_url != "" <- object.data["quoteUrl"] do
      quote_activity = Activity.get_create_by_object_ap_id_with_object(quote_url)
      usable_quote_target(quote_activity, object, opts)
    else
      _ -> nil
    end
  end

  defp quote_hydration_depth(opts) do
    case opts[:depth] do
      depth when is_integer(depth) and depth >= 0 -> depth + 1
      _ -> @quote_hydration_depth
    end
  end

  defp enqueue_missing_quote(object, opts) do
    # A remote quote may arrive after its quoting post. Queue the fetch here as
    # a bounded repair, but never block a status request on it.
    QuoteHydration.maybe_enqueue(object, false, quote_hydration_depth(opts))
    nil
  end

  def render_content(%{data: %{"name" => name, "type" => type}} = object)
      when not is_nil(name) and name != "" and type != "Event" do
    url = content_url(object)
    content = object.data["content"] || ""

    "<p><a href=\"#{url}\">#{name}</a></p>#{content}"
  end

  def render_content(object), do: object.data["content"] || ""

  defp content_url(%{data: data}) do
    data
    |> Map.get("url")
    |> content_url(data["id"])
  end

  defp content_url(url, _fallback) when is_binary(url) and url != "", do: url

  defp content_url(%{"href" => href}, fallback), do: content_url(href, fallback)

  defp content_url([first | _], fallback), do: content_url(first, fallback)

  defp content_url(_, fallback) when is_binary(fallback) and fallback != "", do: fallback

  defp content_url(_, _fallback), do: "#"

  @doc """
  Builds a dictionary tags.

  ## Examples

  iex> Pleroma.Web.MastodonAPI.StatusView.build_tags(["fediverse", "nextcloud"])
  [{"name": "fediverse", "url": "/tag/fediverse"},
   {"name": "nextcloud", "url": "/tag/nextcloud"}]

  """
  @spec build_tags(list(any())) :: list(map())
  def build_tags(object_tags) when is_list(object_tags) do
    object_tags
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&%{name: &1, url: "#{Pleroma.Web.Endpoint.url()}/tag/#{URI.encode(&1)}"})
  end

  def build_tags(_), do: []

  @doc """
  Builds list emojis.

  Arguments: `nil` or list tuple of name and url.

  Returns list emojis.

  ## Examples

  iex> Pleroma.Web.MastodonAPI.StatusView.build_emojis([{"2hu", "corndog.png"}])
  [%{shortcode: "2hu", static_url: "corndog.png", url: "corndog.png", visible_in_picker: false}]

  """
  @spec build_emojis(nil | list(tuple())) :: list(map())
  def build_emojis(nil), do: []

  def build_emojis(emojis) do
    emojis
    |> Enum.map(fn {name, url} ->
      name = HTML.strip_tags(name)

      url =
        url
        |> HTML.strip_tags()
        |> MediaProxy.url()

      %{shortcode: name, url: url, static_url: url, visible_in_picker: false}
    end)
  end

  defp build_event(%{"type" => "Event"} = data, for_user, attachments) do
    banner = event_banner(attachments)

    %{
      name: data["name"],
      start_time: data["startTime"],
      end_time: if(data["displayEndTime"] == false, do: nil, else: data["endTime"]),
      join_mode: data["joinMode"],
      participants_count: data["participation_count"],
      location: build_event_location(data["location"]),
      join_state: build_event_join_state(for_user, data["id"]),
      participation_request_count: maybe_put_participation_request_count(data, for_user)
    }
    |> Maps.put_if_present(:banner, banner)
    |> Maps.put_if_present(:links, event_links(attachments, banner))
    |> Maps.put_if_present(:lifecycle, Pleroma.EventStatus.from_object(data))
  end

  defp build_event(_, _, _), do: nil

  defp event_banner(attachments) when is_list(attachments) do
    Enum.find(attachments, fn attachment ->
      attachment[:type] == "image" and event_banner_attachment?(attachment)
    end) || Enum.find(attachments, &(&1[:type] == "image"))
  end

  defp event_banner(_), do: nil

  defp event_banner_attachment?(attachment) do
    name =
      attachment
      |> get_in([:pleroma, :name])
      |> to_string()
      |> String.downcase()

    description =
      attachment
      |> Map.get(:description)
      |> to_string()
      |> String.downcase()

    String.contains?(name, "banner") or String.contains?(description, "banner")
  end

  defp event_links(attachments, nil) when is_list(attachments), do: attachments

  defp event_links(attachments, banner) when is_list(attachments) do
    links = Enum.reject(attachments, &(&1[:id] == banner[:id]))
    if links == [], do: nil, else: links
  end

  defp event_links(_, _), do: nil

  defp build_event_location(%{"type" => "Place"} = location) do
    %{
      name: location["name"],
      url: location["url"],
      longitude: location["longitude"],
      latitude: location["latitude"]
    }
    |> maybe_put_address(location["address"])
  end

  defp build_event_location(_), do: nil

  defp maybe_put_address(location, %{"type" => "PostalAddress"} = address) do
    Map.merge(location, %{
      street: address["streetAddress"],
      postal_code: address["postalCode"],
      locality: address["addressLocality"],
      region: address["addressRegion"],
      country: address["addressCountry"]
    })
  end

  defp maybe_put_address(location, _), do: location

  defp build_event_join_state(%{ap_id: actor}, id) do
    latest_join = Pleroma.Web.ActivityPub.Utils.get_existing_join(actor, id)

    if latest_join do
      latest_join.data["state"]
    end
  end

  defp build_event_join_state(_, _), do: nil

  defp maybe_put_participation_request_count(%{"actor" => actor} = data, %{ap_id: actor}) do
    data["participation_request_count"]
  end

  defp maybe_put_participation_request_count(_, _), do: nil

  defp present?(nil), do: false
  defp present?(false), do: false
  defp present?(_), do: true

  defp pin_data(%Object{data: %{"id" => object_id}}, %User{pinned_objects: pinned_objects}) do
    if pinned_at = pinned_objects[object_id] do
      {true, Utils.to_masto_date(pinned_at)}
    else
      {false, nil}
    end
  end

  defp build_emoji_map(emoji, users, url, current_user) do
    users = active_emoji_reaction_users(users)
    user_ap_ids = Enum.map(users, & &1.ap_id)

    %{
      name: Pleroma.Web.PleromaAPI.EmojiReactionView.emoji_name(emoji, url),
      count: length(users),
      url: MediaProxy.url(url),
      me: present?(current_user && current_user.ap_id in user_ap_ids),
      account_ids: Enum.map(users, & &1.id)
    }
  end

  defp active_emoji_reaction_users(user_ap_ids) do
    user_ap_ids
    |> Enum.map(&User.get_cached_by_ap_id/1)
    |> Enum.filter(fn
      %User{is_active: true} -> true
      _ -> false
    end)
  end

  @spec build_application(map() | nil) :: map() | nil
  defp build_application(%{"type" => _type, "name" => name, "url" => url}),
    do: %{name: name, website: url}

  defp build_application(_), do: nil

  # Workaround for Elixir issue #10771
  # Avoid applying URI.merge unless necessary
  # Keep the explicit absolute-URI branch for compatibility with older runtime
  # targets and harmless behavior on newer Elixir versions.
  @spec build_image_url(struct() | nil, struct()) :: String.t() | nil
  defp build_image_url(
         %URI{scheme: image_scheme, host: image_host} = image_url_data,
         %URI{} = _page_url_data
       )
       when not is_nil(image_scheme) and not is_nil(image_host) do
    image_url_data |> to_string
  end

  defp build_image_url(%URI{} = image_url_data, %URI{} = page_url_data) do
    page_url_data |> URI.merge(image_url_data) |> to_string
  end

  defp build_image_url(_, _), do: nil

  defp proxied_url(url, page_url_data) do
    if is_binary(url) do
      resolved_url = build_image_url(URI.parse(url), page_url_data)

      if same_page_url?(resolved_url, page_url_data) do
        nil
      else
        # Browser cards must satisfy the strict same-origin CSP, including when
        # the source host is otherwise allowed by the media-proxy whitelist.
        MediaProxy.browser_url(resolved_url)
      end
    else
      nil
    end
  end

  defp same_page_url?(url, %URI{} = page_url_data) when is_binary(url) do
    candidate_url =
      url
      |> URI.parse()
      |> Map.put(:fragment, nil)
      |> URI.to_string()

    canonical_url =
      page_url_data
      |> Map.put(:fragment, nil)
      |> URI.to_string()

    candidate_url == canonical_url
  end

  defp same_page_url?(_url, _page_url_data), do: false

  defp replies_count(%Object{data: data}) do
    [
      integer_count(data["repliesCount"]),
      integer_count(data["replies_count"]),
      integer_count(data["commentsCount"]),
      integer_count(data["comments_count"]),
      reply_collection_count(data["replies"]),
      reply_collection_count(data["comments"])
    ]
    |> Enum.filter(&is_integer/1)
    |> Enum.max(fn -> 0 end)
  end

  defp integer_count(value) when is_integer(value), do: value

  defp integer_count(value) when is_binary(value) do
    case Integer.parse(value) do
      {integer, _} -> integer
      _ -> nil
    end
  end

  defp integer_count(_), do: nil

  defp reply_collection_count(%{"totalItems" => count}), do: integer_count(count)
  defp reply_collection_count(%{"total_items" => count}), do: integer_count(count)
  defp reply_collection_count(%{"total" => count}), do: integer_count(count)
  defp reply_collection_count(%{"count" => count}), do: integer_count(count)

  defp reply_collection_count(%{"items" => replies}) when is_list(replies),
    do: reply_collection_count(replies)

  defp reply_collection_count(%{"orderedItems" => replies}) when is_list(replies),
    do: reply_collection_count(replies)

  defp reply_collection_count(replies) when is_list(replies) do
    replies
    |> Enum.filter(&is_binary/1)
    |> length()
  end

  defp reply_collection_count(_), do: nil

  defp get_source_text(%{"content" => content} = _source) do
    content
  end

  defp get_source_text(source) when is_binary(source) do
    source
  end

  defp get_source_text(_) do
    ""
  end

  defp get_language(%{data: %{"language" => "und"}}), do: nil

  defp get_language(object), do: object.data["language"]

  defp get_source_content_type(%{"mediaType" => type} = _source) do
    type
  end

  defp get_source_content_type(_source) do
    Utils.get_content_type(nil)
  end

  def build_source_location(%{"location_id" => location_id}) when is_binary(location_id) do
    locations = Geospatial.Service.service().get_by_id(location_id)
    location = List.first(locations)

    if location do
      Pleroma.Web.PleromaAPI.SearchView.render("show_location.json", %{location: location})
    else
      nil
    end
  end

  def build_source_location(_), do: nil

  # Synthetic report IDs are not Flake IDs. Staff authorization has already
  # succeeded, but bookmark, expiry, mute and local-reference SQL lookups
  # must not treat retained evidence as a persisted, interactive status.
  # Resolve its declared actor by exact cached ID, never by guessed nickname.
  defp staff_snapshot_options(%Activity{id: "pleroma:fake:" <> _} = activity, object, opts) do
    actor = object.data["actor"] || activity.actor
    author = User.get_cached_by_ap_id(actor) || User.error_user(actor)

    opts
    |> Map.put(:for, nil)
    |> Map.put(:local_references_by_activity, %{})
    |> Map.put(:with_direct_conversation_id, false)
    |> Map.put(:users_by_ap_id, %{actor => author})
  end

  defp staff_snapshot_options(_activity, _object, opts), do: opts

  defp cached_status_visible_to_reader?(
         _activity,
         %Object{data: %{"type" => "Tombstone"}},
         _opts
       ),
       do: false

  defp cached_status_visible_to_reader?(%Activity{} = activity, %Object{} = object, opts) do
    valid_status_actor?(status_envelope_actor(activity)) and
      valid_status_actor?(object.data["actor"] || activity.actor) and
      status_visible_for_reader?(%{activity | object: object}, opts) and
      status_visible_for_reader?(object, opts)
  end

  defp cached_status_visible_to_reader?(_activity, _object, _opts), do: false

  defp status_visible_for_reader?(message, opts) do
    visible_for_user?(message, opts[:for], opts[:following], opts[:publication_authors] || %{})
  end

  defp status_envelope_actor(activity), do: activity.data["actor"] || activity.actor

  defp valid_status_actor?(actor), do: is_binary(actor) and actor != ""

  defp status_author(activity, object, opts),
    do: resolved_status_author(object.data["actor"] || activity.actor, opts)

  defp resolved_status_author(actor, opts) when is_binary(actor) and actor != "" do
    # A valid but not-yet-cached actor keeps the existing placeholder account.
    # Missing or malformed actor data is not an identity and must not reach
    # CommonAPI's nickname/URI lookup or account rendering.
    Map.get(opts[:users_by_ap_id] || %{}, actor) ||
      Map.get(opts[:publication_authors] || %{}, actor) ||
      CommonAPI.get_user(actor)
  end

  defp resolved_status_author(_actor, _opts), do: nil

  defp status_mentions(object, tags, user, opts) do
    user_follower_address = user.follower_address

    tag_mentions =
      tags
      |> Enum.filter(fn tag -> is_map(tag) and tag["type"] == "Mention" end)
      |> Enum.map(fn tag -> tag["href"] end)

    mentions =
      object.data["to"]
      |> Addressing.filter_implicit_mention_ap_ids(object.data, opts[:mention_users])
      |> Kernel.++(tag_mentions)
      |> Enum.uniq()
      |> Enum.map(fn
        Pleroma.Constants.as_public() ->
          nil

        ^user_follower_address ->
          nil

        ap_id ->
          case mention_user(ap_id, opts) do
            nil -> nil
            user -> {ap_id, user}
          end
      end)
      |> Enum.filter(& &1)
      |> Enum.reject(fn {ap_id, user} ->
        FederatedTarget.group?(user) and ap_id not in tag_mentions
      end)
      |> Enum.map(fn {_ap_id, user} -> AccountView.render("mention.json", %{user: user}) end)

    mentions
  end

  defp status_favorited?(object, opts) do
    opts[:for] && opts[:for].ap_id in (object.data["likes"] || [])
  end

  @doc "Load expiration times for the reader's own preloaded status objects."
  def get_status_expirations(activities, %User{} = reader) do
    ids =
      activities
      |> Enum.flat_map(fn
        %Activity{id: id, object: %Object{data: data}, actor: actor} when is_binary(id) ->
          if (data["actor"] || actor) == reader.ap_id, do: [id], else: []

        _ ->
          []
      end)
      |> Enum.uniq()

    {reader.id, PurgeExpiredActivity.get_expirations(ids)}
  end

  def get_status_expirations(_activities, _reader), do: nil

  defp status_expiration(%Activity{id: activity_id}, %User{id: author_id}, opts) do
    if opts[:for] && author_id == opts[:for].id do
      case opts[:status_expirations] do
        {^author_id, %{^activity_id => expiration}} ->
          expiration

        _ ->
          case PurgeExpiredActivity.get_expiration(activity_id) do
            %Oban.Job{scheduled_at: expiration} -> expiration
            _ -> nil
          end
      end
    end
  end

  defp status_thread_muted?(activity, opts) do
    cond do
      is_nil(opts[:for]) -> false
      is_boolean(activity.thread_muted?) -> activity.thread_muted?
      true -> CommonAPI.thread_muted?(opts[:for], activity)
    end
  end

  defp status_edited_at(object) do
    with %{"updated" => updated} <- object.data,
         date <- Utils.to_masto_date(updated),
         true <- date != "" do
      date
    else
      _ ->
        nil
    end
  end

  defp status_reply_author(reply_to),
    do: reply_to && CommonAPI.get_user(reply_to.data["actor"])

  defp status_quote_id(quote_activity) do
    case quote_activity do
      %Activity{id: id} -> id
      _ -> nil
    end
  end

  defp visible_quote_target?(%Activity{} = activity, opts) do
    # A public Create envelope does not make a private quoted object public.
    with %Object{} = object <- Object.normalize(activity, fetch: false) do
      status_visible_for_reader?(activity, opts) and status_visible_for_reader?(object, opts)
    else
      _ -> false
    end
  end

  defp visible_quote_target?(_, _), do: false

  defp render_visible_quote(quote_activity, quote_visible, opts) do
    if quote_visible and opts[:show_quote] != false do
      quote_rendering_opts = Map.merge(opts, %{activity: quote_activity, show_quote: false})
      render("show.json", quote_rendering_opts)
    else
      nil
    end
  end

  defp status_card(activity, object, opts) do
    cards = opts[:rich_media_cards_by_activity] || %{}

    case Map.get_lazy(cards, activity.id, fn -> lookup_rich_media_card(activity, opts) end) do
      %Card{} = result -> render("card.json", result)
      _ -> fallback_link_card(object.data)
    end
  end

  defp lookup_rich_media_card(activity, opts) do
    Card.get_by_activity(activity, Map.put(opts, :stream, false))
  end

  defp status_url(activity, object, user) do
    if user.local do
      Pleroma.Web.Router.Helpers.o_status_url(Pleroma.Web.Endpoint, :notice, activity)
    else
      object.data["url"] || object.data["external_url"] || object.data["id"]
    end
  end

  defp status_direct_conversation_id(activity, opts) do
    with {_, nil} <- {:direct_conversation_id, opts[:direct_conversation_id]},
         {_, true} <- {:include_id, opts[:with_direct_conversation_id]},
         {_, %User{} = for_user} <- {:for_user, opts[:for]} do
      Activity.direct_conversation_id(activity, for_user)
    else
      {:direct_conversation_id, participation_id} when is_integer(participation_id) ->
        participation_id

      _e ->
        nil
    end
  end

  defp status_muted?(thread_muted?, user, opts) do
    thread_muted? ||
      UserRelationship.exists?(
        get_in(opts, [:relationships, :user_relationships]),
        :mute,
        opts[:for],
        user,
        fn for_user, user -> User.mutes?(for_user, user) end
      )
  end

  defp status_reference_id(reference), do: reference && to_string(reference.id)

  defp status_reply_nickname(user), do: user && user.nickname

  defp status_source_text(object, opts),
    do: opts[:with_source] && get_source_text(object.data["source"])

  defp status_source_content_type(object, opts),
    do: opts[:with_source] && (object.data["content_type"] || "text/plain")

  defp status_bookmark_folder(bookmark) do
    if bookmark, do: Map.get(bookmark, :folder_id), else: nil
  end

  defp rendered_attachment_media_type(attachment, attachment_url, href_remote) do
    media_type =
      (attachment_url["mediaType"] || attachment_url["mimeType"] || attachment["mediaType"] ||
         attachment["mimeType"])
      |> attachment_media_type(href_remote)

    media_type
  end

  defp rendered_attachment_type(attachment, media_type) do
    cond do
      String.contains?(media_type, "image") -> "image"
      String.contains?(media_type, "video") -> "video"
      String.contains?(media_type, "audio") -> "audio"
      attachment["type"] == "Image" -> "image"
      true -> "unknown"
    end
  end

  defp rendered_attachment_id(attachment, href) do
    with {_, ap_id} when is_binary(ap_id) <- {:ap_id, attachment["id"]},
         {_, %Object{data: _object_data, id: object_id}} <-
           {:object, Object.get_by_ap_id(ap_id)} do
      to_string(object_id)
    else
      _ ->
        <<hash_id::signed-32, _rest::binary>> = :crypto.hash(:md5, href)
        to_string(attachment["id"] || hash_id)
    end
  end

  defp walk_loaded_context_parent(parent_activity, activities_by_object_id, seen, ancestors) do
    case Object.normalize(parent_activity, fetch: false) do
      %Object{data: %{"inReplyTo" => next_parent_id}}
      when is_binary(next_parent_id) ->
        walk_context_ancestors(
          next_parent_id,
          activities_by_object_id,
          seen,
          ancestors
        )

      _ ->
        ancestors
    end
  end

  defp media_type_for_extension(extension) do
    case extension do
      ".jpg" ->
        "image/jpeg"

      ".jpeg" ->
        "image/jpeg"

      ".svg" ->
        "image/svg+xml"

      extension when extension in [".avif", ".gif", ".png", ".webp"] ->
        "image/" <> String.trim_leading(extension, ".")

      extension
      when extension in [".m4v", ".mov", ".mp4", ".mpeg", ".mpg", ".ogv", ".webm"] ->
        "video/" <> String.trim_leading(extension, ".")

      extension
      when extension in [".aac", ".flac", ".m4a", ".mp3", ".oga", ".ogg", ".opus", ".wav"] ->
        "audio/" <> String.trim_leading(extension, ".")

      _ ->
        "application/octet-stream"
    end
  end

  defp usable_quote_target(%Activity{} = activity, object, opts) do
    if Object.normalize(activity, fetch: false),
      do: activity,
      else: enqueue_missing_quote(object, opts)
  end

  defp usable_quote_target(_activity, object, opts), do: enqueue_missing_quote(object, opts)
end

# end of status_view.ex

# End of status_view.ex.

# end of lib/pleroma/web/mastodon_api/views/status_view.ex
