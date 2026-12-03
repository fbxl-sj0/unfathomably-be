# Unfathomably durable publication snapshots
# File: publish_snapshot_test.exs
# Purpose: preserve queued event versions without restoring withdrawn authority.
# Uses isolated SQL fixtures and mocked fanout, never production delivery.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.PublishSnapshotTest do
  use Pleroma.DataCase

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "delayed Create uses its queued content and publication timestamp" do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    assert {:ok, job} = Federator.publish(activity)
    assert job.args["activity_data"]["object"]["content"] == object.data["content"]

    changed =
      Map.merge(object.data, %{"content" => "later edit", "updated" => "2030-01-01T00:00:00Z"})

    assert {:ok, _} = object |> Ecto.Changeset.change(data: changed) |> Repo.update()
    assert {:ok, _} = Cachex.clear(:object_cache)

    with_mock Federator, [:passthrough],
      perform: fn :publish, restored, _opts ->
        {:ok, outgoing} = Transmogrifier.prepare_outgoing(restored.data)
        assert outgoing["object"]["content"] == object.data["content"]
        assert outgoing["object"]["published"] == object.data["published"]
        refute outgoing["object"]["updated"] == "2030-01-01T00:00:00Z"
        :ok
      end do
      assert :ok = PublisherWorker.perform(job)
    end
  end

  test "inline Create preparation does not resolve a replacement object" do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    data = Map.put(activity.data, "object", object.data)

    with_mock Object, [:passthrough],
      normalize: fn _object, _opts -> flunk("snapshot reloaded") end do
      assert {:ok, outgoing} = Transmogrifier.prepare_outgoing(data)
      assert outgoing["object"]["content"] == object.data["content"]
    end
  end

  test "a queued snapshot cannot publish an object whose public grant was withdrawn" do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    assert {:ok, job} = Federator.publish(activity)
    changed = object.data |> Map.put("to", [activity.actor]) |> Map.put("cc", [])
    assert {:ok, _} = object |> Ecto.Changeset.change(data: changed) |> Repo.update()
    assert {:ok, _} = Cachex.clear(:object_cache)
    assert {:cancel, :public_visibility_withdrawn} = PublisherWorker.perform(job)
  end

  test "a queued snapshot does not resurrect a removed object" do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    assert {:ok, job} = Federator.publish(activity)
    assert {:ok, _} = Repo.delete(object)
    assert {:ok, _} = Cachex.clear(:object_cache)
    assert {:cancel, :object_not_found} = PublisherWorker.perform(job)
  end

  test "a snapshot cannot substitute another activity identity" do
    activity = insert(:note_activity)
    assert {:ok, job} = Federator.publish(activity)

    args =
      update_in(job.args, ["activity_data", "id"], fn _ -> "https://foreign.example/other" end)

    assert {:cancel, :invalid_activity_data} = PublisherWorker.perform(%{job | args: args})
  end

  test "fanout refuses a remote signing actor without retrying downstream publishers" do
    remote = insert(:user, local: false)
    activity = insert(:note_activity)
    data = Map.put(activity.data, "actor", remote.ap_id)

    assert {:ok, activity} =
             activity
             |> Ecto.Changeset.change(actor: remote.ap_id, local: false, data: data)
             |> Repo.update()

    assert {:ok, job} = Federator.publish(activity)
    assert {:cancel, :remote_actor_cannot_publish} = PublisherWorker.perform(job)
  end

  test "blind addresses survive staging and are omitted only from the wire copy" do
    activity = insert(:note_activity)
    blind = "https://private.example/users/recipient"
    data = Map.put(activity.data, "bcc", [blind])
    assert {:ok, job} = Federator.publish(%{activity | data: data})
    assert job.args["activity_data"]["bcc"] == [blind]
    assert {:ok, outgoing} = Transmogrifier.prepare_outgoing(job.args["activity_data"])
    refute Map.has_key?(Pleroma.Web.ActivityPub.BlindRecipients.omit(outgoing), "bcc")
  end

  test "Update envelope data is kept when the stored activity changes later" do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)
    data = activity.data |> Map.put("type", "Update") |> Map.put("object", object.data)
    assert {:ok, stored} = activity |> Ecto.Changeset.change(data: data) |> Repo.update()
    assert {:ok, job} = Federator.publish(stored)
    changed = Map.put(data, "published", "2030-01-01T00:00:00Z")
    assert {:ok, _} = stored |> Ecto.Changeset.change(data: changed) |> Repo.update()
    assert job.args["activity_data"] == data

    with_mock Federator, [:passthrough],
      perform: fn :publish, restored, _opts ->
        assert restored.data == data
        :ok
      end do
      assert :ok = PublisherWorker.perform(job)
    end
  end
end

# end of publish_snapshot_test.exs
