# SPDX-License-Identifier: AGPL-3.0-only
# Project: Unfathomably native streaming
# File: native_stream_delivery_test.exs
# Purpose: Prove public discovery and addressed delivery through real fanout.
# Responsibilities: Native objects, audience separation and original edit IDs.
# This file does not prove HA WebSocket wire delivery or use production data.

defmodule Pleroma.Web.NativeStreamDeliveryTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Streamer

  @moduletag needs_streamer: true, capture_log: true

  defp native_post(author, visibility \\ "public") do
    {:ok, activity} = CommonAPI.post(author, %{status: "Native article", visibility: visibility})
    object = Object.normalize(activity, false)

    data =
      Map.merge(object.data, %{
        "type" => "Article",
        "name" => "An article",
        "url" => object.data["id"]
      })

    Repo.update!(Ecto.Changeset.change(object, data: data))
    Activity.get_by_id_with_object(activity.id)
  end

  defp subscribe(viewer, token) do
    assert {:ok, "public"} = Streamer.get_topic_and_add_socket("public", viewer, token)
    parent = self()

    # Distinct receivers prove the actual audience path. Counting messages on
    # one receiver could mistake a private public-stream leak for user delivery.
    socket =
      spawn_link(fn ->
        receive do
          :subscribe ->
            assert {:ok, _} = Streamer.get_topic_and_add_socket("user", viewer, token)
            send(parent, {:native_user_ready, self()})
            forward_user_events(parent)
        end
      end)

    Ecto.Adapters.SQL.Sandbox.allow(Repo, parent, socket)
    send(socket, :subscribe)
    assert_receive {:native_user_ready, ^socket}
    on_exit(fn -> send(socket, :stop) end)
  end

  defp forward_user_events(parent) do
    receive do
      :stop ->
        :ok

      event ->
        send(parent, {:native_user_event, event})
        forward_user_events(parent)
    end
  end

  test "native discovery beyond the follow graph is delivered on public" do
    %{user: viewer, token: token} = oauth_access(["read"])
    activity = native_post(insert(:user))
    assert CustomObject.discoverable?(activity.object.data)
    subscribe(viewer, token)

    ActivityPub.stream_out(activity)

    assert_receive {:render_with_user, _, "update.json", ^activity, _}
    refute_receive {:native_user_event, {:render_with_user, _, "update.json", ^activity, _}}
  end

  test "private native follower posts use the addressed stream, not public" do
    %{user: viewer, token: token} = oauth_access(["read"])
    author = insert(:user)
    {:ok, _, _, _} = CommonAPI.follow(viewer, author)
    activity = native_post(author, "private")
    subscribe(viewer, token)

    ActivityPub.stream_out(activity)

    assert_receive {:native_user_event, {:render_with_user, _, "update.json", ^activity, _}}
    refute_receive {:render_with_user, _, "update.json", ^activity, _}
  end

  test "a followed public native post can arrive on both subscriptions" do
    %{user: viewer, token: token} = oauth_access(["read"])
    author = insert(:user)
    {:ok, _, _, _} = CommonAPI.follow(viewer, author)
    activity = native_post(author)
    subscribe(viewer, token)

    ActivityPub.stream_out(activity)

    assert_receive {:render_with_user, _, "update.json", ^activity, _}
    assert_receive {:native_user_event, {:render_with_user, _, "update.json", ^activity, _}}
    refute_receive {:render_with_user, _, "update.json", ^activity, _}
    refute_receive {:native_user_event, {:render_with_user, _, "update.json", ^activity, _}}
  end

  test "native edits stream the original Create identity for membership repair" do
    %{user: viewer, token: token} = oauth_access(["read"])
    author = insert(:user)
    activity = native_post(author)
    subscribe(viewer, token)

    assert {:ok, _} = CommonAPI.update(author, activity, %{status: "An edited native article"})
    original = Activity.get_create_by_object_ap_id_with_object(activity.object.data["id"])

    assert original.id == activity.id
    assert_receive {:render_with_user, _, "status_update.json", ^original, _}
  end

  test "authenticated discovery does not enable anonymous public subscriptions" do
    clear_config([:restrict_unauthenticated, :timelines, :federated], true)
    %{user: viewer, token: token} = oauth_access(["read"])

    assert {:error, :unauthorized} = Streamer.get_topic("public", nil, nil)
    assert {:ok, "public"} = Streamer.get_topic("public", viewer, token)
  end
end

# end of native_stream_delivery_test.exs
