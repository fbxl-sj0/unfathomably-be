# Unfathomably ActivityPub - publication_snapshot_delivery_test.exs
# Tests queued source snapshots through actual per-inbox job generation.
# Covers later edits and current privacy grants using private SQL fixtures;
# does not execute network deliveries or create production accounts/posts.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.PublicationSnapshotDeliveryTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  import Pleroma.Factory
  import Tesla.Mock

  setup do
    clear_config([:instance, :federating], true)
    mock(fn env -> apply(HttpRequestMock, :request, [env]) end)
    author = insert(:user)
    inbox = "https://snapshot.example/inbox"

    reader =
      insert(:user,
        local: false,
        ap_id: "https://snapshot.example/users/reader",
        inbox: inbox,
        shared_inbox: inbox
      )

    assert {:ok, _reader, author} = FollowingRelationship.update(reader, author, :follow_accept)
    assert {:ok, post} = CommonAPI.post(author, %{status: "Original snapshot content"})
    %{author: author, post: post, inbox: inbox}
  end

  test "a queued Create retains its original body after the object is edited", context do
    assert {:ok, job} = Federator.publish(context.post)
    snapshot = job.args["activity_data"]["object"]
    object = Object.normalize(context.post, fetch: false)
    replace_data(object, Map.put(object.data, "content", "Later object edit"))

    assert :ok = PublisherWorker.perform(job)
    wire = delivery(context.post.data["id"], context.inbox)
    assert wire["object"]["content"] == snapshot["content"]
    assert wire["object"]["published"] == snapshot["published"]
    refute wire["object"]["content"] == "Later object edit"
    assert Object.get_by_ap_id(object.data["id"]).data["content"] == "Later object edit"
  end

  test "a queued Update retains its envelope and object revision after a later edit", context do
    object = Object.normalize(context.post, fetch: false)

    revision =
      object.data
      |> Map.put("content", "Queued revision")
      |> Map.put("updated", "2026-01-02T03:04:05Z")

    assert {:ok, data, _meta} = Builder.update(context.author, revision)
    assert {:ok, update, _meta} = ActivityPub.persist(data, local: true)
    assert {:ok, job} = Federator.publish(update)
    replace_data(object, Map.put(object.data, "content", "Newer content"))

    assert :ok = PublisherWorker.perform(job)
    wire = delivery(update.data["id"], context.inbox)
    assert wire["object"]["content"] == "Queued revision"
    assert wire["object"]["updated"] == "2026-01-02T03:04:05Z"
    assert wire["published"] == job.args["activity_data"]["published"]
    assert wire["updated"] == job.args["activity_data"]["updated"]
  end

  test "a frozen public snapshot cannot restore withdrawn public access", context do
    assert {:ok, job} = Federator.publish(context.post)
    object = Object.normalize(context.post, fetch: false)
    private_data = object.data |> Map.put("to", [context.author.ap_id]) |> Map.put("cc", [])
    replace_data(object, private_data)

    assert {:cancel, _reason} = PublisherWorker.perform(job)
    assert inbox_jobs(context.post.data["id"], context.inbox) == []
  end

  defp replace_data(object, data) do
    assert {:ok, _object} = Object.update_and_set_cache(Object.change(object, %{data: data}))
  end

  defp delivery(id, inbox) do
    assert [job] = inbox_jobs(id, inbox)
    Jason.decode!(job.args["params"]["json"])
  end

  defp inbox_jobs(id, inbox) do
    all_enqueued(worker: PublisherWorker)
    |> Enum.filter(fn job ->
      params = job.args["params"] || %{}
      job.args["op"] == "publish_one" and params["id"] == id and params["inbox"] == inbox
    end)
  end
end

# end of publication_snapshot_delivery_test.exs
