# Project: Unfathomably ActivityPub federation
# File: publisher_interactor_updates_test.exs
# Purpose: Verify public edits reach remote actors who already know the object.
# Responsibilities: Check public Update fanout and the private-audience boundary.
# This file does not make network requests or create user-visible activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.PublisherInteractorUpdatesTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Oban.Job
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Publisher

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:instance, :allow_relay], false)
    :ok
  end

  test "public Updates reach remote actors who interacted without following" do
    author = insert(:user)
    reader = remote_user("reader.example")
    original = insert(:note_activity, user: author)
    object = Object.normalize(original, fetch: false)

    insert(:activity,
      user: reader,
      data: %{"type" => "Like", "object" => object.data["id"]}
    )

    update = update_activity(author, object, [@public])

    assert :ok = Publisher.publish(author, update)
    assert queued_inboxes(update) == [reader.inbox]
  end

  test "private Updates do not expand delivery to remote interactors" do
    author = insert(:user)
    reader = remote_user("reader.example")
    original = insert(:note_activity, user: author)
    object = Object.normalize(original, fetch: false)

    insert(:activity,
      user: reader,
      data: %{"type" => "Like", "object" => object.data["id"]}
    )

    update = update_activity(author, object, [author.follower_address])

    assert :ok = Publisher.publish(author, update)
    assert queued_inboxes(update) == []
  end

  defp remote_user(host) do
    insert(:user,
      local: false,
      domain: host,
      inbox: "https://" <> host <> "/inbox",
      shared_inbox: nil
    )
  end

  defp update_activity(author, object, recipients) do
    updated_object =
      object.data
      |> Map.put("content", "Edited post")
      |> Map.put("to", recipients)
      |> Map.put("cc", [])

    %Activity{
      actor: author.ap_id,
      local: true,
      object: object,
      recipients: recipients,
      data: %{
        "id" => author.ap_id <> "/updates/" <> Ecto.UUID.generate(),
        "type" => "Update",
        "actor" => author.ap_id,
        "object" => updated_object,
        "to" => recipients,
        "cc" => []
      }
    }
  end

  defp queued_inboxes(activity) do
    from(job in Job,
      where: job.worker == "Pleroma.Workers.PublisherWorker",
      where: fragment("?->'params'->>'id' = ?", job.args, ^activity.data["id"]),
      select: fragment("?->'params'->>'inbox'", job.args)
    )
    |> Repo.all()
    |> Enum.sort()
  end
end

# end of publisher_interactor_updates_test.exs
