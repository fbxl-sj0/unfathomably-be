# Unfathomably Web Push notification delivery
# File: impl.ex
# Purpose: build private notification payloads and classify subscription deliveries.
# Responsibilities: scoped fanout, payload formatting and endpoint retirement.
# HTTP destination policy and job retry timing are owned by dedicated helpers.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Push.Impl do
  @moduledoc "The module represents implementation push web notification"

  alias Pleroma.Activity
  alias Pleroma.Notification
  alias Pleroma.Notification.Policy
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Metadata.Utils
  alias Pleroma.Web.Push.RetryAfter
  alias Pleroma.Web.Push.Subscription
  alias Pleroma.Workers.WebPusherWorker

  require Logger
  import Ecto.Query

  @types ["Create", "Follow", "Announce", "Like", "Move", "EmojiReact", "Update", "Join"]
  @title_character_limit 80
  @body_character_limit 80

  # A parent fanout can retry after a partial queue insert. Include terminal
  # children for a day so that retry does not resend successful notifications.
  @delivery_unique [
    period: 86_400,
    fields: [:worker, :args],
    keys: [:op, :notification_id, :subscription_id],
    states: [
      :available,
      :scheduled,
      :executing,
      :retryable,
      :suspended,
      :completed,
      :cancelled,
      :discarded
    ]
  ]

  @doc "Queue one independent delivery per enabled subscription without persisting payload secrets."
  def enqueue(%{activity: %{data: %{"type" => type}}, user_id: user_id, id: id} = notification)
      when type in @types do
    with {:ok, _user} <- Policy.authorize_delivery(notification) do
      user_id
      |> fetch_subscriptions()
      |> Enum.filter(&(not is_nil(&1.token) and Subscription.enabled?(&1, notification.type)))
      |> Enum.reduce_while({:ok, []}, fn subscription, {:ok, jobs} ->
        case WebPusherWorker.enqueue(
               "web_push_one",
               %{"notification_id" => id, "subscription_id" => subscription.id},
               unique: @delivery_unique
             ) do
          {:ok, job} -> {:cont, {:ok, [job | jobs]}}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    end
  end

  def enqueue(_notification), do: {:cancel, :unknown_type}

  @doc "Performs sending notifications for user subscriptions"
  @spec perform(Notification.t()) :: {:ok, list()} | {:error, :unknown_type} | {:cancel, atom()}
  def perform(notification), do: perform(notification, :all)

  def perform(
        %{
          activity: %{data: %{"type" => activity_type}} = activity,
          user_id: user_id
        } = notification,
        subscription_id
      )
      when activity_type in @types do
    with {:ok, user} <- Policy.authorize_delivery(notification) do
      actor = User.get_cached_by_ap_id(notification.activity.data["actor"])

      mastodon_type = notification.type
      gcm_api_key = Application.get_env(:web_push_encryption, :gcm_api_key)
      avatar_url = User.avatar_url(actor)
      object = Object.normalize(activity, fetch: false)
      notification = Map.put(notification, :user, user)
      direct_conversation_id = Activity.direct_conversation_id(activity, user)

      for subscription <- fetch_subscriptions(user_id, subscription_id),
          not is_nil(subscription.token),
          Subscription.enabled?(subscription, mastodon_type) do
        %{
          access_token: subscription.token.token,
          notification_id: notification.id,
          notification_type: mastodon_type,
          icon: avatar_url,
          preferred_locale: "en",
          pleroma: %{
            activity_id: notification.activity.id,
            direct_conversation_id: direct_conversation_id
          }
        }
        |> Map.merge(build_content(notification, actor, object, mastodon_type))
        |> Jason.encode!()
        |> push_message(build_sub(subscription), gcm_api_key, subscription)
      end
      |> (&{:ok, &1}).()
    end
  end

  def perform(_, _subscription_id) do
    Logger.warning("Unknown notification type")
    {:error, :unknown_type}
  end

  @doc "Push message to web"
  def push_message(body, sub, api_key, subscription) do
    try do
      case WebPushEncryption.send_web_push(body, sub, api_key) do
        # RFC 8030 distinguishes an expired endpoint from a delivery failure.
        # A bad payload, VAPID failure or rate limit does not revoke the user's
        # browser subscription. Providers also use 404 for missing endpoints.
        {:ok, %{status: code}} when code in [404, 410] ->
          Logger.debug("Removing subscription record")
          # Another delivery may already have retired this row, or the browser
          # may have replaced its endpoint while this request was in flight.
          # Retire only the subscription credentials that actually failed.
          from(s in Subscription,
            where:
              s.id == ^subscription.id and s.endpoint == ^subscription.endpoint and
                s.key_auth == ^subscription.key_auth and s.key_p256dh == ^subscription.key_p256dh
          )
          |> Repo.delete_all()

          :ok

        {:ok, %{status: 429} = response} ->
          {:snooze, RetryAfter.seconds(Map.get(response, :headers, []))}

        {:ok, %{status: code}} when code in 200..299 ->
          :ok

        {:ok, %{status: code}} ->
          Logger.error("Web Push Notification failed with code: #{code}")
          {:error, {:http, code}}

        {:error, reason}
        when reason in [:invalid_push_endpoint, :invalid_address, :private_network_address] ->
          Logger.warning(
            "Web Push endpoint rejected for subscription #{subscription.id}: #{reason}"
          )

          {:cancel, reason}

        error ->
          Logger.error("Web Push Notification failed with #{inspect(error)}")
          :error
      end
    rescue
      error ->
        Logger.error("Web Push Notification failed with #{inspect(error)}")
        :error
    end
  end

  @doc "Gets user subscriptions"
  def fetch_subscriptions(user_id) do
    fetch_subscriptions(user_id, :all)
  end

  defp fetch_subscriptions(user_id, subscription_id) do
    query =
      Subscription
      |> where(user_id: ^user_id)
      |> preload(:token)

    query =
      case subscription_id do
        :all ->
          # Older installations can already have more subscriptions than the
          # registration limit. Bound the query before preloading their tokens.
          query
          |> order_by(desc: :id)
          |> limit(^Subscription.account_limit())

        id ->
          where(query, id: ^id)
      end

    Repo.all(query)
  end

  def build_sub(subscription) do
    %{
      keys: %{
        p256dh: subscription.key_p256dh,
        auth: subscription.key_auth
      },
      endpoint: subscription.endpoint
    }
  end

  def build_content(notification, actor, object, mastodon_type \\ nil)

  def build_content(
        %{
          user: %{notification_settings: %{hide_notification_contents: true}}
        } = notification,
        _actor,
        _object,
        mastodon_type
      ) do
    %{body: format_title(notification, mastodon_type)}
    |> sanitize_push_content()
  end

  def build_content(notification, actor, object, mastodon_type) do
    mastodon_type = mastodon_type || notification.type

    %{
      title: format_title(notification, mastodon_type),
      body: format_body(notification, actor, object, mastodon_type)
    }
    |> sanitize_push_content()
  end

  # Push payloads are rendered outside the application UI. Enforce plaintext
  # and length bounds at this final boundary so a newly added formatter cannot
  # accidentally expose remote HTML, compatibility markup, or oversized text.
  defp sanitize_push_content(content) do
    [{:title, @title_character_limit}, {:body, @body_character_limit}]
    |> Enum.reduce(content, fn {field, limit}, content ->
      case Map.fetch(content, field) do
        {:ok, value} when is_binary(value) ->
          Map.put(content, field, Utils.scrub_html_and_truncate(value, limit))

        _value ->
          content
      end
    end)
  end

  def format_body(activity, actor, object, mastodon_type \\ nil)

  def format_body(_activity, actor, %{data: %{"type" => "ChatMessage"} = data}, _) do
    case data["content"] do
      nil ->
        "@#{actor.nickname}: (Attachment)"

      content ->
        "@#{actor.nickname}: #{Utils.scrub_html_and_truncate(content, @body_character_limit)}"
    end
  end

  def format_body(
        %{type: "poll"},
        _actor,
        %{data: %{"type" => "Question"} = data},
        _mastodon_type
      ) do
    question = poll_question(data)
    options = poll_option_summary(data)

    body =
      if options == "" do
        "Poll ended: #{question}"
      else
        "Poll ended: #{question} (#{options})"
      end

    Utils.scrub_html_and_truncate(body, @body_character_limit)
  end

  def format_body(
        %{activity: %{data: %{"type" => "Create"}}},
        actor,
        %{data: %{"content" => content}},
        _mastodon_type
      ) do
    "@#{actor.nickname}: #{Utils.scrub_html_and_truncate(content, @body_character_limit)}"
  end

  def format_body(
        %{activity: %{data: %{"type" => "Announce"}}},
        actor,
        %{data: %{"content" => content}},
        _mastodon_type
      ) do
    "@#{actor.nickname} repeated: #{Utils.scrub_html_and_truncate(content, @body_character_limit)}"
  end

  def format_body(
        %{activity: %{data: %{"type" => "Join", "object" => group_ap_id}}} = notification,
        actor,
        _object,
        mastodon_type
      ) do
    mastodon_type = mastodon_type || notification.type
    group_name = group_name(group_ap_id)

    case mastodon_type do
      "group_follow_request" -> "@#{actor.nickname} has requested to follow #{group_name}"
      _ -> "@#{actor.nickname} has followed #{group_name}"
    end
  end

  def format_body(
        %{activity: %{data: %{"type" => "EmojiReact", "content" => content}}},
        actor,
        _object,
        _mastodon_type
      ) do
    "@#{actor.nickname} reacted with #{content}"
  end

  def format_body(
        %{activity: %{data: %{"type" => type}}} = notification,
        actor,
        _object,
        mastodon_type
      )
      when type in ["Follow", "Like"] do
    mastodon_type = mastodon_type || notification.type

    case mastodon_type do
      "follow" -> "@#{actor.nickname} has followed you"
      "follow_request" -> "@#{actor.nickname} has requested to follow you"
      "favourite" -> "@#{actor.nickname} has favorited your post"
    end
  end

  def format_body(
        %{activity: %{data: %{"type" => "Update"}}},
        actor,
        _object,
        _mastodon_type
      ) do
    "@#{actor.nickname} edited a status"
  end

  def format_title(activity, mastodon_type \\ nil)

  def format_title(%{activity: %{data: %{"directMessage" => true}}}, _mastodon_type) do
    "New Direct Message"
  end

  def format_title(%{type: type}, mastodon_type) do
    case mastodon_type || type do
      "mention" -> "New Mention"
      "status" -> "New Status"
      "follow" -> "New Follower"
      "follow_request" -> "New Follow Request"
      "reblog" -> "New Repeat"
      "favourite" -> "New Favorite"
      "poll" -> "Poll Results"
      "update" -> "New Update"
      "group_follow" -> "New Group Follower"
      "group_follow_request" -> "New Group Follow Request"
      "pleroma:chat_mention" -> "New Chat Message"
      "pleroma:emoji_reaction" -> "New Reaction"
      type -> "New #{String.capitalize(type || "event")}"
    end
  end

  defp poll_question(%{"content" => content})
       when is_binary(content) and byte_size(content) > 0 do
    Utils.scrub_html_and_truncate(content, @body_character_limit)
  end

  defp poll_question(%{"name" => name}) when is_binary(name) and byte_size(name) > 0 do
    Utils.scrub_html_and_truncate(name, @body_character_limit)
  end

  defp poll_question(_), do: "a poll"

  defp poll_option_summary(%{"oneOf" => options}), do: poll_option_summary(options)
  defp poll_option_summary(%{"anyOf" => options}), do: poll_option_summary(options)

  defp poll_option_summary(options) when is_list(options) do
    options
    |> Enum.map(&poll_option_line/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.join("; ")
  end

  defp poll_option_summary(_), do: ""

  defp poll_option_line(%{"name" => name, "replies" => %{"totalItems" => count}})
       when is_binary(name) do
    "#{name}: #{count}"
  end

  defp poll_option_line(%{"name" => name}) when is_binary(name), do: name
  defp poll_option_line(_), do: nil

  defp group_name(ap_id) when is_binary(ap_id) do
    case User.get_cached_by_ap_id(ap_id) do
      %User{name: name} when is_binary(name) and name != "" -> name
      %User{nickname: nickname} -> nickname
      _ -> "the group"
    end
  end

  defp group_name(_), do: "the group"
end

# end of impl.ex
