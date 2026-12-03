# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: notification_view.ex
# Purpose: Render notifications for their authenticated reader; does not publish them.

defmodule Pleroma.Web.MastodonAPI.NotificationView do
  use Pleroma.Web, :view

  alias Pleroma.Activity
  alias Pleroma.Chat.MessageReference
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Web.AdminAPI.ReportView
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.MastodonAPI.NotificationView
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.MediaProxy
  alias Pleroma.Web.PleromaAPI.Chat.MessageReferenceView

  defp object_id_for(%{data: %{"object" => %{"id" => id}}}) when is_binary(id), do: id

  defp object_id_for(%{data: %{"object" => id}}) when is_binary(id), do: id

  defp object_id_for(_activity), do: nil

  # Retained notifications can outlive requests and event objects. Resolve only
  # cached activities; rendering must not fetch a vanished request from a peer.
  defp participation_request(activity) do
    case object_id_for(activity) do
      id when is_binary(id) -> Activity.get_by_ap_id(id)
      _ -> nil
    end
  end

  defp participation_status(activity) do
    case object_id_for(activity) do
      id when is_binary(id) -> Activity.get_create_by_object_ap_id(id)
      _ -> nil
    end
  end

  @parent_types ~w{Like Announce EmojiReact Update}

  def render("index.json", %{notifications: notifications, for: reading_user} = opts) do
    activities = Enum.map(notifications, & &1.activity)

    parent_activities =
      activities
      |> Enum.filter(fn
        %{data: %{"type" => type}} ->
          type in @parent_types
      end)
      |> Enum.map(&object_id_for/1)
      |> Activity.create_by_object_ap_id()
      |> Activity.with_preloaded_object(:left)
      |> Pleroma.Repo.all()

    publication_authors = Visibility.load_publication_authors(activities ++ parent_activities)

    move_activities_targets =
      activities
      |> Enum.filter(&(&1.data["type"] == "Move"))
      |> Enum.map(&User.get_cached_by_ap_id(&1.data["target"]))
      |> Enum.filter(& &1)

    actors_by_ap_id =
      (activities ++ parent_activities)
      |> Enum.map(& &1.data["actor"])
      |> Enum.filter(&is_binary/1)
      |> Enum.uniq()
      |> Enum.map(fn actor ->
        Map.get_lazy(publication_authors, actor, fn -> User.get_cached_by_ap_id(actor) end)
      end)
      |> Enum.filter(& &1)
      |> Map.new(&{&1.ap_id, &1})

    actors =
      actors_by_ap_id
      |> Map.values()
      |> Kernel.++(move_activities_targets)
      |> Enum.uniq_by(& &1.id)

    relationships_opt =
      cond do
        Map.has_key?(opts, :relationships) ->
          opts[:relationships]

        is_nil(reading_user) ->
          UserRelationship.view_relationships_option(nil, [])

        true ->
          UserRelationship.view_relationships_option(reading_user, actors)
      end

    rendered_accounts =
      Map.new(actors, fn actor ->
        account =
          AccountView.render("show.json", %{
            user: actor,
            for: reading_user,
            relationships: relationships_opt
          })

        {actor.id, account}
      end)

    opts =
      opts
      |> Map.put(:parent_activities, parent_activities)
      |> Map.put(
        :status_reader_state,
        Activity.status_reader_state(activities ++ parent_activities, reading_user)
      )
      |> Map.put(
        :status_expirations,
        StatusView.get_status_expirations(activities ++ parent_activities, reading_user)
      )
      |> Map.put(:relationships, relationships_opt)
      |> Map.put(:publication_authors, publication_authors)
      |> Map.put(:following, User.following(reading_user))
      |> Map.put(:mention_users, StatusView.get_mention_users(activities))
      |> Map.put(:notification_actors, actors_by_ap_id)
      |> Map.put(:rendered_accounts, rendered_accounts)
      |> Map.put(:filter_context, "notifications")
      |> Map.put(
        :status_filters,
        StatusView.get_filters_for_context(reading_user, "notifications")
      )

    safe_render_many(notifications, NotificationView, "show.json", opts)
  end

  def render("grouped_index.json", %{notifications: notifications} = opts) do
    grouped_types = Notification.normalize_grouped_types(opts[:grouped_types])

    opts
    |> Map.delete(:notifications)
    |> Map.put(
      :notification_groups,
      Notification.group_notifications(notifications, grouped_types)
    )
    |> then(&render("grouped_index.json", &1))
  end

  def render(
        "grouped_index.json",
        %{notification_groups: notification_groups, for: reading_user} = opts
      ) do
    grouped_types = Notification.normalize_grouped_types(opts[:grouped_types])
    notification_group_counts = Map.get(opts, :notification_group_counts, %{})
    notification_group_bounds = Map.get(opts, :notification_group_bounds, %{})
    include_page_metadata = Map.get(opts, :include_page_metadata, true)
    following = User.following(reading_user)
    representative_notifications = Enum.map(notification_groups, &List.first/1)
    activities = Enum.map(representative_notifications, & &1.activity)

    status_opts = %{
      for: reading_user,
      following: following,
      mention_users: StatusView.get_mention_users(activities),
      filter_context: "notifications",
      publication_authors: Visibility.load_publication_authors(activities),
      status_filters: StatusView.get_filters_for_context(reading_user, "notifications"),
      status_reader_state: Activity.status_reader_state(activities, reading_user),
      status_expirations: StatusView.get_status_expirations(activities, reading_user)
    }

    statuses =
      representative_notifications
      |> Enum.map(&render("show.json", Map.put(status_opts, :notification, &1)))
      |> Enum.map(& &1[:status])
      |> Enum.filter(& &1)
      |> Enum.uniq_by(& &1[:id])

    accounts =
      notification_groups
      |> List.flatten()
      |> notification_accounts()

    %{
      accounts: AccountView.render("index.json", %{users: accounts, for: reading_user}),
      statuses: statuses,
      notification_groups:
        Enum.map(
          notification_groups,
          &render_group(
            &1,
            reading_user,
            grouped_types,
            notification_group_counts,
            notification_group_bounds,
            include_page_metadata
          )
        )
    }
  end

  def render(
        "show.json",
        %{
          notification: %Notification{activity: activity} = notification,
          for: reading_user
        } = opts
      ) do
    actor =
      Map.get(opts[:notification_actors] || %{}, activity.data["actor"]) ||
        User.get_cached_by_ap_id(activity.data["actor"])

    parent_activity_fn = fn ->
      if opts[:parent_activities] do
        Activity.Queries.find_by_object_ap_id(opts[:parent_activities], object_id_for(activity))
      else
        Activity.get_create_by_object_ap_id(object_id_for(activity))
      end
    end

    # Note: :relationships contain user mutes (needed for :muted flag in :status)
    status_render_opts = %{
      following: opts[:following],
      filter_context: opts[:filter_context],
      mention_users: opts[:mention_users],
      publication_authors: opts[:publication_authors],
      relationships: opts[:relationships],
      rendered_accounts: opts[:rendered_accounts],
      users_by_ap_id: opts[:notification_actors],
      status_filters: opts[:status_filters],
      status_reader_state: opts[:status_reader_state],
      status_expirations: opts[:status_expirations]
    }

    account = rendered_account(actor, opts, reading_user)

    response = %{
      id: to_string(notification.id),
      group_key: Notification.group_key(notification),
      type: notification.type,
      created_at: CommonAPI.Utils.to_masto_date(notification.inserted_at),
      account: account,
      pleroma: %{
        is_muted: muted?(reading_user, actor, opts),
        is_seen: notification.seen
      }
    }

    case notification.type do
      type when type in ["mention", "status", "poll", "pleroma:event_reminder"] ->
        put_status(response, activity, reading_user, status_render_opts)

      "favourite" ->
        put_status(response, parent_activity_fn.(), reading_user, status_render_opts)

      "reblog" ->
        put_status(response, parent_activity_fn.(), reading_user, status_render_opts)

      type when type in ["update", "pleroma:event_update"] ->
        put_status(response, parent_activity_fn.(), reading_user, status_render_opts)

      "move" ->
        put_target(response, activity, reading_user, %{})

      "pleroma:emoji_reaction" ->
        response
        |> put_status(parent_activity_fn.(), reading_user, status_render_opts)
        |> put_emoji(activity)

      "pleroma:chat_mention" ->
        put_chat_message(response, activity, reading_user, status_render_opts)

      "pleroma:report" ->
        put_report(response, activity, reading_user)

      "pleroma:participation_accepted" ->
        request_activity = participation_request(activity)
        create_activity = participation_status(request_activity)

        response
        |> put_status(create_activity, reading_user, status_render_opts)
        |> put_participation_request(request_activity)

      "pleroma:participation_request" ->
        create_activity = participation_status(activity)

        response
        |> put_status(create_activity, reading_user, status_render_opts)
        |> put_participation_request(activity)

      type when type in ["follow", "follow_request"] ->
        put_follow_group(response, notification, reading_user, opts)
    end
  end

  defp put_report(response, activity, reading_user) do
    report_render =
      ReportView.render(
        "show.json",
        Map.put(Report.extract_report_info(activity), :for, reading_user)
      )

    Map.put(response, :report, report_render)
  end

  defp render_group(
         [%Notification{} = notification | _] = notifications,
         reading_user,
         grouped_types,
         notification_group_counts,
         notification_group_bounds,
         include_page_metadata
       ) do
    latest_notification = List.first(notifications)
    oldest_notification = List.last(notifications)
    status_activity = status_activity_for_group(notifications, grouped_types)
    group_key = Notification.group_key(notification, grouped_types)
    bounds = Map.get(notification_group_bounds, group_key, %{})

    response = %{
      group_key: group_key,
      notifications_count: Map.get(notification_group_counts, group_key, length(notifications)),
      type: notification.type,
      most_recent_notification_id:
        bounds
        |> Map.get(:page_max_id, latest_notification.id)
        |> to_string(),
      sample_account_ids:
        notifications
        |> notification_actors()
        |> Enum.map(&to_string(&1.id))
    }

    response =
      if include_page_metadata do
        Map.merge(response, %{
          page_min_id:
            bounds
            |> Map.get(:page_min_id, oldest_notification.id)
            |> to_string(),
          page_max_id:
            bounds
            |> Map.get(:page_max_id, latest_notification.id)
            |> to_string(),
          latest_page_notification_at:
            bounds
            |> Map.get(:latest_page_notification_at, latest_notification.inserted_at)
            |> CommonAPI.Utils.to_masto_date()
        })
      else
        response
      end

    response =
      if status_activity do
        Map.put(response, :status_id, to_string(status_activity.id))
      else
        response
      end

    put_group_details(response, notification, reading_user)
  end

  defp put_group_details(response, %Notification{type: type} = notification, _reading_user)
       when type in ["follow", "follow_request"] do
    case follow_group_target(notification) do
      %User{id: id} ->
        response
        |> Map.put(:type, "group_" <> type)
        |> Map.put(:target_id, to_string(id))

      _ ->
        response
    end
  end

  defp put_group_details(response, %Notification{type: "move", activity: activity}, _reading_user) do
    case User.get_cached_by_ap_id(activity.data["target"]) do
      %User{id: id} -> Map.put(response, :target_id, to_string(id))
      _ -> response
    end
  end

  defp put_group_details(
         response,
         %Notification{type: "pleroma:emoji_reaction", activity: activity},
         _reading_user
       ) do
    put_emoji(response, activity)
  end

  defp put_group_details(
         response,
         %Notification{type: "pleroma:chat_mention", activity: activity},
         reading_user
       ) do
    put_chat_message(response, activity, reading_user, %{})
  end

  defp put_group_details(
         response,
         %Notification{type: "pleroma:report", activity: activity},
         reading_user
       ) do
    put_report(response, activity, reading_user)
  end

  defp put_group_details(response, _notification, _reading_user), do: response

  defp status_activity_for_group([%Notification{} = notification | _], grouped_types) do
    status_activity_for(notification, grouped_types)
  end

  defp status_activity_for(%Notification{type: type, activity: activity}, _grouped_types)
       when type in ["mention", "status", "poll", "pleroma:event_reminder"] do
    activity
  end

  defp status_activity_for(%Notification{type: type} = notification, grouped_types)
       when type in ["favourite", "reblog"] do
    group_key = Notification.group_key(notification, grouped_types)

    case String.split(group_key, "-", parts: 3) do
      [^type, activity_id, _bucket] ->
        case Activity.create_by_id_with_object(activity_id) do
          %Activity{} = activity -> activity
          _ -> parent_status_activity(notification.activity)
        end

      _ ->
        parent_status_activity(notification.activity)
    end
  end

  defp status_activity_for(%Notification{type: type, activity: activity}, _grouped_types)
       when type in ["update", "pleroma:event_update", "pleroma:emoji_reaction"] do
    parent_status_activity(activity)
  end

  defp status_activity_for(
         %Notification{type: "pleroma:participation_accepted", activity: activity},
         _grouped_types
       ) do
    activity |> participation_request() |> participation_status()
  end

  defp status_activity_for(
         %Notification{type: "pleroma:participation_request", activity: activity},
         _grouped_types
       ) do
    participation_status(activity)
  end

  defp status_activity_for(_, _grouped_types), do: nil

  defp parent_status_activity(activity) do
    Activity.get_create_by_object_ap_id(object_id_for(activity))
  end

  defp notification_actors(notifications) do
    notifications
    |> Enum.map(&User.get_cached_by_ap_id(&1.activity.data["actor"]))
    |> Enum.filter(& &1)
    |> Enum.uniq_by(& &1.id)
  end

  defp notification_accounts(notifications) do
    move_targets =
      notifications
      |> Enum.filter(&(&1.type == "move"))
      |> Enum.map(&User.get_cached_by_ap_id(&1.activity.data["target"]))
      |> Enum.filter(& &1)

    group_targets = notifications |> Enum.map(&follow_group_target/1) |> Enum.filter(& &1)

    notifications
    |> notification_actors()
    |> Kernel.++(move_targets)
    |> Kernel.++(group_targets)
    |> Enum.uniq_by(& &1.id)
  end

  defp put_follow_group(response, notification, reading_user, opts) do
    case follow_group_target(notification) do
      %User{} = group ->
        response
        |> Map.put(:type, "group_" <> notification.type)
        |> Map.put(:target, rendered_account(group, opts, reading_user))

      _ ->
        response
    end
  end

  defp follow_group_target(%Notification{type: type, activity: activity, user_id: recipient_id})
       when type in ["follow", "follow_request"] do
    # Manager notifications concern the Follow's target, not the account
    # receiving the notification. Never fetch a remote actor during rendering.
    target_id =
      case activity.data["object"] do
        %{"id" => id} when is_binary(id) -> id
        id when is_binary(id) -> id
        _ -> nil
      end

    case target_id && User.get_cached_by_ap_id(target_id) do
      %User{actor_type: "Group", local: true, id: id} = group when id != recipient_id -> group
      _ -> nil
    end
  end

  defp follow_group_target(_notification), do: nil

  defp rendered_account(user, opts, reading_user) do
    Map.get(opts[:rendered_accounts] || %{}, user.id) ||
      AccountView.render("show.json", %{user: user, for: reading_user})
  end

  defp muted?(reading_user, actor, opts) do
    UserRelationship.exists?(
      get_in(opts, [:relationships, :user_relationships]),
      :mute,
      reading_user,
      actor,
      &User.mutes?/2
    )
  end

  defp put_emoji(response, activity) do
    response
    |> Map.put(:emoji, activity.data["content"])
    |> Map.put(:emoji_url, MediaProxy.url(Pleroma.Emoji.emoji_url(activity.data)))
  end

  defp put_chat_message(response, activity, reading_user, opts) do
    object = Object.normalize(activity, fetch: false)
    author = User.get_cached_by_ap_id(object.data["actor"])
    chat = Pleroma.Chat.get(reading_user.id, author.ap_id)
    cm_ref = MessageReference.for_chat_and_object(chat, object)
    render_opts = Map.merge(opts, %{for: reading_user, chat_message_reference: cm_ref})
    chat_message_render = MessageReferenceView.render("show.json", render_opts)

    Map.put(response, :chat_message, chat_message_render)
  end

  defp put_status(response, activity, reading_user, opts) do
    status_render_opts = Map.merge(opts, %{activity: activity, for: reading_user})
    status_render = StatusView.render("show.json", status_render_opts)

    Map.put(response, :status, status_render)
  end

  defp put_target(response, activity, reading_user, opts) do
    target_user = User.get_cached_by_ap_id(activity.data["target"])
    target_render = rendered_account(target_user, opts, reading_user)

    Map.put(response, :target, target_render)
  end

  defp put_participation_request(response, nil), do: response

  defp put_participation_request(response, activity) do
    Map.put(response, :participation_message, activity.data["participationMessage"])
  end
end

# end of notification_view.ex
