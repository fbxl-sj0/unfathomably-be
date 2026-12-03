# Unfathomably BE
# ----------------
#
# File: peertube_video_update_test.exs
#
# Purpose:
#   Cover uploader-signed edits to channel-attributed PeerTube videos.
#
# Responsibilities:
#   - require the current public origin video to identify author and channel
#   - reject forged, private, and temporarily unavailable origin evidence
#
# This file intentionally does NOT apply an Update or publish a stream event.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.PeerTubeVideoUpdateTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ObjectValidator

  require Pleroma.Constants

  setup do
    clear_config([:instance, :federating], true)

    author =
      insert(:user,
        local: false,
        ap_id: "https://video.example/accounts/alice",
        follower_address: "https://video.example/accounts/alice/followers"
      )

    channel =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://video.example/video-channels/example",
        follower_address: "https://video.example/video-channels/example/followers"
      )

    id = "https://video.example/videos/watch/example"

    video =
      insert(:note,
        user: channel,
        data: %{
          "id" => id,
          "type" => "Video",
          "actor" => channel.ap_id,
          "attributedTo" => channel.ap_id,
          "url" => id,
          "tag" => [],
          "cc" => [],
          "attachment" => [
            %{
              "type" => "Video",
              "mediaType" => "video/mp4",
              "url" => "https://video.example/static/example.mp4"
            }
          ]
        }
      )

    incoming =
      video.data
      |> Map.delete("emoji")
      |> Map.put("actor", author.ap_id)
      |> Map.put("attributedTo", author.ap_id)
      |> Map.put("updated", DateTime.utc_now() |> DateTime.to_iso8601())

    canonical =
      video.data
      |> Map.delete("emoji")
      |> Map.delete("actor")
      |> Map.put("attributedTo", [
        %{"id" => author.ap_id, "type" => "Person"},
        %{"id" => channel.ap_id, "type" => "Group"}
      ])

    update = %{
      "id" => id <> "/updates/1",
      "type" => "Update",
      "actor" => author.ap_id,
      "object" => incoming,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }

    {:ok, id: id, author: author, channel: channel, canonical: canonical, update: update}
  end

  test "accepts the uploader when the current public origin credits the channel too", context do
    mock_origin(context.id, context.canonical)

    assert {:ok, _, _} = ObjectValidator.validate(context.update, local: false)
  end

  test "rejects an editor inserted only into the incoming Update", context do
    intruder =
      insert(:user,
        local: false,
        ap_id: "https://video.example/accounts/mallory",
        follower_address: "https://video.example/accounts/mallory/followers"
      )

    update =
      context.update
      |> Map.put("actor", intruder.ap_id)
      |> update_in(["object"], fn object ->
        object
        |> Map.put("actor", intruder.ap_id)
        |> Map.put("attributedTo", intruder.ap_id)
      end)

    mock_origin(context.id, context.canonical)

    assert {:error, %{errors: errors}} = ObjectValidator.validate(update, local: false)
    assert {:object, {"Can't be updated by this actor", []}} in errors
  end

  test "rejects an origin video that is no longer public", context do
    private_origin = Map.put(context.canonical, "to", [context.channel.ap_id])
    mock_origin(context.id, private_origin)

    assert {:error, %{errors: errors}} =
             ObjectValidator.validate(context.update, local: false)

    assert {:object, {"Can't be updated by this actor", []}} in errors
  end

  test "returns a transient origin failure for receiver retry", context do
    id = context.id

    Tesla.Mock.mock(fn
      %{method: :get, url: ^id} -> {:error, :recv_response_timeout}
    end)

    assert {:error, :recv_response_timeout} =
             ObjectValidator.validate(context.update, local: false)
  end

  defp mock_origin(id, object) do
    Tesla.Mock.mock(fn
      %{method: :get, url: ^id} ->
        %Tesla.Env{
          status: 200,
          url: id,
          headers: [{"content-type", "application/activity+json"}],
          body: Jason.encode!(object)
        }
    end)
  end
end

# end of peertube_video_update_test.exs
