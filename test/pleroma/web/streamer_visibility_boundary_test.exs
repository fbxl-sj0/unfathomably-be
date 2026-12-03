# Unfathomably streaming audience boundary
# File: streamer_visibility_boundary_test.exs
# Purpose: Check status permissions at the final live-update renderer.
# Covers loaded objects, public wrappers and permissions changed after subscription.
# This suite does not prove peer wire delivery or HA websocket fanout.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.StreamerVisibilityBoundaryTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.WebsocketHandler
  alias Pleroma.Web.Streamer
  alias Pleroma.Web.StreamerView

  require Pleroma.Constants

  setup do
    clear_config([:instance, :skip_thread_containment], true)
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)

    author = insert(:user)
    recipient = insert(:user)
    outsider = insert(:user, skip_thread_containment: true)

    {:ok, direct} =
      CommonAPI.post(author, %{
        status: "Private message @#{recipient.nickname}",
        visibility: "direct"
      })

    %{author: author, recipient: recipient, outsider: outsider, direct: direct}
  end

  for template <- ["update.json", "status_update.json"] do
    for topic <- ["group:sample", "source:sample"] do
      test "#{template} on #{topic} denies a nonrecipient", context do
        refute Visibility.visible_for_user?(context.direct, context.outsider)

        assert is_nil(
                 StreamerView.render(
                   unquote(template),
                   context.direct,
                   context.outsider,
                   unquote(topic)
                 )
               )
      end
    end

    test "#{template} denies an anonymous direct-post render", %{direct: direct} do
      assert is_nil(StreamerView.render(unquote(template), direct, "public"))
    end

    test "#{template} respects anonymous activity restrictions", %{author: author} do
      {:ok, activity} = CommonAPI.post(author, %{status: "Public but login required"})
      clear_config([:restrict_unauthenticated, :activities, :local], true)

      assert is_nil(StreamerView.render(unquote(template), activity, "public"))
    end

    test "#{template} permits the addressed direct-post recipient", context do
      assert_payload(
        StreamerView.render(
          unquote(template),
          context.direct,
          context.recipient,
          "direct:sample"
        ),
        context.direct
      )
    end

    test "#{template} permits the author of a restricted post", context do
      assert_payload(
        StreamerView.render(unquote(template), context.direct, context.author, "user:sample"),
        context.direct
      )
    end

    test "#{template} permits anonymous public posts when enabled", %{author: author} do
      {:ok, activity} = CommonAPI.post(author, %{status: "Public content"})

      assert_payload(StreamerView.render(unquote(template), activity, "public"), activity)
    end

    test "#{template} denies a public envelope around a restricted object", context do
      activity = public_envelope(context.direct)
      refute Visibility.visible_for_user?(activity, context.outsider)

      assert is_nil(
               StreamerView.render(unquote(template), activity, context.outsider, "group:sample")
             )

      assert is_nil(StreamerView.render(unquote(template), activity, "group:sample"))
    end

    test "#{template} loads the object before checking a nonrecipient", context do
      activity = Activity.get_by_id(context.direct.id)
      assert %Ecto.Association.NotLoaded{} = activity.object

      assert is_nil(
               StreamerView.render(unquote(template), activity, context.outsider, "source:sample")
             )
    end

    test "#{template} observes follower access removed after subscription", context do
      User.follow(context.outsider, context.author, :follow_accept)

      {:ok, activity} =
        CommonAPI.post(context.author, %{status: "For followers", visibility: "private"})

      assert Visibility.visible_for_user?(activity, context.outsider)

      assert_payload(
        StreamerView.render(unquote(template), activity, context.outsider, "group:sample"),
        activity
      )

      User.unfollow(context.outsider, context.author)
      refute Visibility.visible_for_user?(activity, context.outsider)

      assert is_nil(
               StreamerView.render(unquote(template), activity, context.outsider, "group:sample")
             )
    end

    test "#{template} rechecks a committed privacy change instead of its queued public snapshot",
         context do
      {:ok, activity} = CommonAPI.post(context.author, %{status: "Previously public"})
      snapshot = Activity.get_by_id_with_object(activity.id)
      object = snapshot.object

      assert {:ok, _} =
               object
               |> Ecto.Changeset.change(
                 data: Map.merge(object.data, %{"to" => [context.author.ap_id], "cc" => []})
               )
               |> Repo.update()

      # Leave the old envelope public deliberately. The object and envelope
      # are independent permission boundaries, not interchangeable snapshots.
      assert is_nil(StreamerView.render(unquote(template), snapshot, "public"))

      assert is_nil(
               StreamerView.render(unquote(template), snapshot, context.outsider, "user:sample")
             )

      assert_payload(
        StreamerView.render(unquote(template), snapshot, context.author, "user:sample"),
        activity
      )
    end

    test "#{template} suppresses an event whose stored activity was removed", context do
      snapshot = Activity.get_by_id_with_object(context.direct.id)
      assert {:ok, _} = Repo.delete(snapshot)

      assert is_nil(
               StreamerView.render(
                 unquote(template),
                 snapshot,
                 context.recipient,
                 "direct:sample"
               )
             )
    end

    test "#{template} renders committed content rather than queued object data", context do
      snapshot = Activity.get_by_id_with_object(context.direct.id)
      object = snapshot.object

      assert {:ok, %Object{}} =
               object
               |> Ecto.Changeset.change(
                 data: Map.put(object.data, "content", "Committed content")
               )
               |> Repo.update()

      message =
        StreamerView.render(unquote(template), snapshot, context.recipient, "direct:sample")

      payload = message |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
      assert payload["content"] =~ "Committed content"
      refute payload["content"] =~ "Private message"
    end
  end

  for topic <- ["group:sample", "source:sample"] do
    test "authenticated transport does not push a restricted status on #{topic}", context do
      # Deliberately reach the renderer with containment opted out. Mute/block
      # filtering is separate from the object's own audience authorization.
      refute Streamer.filtered_by_user?(context.outsider, context.direct)
      state = %{user: context.outsider}

      assert {:ok, ^state} =
               WebsocketHandler.handle_info(
                 {:render_with_user, StreamerView, "update.json", context.direct, unquote(topic)},
                 state
               )
    end
  end

  test "authenticated transport still pushes an addressed status", context do
    state = %{user: context.recipient}

    assert {:push, {:text, message}, _updated} =
             WebsocketHandler.handle_info(
               {:render_with_user, StreamerView, "update.json", context.direct, "direct:sample"},
               state
             )

    assert_payload(message, context.direct)
  end

  defp public_envelope(activity) do
    public = Pleroma.Constants.as_public()

    %{
      activity
      | data: Map.merge(activity.data, %{"type" => "Announce", "to" => [public], "cc" => []}),
        recipients: [public]
    }
  end

  defp assert_payload(message, activity) do
    assert is_binary(message)
    payload = message |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
    assert payload["id"] == activity.id
  end
end

# end of streamer_visibility_boundary_test.exs
