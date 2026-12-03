# Project: Unfathomably ActivityPub processing
# File: peertube_video_update_side_effects_test.exs
# Purpose: Keep counter-only remote video Updates from resurfacing timeline posts.
# Responsibilities: Verify video Update authorization and visible-edit side effects.

defmodule Pleroma.Web.ActivityPub.PeerTubeVideoUpdateSideEffectsTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.SideEffects

  import Mock
  import Pleroma.Factory
  require Pleroma.Constants

  setup do
    channel =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://video.example/video-channels/federated",
        follower_address: "https://video.example/video-channels/federated/followers"
      )

    id = "https://video.example/videos/federated"
    published = DateTime.utc_now() |> DateTime.add(-120, :second) |> DateTime.to_iso8601()

    video_data = %{
      "id" => id,
      "type" => "Video",
      "actor" => channel.ap_id,
      "attributedTo" => channel.ap_id,
      "published" => published,
      "updated" => published,
      "context" => "https://video.example/videos/context/federated",
      "name" => "Federated video",
      "content" => "Original description",
      "url" => id,
      "tag" => [],
      "attachment" => [],
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }

    video = insert(:note, user: channel, data: video_data)
    _create_activity = insert(:note_activity, user: channel, note: video, local: false)

    %{channel: channel, video: video}
  end

  test "preserves the edit timestamp for a timestamp-only video Update without streaming it", %{
    channel: channel,
    video: video
  } do
    updated_video = Map.put(video.data, "updated", DateTime.utc_now() |> DateTime.to_iso8601())
    update = persist_update(channel, updated_video)

    with_mocks([
      {ActivityPub, [], [notify_and_stream: fn _activity -> :ok end]}
    ]) do
      assert {:ok, _, _} = SideEffects.handle(update, local: false, object_data: updated_video)
      refute called(ActivityPub.notify_and_stream(:_))
    end

    assert %Object{data: %{"updated" => timestamp}} = Object.get_by_ap_id(video.data["id"])
    assert timestamp == video.data["updated"]
    refute Map.has_key?(Object.get_by_ap_id(video.data["id"]).data, "formerRepresentations")
  end

  test "streams a remote video Update when its title changes", %{channel: channel, video: video} do
    updated_video =
      video.data
      |> Map.put("name", "Updated video title")
      |> Map.put("updated", DateTime.utc_now() |> DateTime.to_iso8601())

    update = persist_update(channel, updated_video)

    with_mocks([
      {ActivityPub, [], [notify_and_stream: fn _activity -> :ok end]}
    ]) do
      assert {:ok, _, _} = SideEffects.handle(update, local: false, object_data: updated_video)
      assert called(ActivityPub.notify_and_stream(:_))
    end
  end

  test "rejects a remote video Update from an actor that does not own it", %{video: video} do
    attacker = insert(:user, local: false)

    forged_video =
      video.data
      |> Map.put("name", "Attacker-controlled video")
      |> Map.put("updated", DateTime.utc_now() |> DateTime.to_iso8601())

    {:ok, forged_update, []} = Builder.update(attacker, forged_video)

    assert {:error, _changeset} = ObjectValidator.validate(forged_update, [])
  end

  defp persist_update(channel, video_data) do
    {:ok, activity_data, []} = Builder.update(channel, video_data)
    {:ok, activity, _meta} = ActivityPub.persist(activity_data, local: false)
    activity
  end
end

# end of peertube_video_update_side_effects_test.exs
