# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably streamer_view.ex: Render streaming envelopes, status projections
# and allowlisted transport error codes. This view does not own subscriptions,
# schedule timers or expose arbitrary client-supplied error payloads.

defmodule Pleroma.Web.StreamerView do
  use Pleroma.Web, :view

  alias Pleroma.Activity
  alias Pleroma.Conversation.Participation
  alias Pleroma.Marker
  alias Pleroma.Notification
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.MastodonAPI.NotificationView

  require Pleroma.Constants

  def render("update.json", %Activity{} = activity, %User{} = user, topic) do
    render_status_event("update", activity, user, topic)
  end

  def render("status_update.json", %Activity{} = activity, %User{} = user, topic) do
    render_status_event("status.update", activity, user, topic)
  end

  def render("notification.json", %Notification{} = notify, %User{} = user, topic) do
    %{
      stream: render("stream.json", %{topic: topic}),
      event: "notification",
      payload:
        "show.json"
        |> NotificationView.render(%{notification: notify, for: user})
        |> Jason.encode!()
    }
    |> Jason.encode!()
  end

  def render("update.json", %Activity{} = activity, topic) do
    render_status_event("update", activity, nil, topic)
  end

  def render("status_update.json", %Activity{} = activity, topic) do
    render_status_event("status.update", activity, nil, topic)
  end

  def render("chat_update.json", %{chat_message_reference: cm_ref}, topic) do
    # Explicitly giving the cmr for the object here, so we don't accidentally
    # send a later 'last_message' that was inserted between inserting this and
    # streaming it out
    #
    # It also contains the chat with a cache of the correct unread count
    Logger.debug("Trying to stream out #{inspect(cm_ref)}")

    representation =
      Pleroma.Web.PleromaAPI.ChatView.render(
        "show.json",
        %{last_message: cm_ref, chat: cm_ref.chat}
      )

    %{
      stream: render("stream.json", %{topic: topic}),
      event: "pleroma:chat_update",
      payload:
        representation
        |> Jason.encode!()
    }
    |> Jason.encode!()
  end

  def render(
        "follow_relationships_update.json",
        %{follower: follower, following: following} = item,
        topic
      ) do
    %{
      stream: render("stream.json", %{topic: topic}),
      event: "pleroma:follow_relationships_update",
      payload:
        %{
          state: item.state,
          follower: %{
            id: follower.id,
            follower_count: follower.follower_count,
            following_count: follower.following_count
          },
          following: %{
            id: following.id,
            follower_count:
              if(!following.hide_followers_count or !following.hide_followers,
                do: following.follower_count,
                else: 0
              ),
            following_count:
              if(!following.hide_follows_count or !following.hide_follows,
                do: following.following_count,
                else: 0
              )
          }
        }
        |> Jason.encode!()
    }
    |> Jason.encode!()
  end

  def render("conversation.json", %Participation{} = participation, topic) do
    # A stored participation is not proof that its current messages are visible.
    # Recheck persisted visibility at delivery and suppress cleanup races rather
    # than announcing a hidden/empty thread or a JSON-null status to the client.
    with %User{} = user <- User.get_cached_by_id(participation.user_id),
         id when is_binary(id) <- Participation.latest_visible_activity_id(participation, user),
         participation = %{participation | user: user, last_activity_id: id},
         %{last_status: %{} = _status} = payload <-
           Pleroma.Web.MastodonAPI.ConversationView.render("participation.json", %{
             participation: participation,
             for: user
           }) do
      Jason.encode!(%{
        stream: render("stream.json", %{topic: topic}),
        event: "conversation",
        payload: Jason.encode!(payload)
      })
    else
      _ -> nil
    end
  end

  def render("marker.json", %Marker{} = marker) do
    %{
      event: "marker",
      payload:
        "markers.json"
        |> Pleroma.Web.MastodonAPI.MarkerView.render(markers: [marker])
        |> Jason.encode!()
    }
    |> Jason.encode!()
  end

  def render("pleroma_respond.json", %{type: type, result: result} = params) do
    %{
      event: "pleroma:respond",
      payload:
        %{
          result: result,
          type: type
        }
        |> Map.merge(maybe_error(params))
        |> Jason.encode!()
    }
    |> Jason.encode!()
  end

  def render("stream.json", %{topic: "user:pleroma_chat:" <> _}), do: ["user:pleroma_chat"]
  def render("stream.json", %{topic: "user:notification:" <> _}), do: ["user:notification"]
  def render("stream.json", %{topic: "user:groups:" <> _}), do: ["user:groups"]
  def render("stream.json", %{topic: "user:sources:" <> _}), do: ["user:sources"]
  def render("stream.json", %{topic: "user:" <> _}), do: ["user"]
  def render("stream.json", %{topic: "direct:" <> _}), do: ["direct"]
  def render("stream.json", %{topic: "list:" <> id}), do: ["list", id]
  def render("stream.json", %{topic: "group:" <> id}), do: ["group", id]
  def render("stream.json", %{topic: "source:" <> id}), do: ["source", id]
  def render("stream.json", %{topic: "hashtag:" <> tag}), do: ["hashtag", tag]

  def render("stream.json", %{topic: "public:remote:media:" <> instance}),
    do: ["public:remote:media", instance]

  def render("stream.json", %{topic: "public:remote:" <> instance}),
    do: ["public:remote", instance]

  def render("stream.json", %{topic: stream}) when stream in Pleroma.Constants.public_streams(),
    do: [stream]

  # Deletion or cleanup can win the race against a queued stream update. A
  # missing representation is not a JSON null status and must not reach clients.
  defp render_status_event(event, activity, user, topic) do
    # Topic access and thread containment are not permission to read a status.
    # Check both the envelope and its loaded object at the last render boundary,
    # including sockets subscribed before a follower relationship was removed.
    # An already-loaded object is only an earlier snapshot: deletion or an edit
    # can commit while this event waits. Never fall back to the stale envelope
    # when its persisted row has disappeared.
    with %Activity{} = current <- Activity.get_by_id_with_object(activity.id),
         true <- Visibility.visible_for_user?(current, user) do
      render_visible_status_event(event, current, user, topic)
    else
      _ -> nil
    end
  end

  defp render_visible_status_event(event, activity, user, topic) do
    case Pleroma.Web.MastodonAPI.StatusView.render("show.json", %{activity: activity, for: user}) do
      %{} = status ->
        Jason.encode!(%{
          stream: render("stream.json", %{topic: topic}),
          event: event,
          payload: Jason.encode!(status)
        })

      nil ->
        nil
    end
  end

  defp maybe_error(%{error: :bad_topic}), do: %{error: "bad_topic"}
  defp maybe_error(%{error: :unauthorized}), do: %{error: "unauthorized"}
  defp maybe_error(%{error: :already_authenticated}), do: %{error: "already_authenticated"}
  defp maybe_error(%{error: :too_many_subscriptions}), do: %{error: "too_many_subscriptions"}
  defp maybe_error(_), do: %{}
end

# End of streamer_view.ex
