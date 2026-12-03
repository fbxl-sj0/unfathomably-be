# Unfathomably publication integration
# File: publication_integration_test.exs
# Purpose: exercise real durable inbox scheduling, retry deduplication and privacy.
# Uses private SQL fixtures; it does not send HTTP or create production activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.PublicationIntegrationTest do
  use Pleroma.DataCase

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Publisher
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.PublisherWorker

  import Mock
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:instance, :allow_relay], false)
    clear_config([:instance, :federation_publisher_modules], [Publisher])
    :ok
  end

  test "real fanout retains its source version and deduplicates a retry" do
    %{activity: activity, object: object, visible: visible, blind: blind} = fixture()
    assert {:ok, fanout} = Federator.publish(activity)
    edit(object, "first later edit")
    assert :ok = PublisherWorker.perform(fanout)
    first = deliveries(activity)
    assert length(first) == 2

    assert Enum.sort(Enum.map(first, & &1.args["params"]["inbox"])) ==
             Enum.sort([visible.shared_inbox, blind.inbox])

    for job <- first do
      json = job.args["params"]["json"]
      payload = Jason.decode!(json)
      assert payload["object"]["content"] == object.data["content"]
      assert payload["object"]["published"] == object.data["published"]
      refute Map.has_key?(payload, "bcc")
      refute Map.has_key?(payload["object"], "bcc")
      refute String.contains?(json, blind.ap_id)
    end

    edit(object, "second later edit")
    assert :ok = PublisherWorker.perform(fanout)
    second = deliveries(activity)
    assert Enum.sort(Enum.map(first, & &1.id)) == Enum.sort(Enum.map(second, & &1.id))

    assert Enum.map(first, & &1.args["params"]["json"]) ==
             Enum.map(second, & &1.args["params"]["json"])
  end

  test "actual stored inbox jobs refuse a subsequently withdrawn public grant" do
    %{activity: activity, object: object} = fixture()
    assert {:ok, fanout} = Federator.publish(activity)
    assert :ok = PublisherWorker.perform(fanout)
    jobs = deliveries(activity)
    assert length(jobs) == 2
    private = object.data |> Map.put("to", [activity.actor]) |> Map.put("cc", [])
    assert {:ok, _} = object |> Ecto.Changeset.change(data: private) |> Repo.update()

    with_mock Federator, [:passthrough],
      perform: fn :publish_one, _module, _params -> flunk("withdrawn delivery reached HTTP") end do
      for job <- jobs do
        assert {:cancel, :public_visibility_withdrawn} = PublisherWorker.perform(job)
      end
    end
  end

  defp fixture do
    actor = insert(:user)

    visible =
      insert(:user,
        local: false,
        domain: "peer.example",
        inbox: "https://peer.example/users/visible/inbox",
        shared_inbox: "https://peer.example/inbox"
      )

    blind =
      insert(:user,
        local: false,
        domain: "peer.example",
        inbox: "https://peer.example/users/blind/inbox",
        shared_inbox: "https://peer.example/inbox"
      )

    public = "https://www.w3.org/ns/activitystreams#Public"

    activity =
      insert(:note_activity,
        user: actor,
        data_attrs: %{"bcc" => [blind.ap_id], "cc" => [visible.ap_id], "to" => [public]},
        recipients: [public, visible.ap_id, blind.ap_id]
      )

    %{
      activity: activity,
      object: Object.normalize(activity, fetch: false),
      visible: visible,
      blind: blind
    }
  end

  defp edit(object, content) do
    assert {:ok, _} =
             object
             |> Ecto.Changeset.change(data: Map.put(object.data, "content", content))
             |> Repo.update()

    assert {:ok, _} = Cachex.clear(:object_cache)
  end

  defp deliveries(activity) do
    Oban.Job
    |> Repo.all()
    |> Enum.filter(fn job ->
      job.worker == "Pleroma.Workers.PublisherWorker" and job.args["op"] == "publish_one" and
        get_in(job.args, ["params", "id"]) == activity.data["id"]
    end)
    |> Enum.sort_by(& &1.id)
  end
end

# end of publication_integration_test.exs
