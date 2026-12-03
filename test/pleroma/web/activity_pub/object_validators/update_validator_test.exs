# Unfathomably BE
# ----------------
#
# File: object_validators/update_validator_test.exs
#
# Purpose:
#   Exercise ownership checks for incoming ActivityPub Update activities.
#
# Responsibilities:
#   - accept updates from an actor present in stored and incoming ownership sets
#   - reject updates that add a new actor only in the incoming representation
#   - reject remote updates that claim locally owned objects
#
# This file intentionally does NOT exercise object persistence or Update side
# effects; those are covered by the ActivityPub pipeline tests.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidatorTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ObjectValidators.UpdateValidator

  import Pleroma.Factory

  require Pleroma.Constants

  test "accepts a PeerTube-style update from one member of a stable attributedTo list" do
    account = insert(:user, local: false)
    channel = insert(:user, local: false, actor_type: "Group")

    object =
      insert(:note,
        user: account,
        data: %{
          "actor" => channel.ap_id,
          "attributedTo" => [
            %{"id" => account.ap_id, "type" => "Person"},
            %{"id" => channel.ap_id, "type" => "Group"}
          ]
        }
      )

    update = update_data(object.data, account.ap_id)

    assert %{valid?: true} = UpdateValidator.cast_and_validate(update)
  end

  test "rejects an actor added only to the incoming ownership list" do
    stored_account = insert(:user, local: false)
    injected_account = insert(:user, local: false)

    object = insert(:note, user: stored_account)

    incoming_object =
      Map.put(object.data, "attributedTo", [stored_account.ap_id, injected_account.ap_id])

    update = update_data(incoming_object, injected_account.ap_id)

    assert %{valid?: false, errors: errors} = UpdateValidator.cast_and_validate(update)
    assert {:object, {"Can't be updated by this actor", []}} in errors
  end

  test "rejects a remote Update that references a locally owned object" do
    local_actor = insert(:user, local: true)
    remote_actor = insert(:user, local: false)
    object = insert(:note, user: local_actor)
    update = update_data(object.data, remote_actor.ap_id)

    assert %{valid?: false, errors: errors} = UpdateValidator.cast_and_validate(update)
    assert {:object, {"Can't be updated by this actor", []}} in errors
  end

  test "rejects a PeerTube Video Update when the signer is only attributed by the Update" do
    channel = insert(:user, local: false, actor_type: "Group")
    uploader = insert(:user, local: false)
    video = peer_tube_video(channel)

    incoming = Map.put(video.data, "attributedTo", [channel.ap_id, uploader.ap_id])
    update = update_data(incoming, uploader.ap_id)

    assert %{valid?: false, errors: errors} =
             UpdateValidator.cast_and_validate(update,
               canonical_video_object: video.data
             )

    assert {:object, {"Can't be updated by this actor", []}} in errors
  end

  test "accepts a PeerTube uploader only when the canonical Video confirms the relationship" do
    channel =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://peertube.example/video-channels/channel"
      )

    uploader = insert(:user, local: false, ap_id: "https://peertube.example/accounts/uploader")
    video = peer_tube_video(channel)

    canonical = Map.put(video.data, "attributedTo", [channel.ap_id, uploader.ap_id])
    update = update_data(canonical, uploader.ap_id)

    assert %{valid?: true} =
             UpdateValidator.cast_and_validate(update,
               canonical_video_object: canonical
             )
  end

  test "rejects updates that would resurrect a Tombstone" do
    actor = insert(:user, local: false)

    tombstone =
      insert(:note,
        user: actor,
        data: %{
          "type" => "Tombstone",
          "formerType" => "Video",
          "deleted" => "2025-01-27T09:06:05Z"
        }
      )

    incoming_object =
      tombstone.data
      |> Map.put("type", "Video")
      |> Map.put("actor", actor.ap_id)
      |> Map.put("attributedTo", actor.ap_id)

    update = update_data(incoming_object, actor.ap_id)

    assert %{valid?: false, errors: errors} = UpdateValidator.cast_and_validate(update)
    assert {:object, {"Deleted object can't be updated", []}} in errors
  end

  test "rejects an update that changes an existing quote target" do
    actor = insert(:user, local: false)
    object = insert(:note, user: actor, data: %{"quoteUrl" => "https://example.org/posts/first"})

    incoming_object = Map.put(object.data, "quoteUrl", "https://example.org/posts/second")
    update = update_data(incoming_object, actor.ap_id)

    assert %{valid?: false, errors: errors} = UpdateValidator.cast_and_validate(update)
    assert {:object, {"quoteUrl can't be changed", []}} in errors
  end

  test "allows an explicit withdrawal of an existing quote target" do
    actor = insert(:user, local: false)
    object = insert(:note, user: actor, data: %{"quoteUrl" => "https://example.org/posts/first"})

    incoming_object = Map.put(object.data, "quoteUrl", nil)
    update = update_data(incoming_object, actor.ap_id)

    assert %{valid?: true} = UpdateValidator.cast_and_validate(update)
  end

  test "allows a content edit that retains its quote target" do
    actor = insert(:user, local: false)
    object = insert(:note, user: actor, data: %{"quoteUrl" => "https://example.org/posts/first"})

    incoming_object = Map.put(object.data, "content", "Edited commentary")
    update = update_data(incoming_object, actor.ap_id)

    assert %{valid?: true} = UpdateValidator.cast_and_validate(update)
  end

  defp update_data(object, actor) do
    %{
      "id" => "#{object["id"]}/updates/1",
      "type" => "Update",
      "actor" => actor,
      "object" => object,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }
  end

  defp peer_tube_video(channel) do
    insert(:note,
      user: channel,
      data: %{
        "id" => URI.to_string(URI.merge(channel.ap_id, "/videos/#{Ecto.UUID.generate()}")),
        "type" => "Video",
        "actor" => channel.ap_id,
        "attributedTo" => channel.ap_id,
        "to" => [Pleroma.Constants.as_public()],
        "cc" => []
      }
    )
  end
end

# end of object_validators/update_validator_test.exs
