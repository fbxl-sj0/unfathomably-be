# Unfathomably serialized audience publication
# File: publisher_public_audience_test.exs
# Purpose: Prevent late queued public payloads from bypassing access withdrawal.
# Responsibilities: Source revalidation, actor Updates and delivery preservation.
# This test uses an in-process publisher, never real inboxes or production data.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.PublisherPublicAudienceTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Workers.PublisherWorker

  @public "https://www.w3.org/ns/activitystreams#Public"

  defmodule PublisherProbe do
    def publish_one(params) do
      send(self(), {:publication, params})
      {:ok, %Tesla.Env{status: 202}}
    end
  end

  setup do
    clear_config([:instance, :federating], true)
    owner = insert(:user)
    activity = insert(:note_activity, user: owner)
    object = Object.normalize(activity, fetch: false)
    %{owner: owner, activity: activity, object: object}
  end

  test "late public Create jobs are stopped after source restriction", context do
    restrict(context.object, context.owner)
    assert {:cancel, :public_visibility_withdrawn} = perform(context.activity.data)
    refute_received {:publication, _}
  end

  test "the embedded object cannot smuggle an old public grant", context do
    restrict(context.object, context.owner)

    data =
      context.activity.data
      |> Map.merge(%{"to" => [context.owner.ap_id], "cc" => [], "object" => context.object.data})

    assert {:cancel, :public_visibility_withdrawn} = perform(data)
    refute_received {:publication, _}
  end

  test "late public status Updates are also stopped", context do
    restrict(context.object, context.owner)

    data = %{
      "id" => context.owner.ap_id <> "/updates/old",
      "type" => "Update",
      "actor" => context.owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => context.object.data
    }

    assert {:cancel, :public_visibility_withdrawn} = perform(data)
    refute_received {:publication, _}
  end

  test "legitimate restricted Create deliveries still reach their publisher", context do
    object = restrict(context.object, context.owner)

    data =
      context.activity.data
      |> Map.merge(%{"to" => [context.owner.ap_id], "cc" => [], "object" => object.data})

    assert {:ok, %Tesla.Env{status: 202}} = perform(data)
    assert_received {:publication, _}
  end

  test "unchanged public Creates are not dropped", context do
    assert {:ok, %Tesla.Env{status: 202}} = perform(context.activity.data)
    assert_received {:publication, _}
    assert Activity.get_by_id(context.activity.id).federated
  end

  test "active actor profile Updates retain their publication path", context do
    data = %{
      "id" => context.owner.ap_id <> "/updates/profile",
      "type" => "Update",
      "actor" => context.owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => %{"id" => context.owner.ap_id, "type" => "Person"}
    }

    assert {:ok, %Tesla.Env{status: 202}} = perform(data)
    assert_received {:publication, _}
  end

  test "a profile Update cannot use another actor's missing object exemption", context do
    other = insert(:user)

    data = %{
      "id" => context.owner.ap_id <> "/updates/foreign",
      "type" => "Update",
      "actor" => context.owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => %{"id" => other.ap_id, "type" => "Person"}
    }

    assert {:cancel, :object_not_found} = perform(data)
    refute_received {:publication, _}
  end

  test "missing status Update objects are terminal", context do
    data = %{
      "id" => context.owner.ap_id <> "/updates/missing",
      "type" => "Update",
      "actor" => context.owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => %{"id" => context.owner.ap_id <> "/objects/missing", "type" => "Note"}
    }

    assert {:cancel, :object_not_found} = perform(data)
    refute_received {:publication, _}
  end

  test "malformed Update object IDs cannot crash or reach the publisher", context do
    for object <- [nil, [], %{}, %{"id" => 12}] do
      data = %{
        "id" => context.owner.ap_id <> "/updates/bad",
        "type" => "Update",
        "actor" => context.owner.ap_id,
        "to" => [@public],
        "cc" => [],
        "object" => object
      }

      assert {:cancel, :object_not_found} = perform(data)
      refute_received {:publication, _}
    end
  end

  test "deleted status objects do not produce an outgoing Create", context do
    context.object
    |> Ecto.Changeset.change(data: %{"id" => context.object.data["id"], "type" => "Tombstone"})
    |> Repo.update!()

    assert {:cancel, :object_deleted} = perform(context.activity.data)
    refute_received {:publication, _}
  end

  test "Delete delivery is not mistaken for an audience widening", context do
    data = %{
      "id" => context.owner.ap_id <> "/deletes/object",
      "type" => "Delete",
      "actor" => context.owner.ap_id,
      "to" => [@public],
      "cc" => [],
      "object" => context.object.data["id"]
    }

    assert {:ok, %Tesla.Env{status: 202}} = perform(data)
    assert_received {:publication, _}
  end

  test "native and blind wire recipients cannot preserve an old public grant", context do
    restrict(context.object, context.owner)

    for recipients <- [
          %{"audience" => @public},
          %{"bto" => [@public]},
          %{"bcc" => [%{"id" => @public}]},
          %{"to" => [%{"href" => @public}]}
        ] do
      data =
        context.activity.data
        |> Map.merge(%{"to" => [context.owner.ap_id], "cc" => []})
        |> Map.merge(recipients)

      assert {:cancel, :public_visibility_withdrawn} = perform(data)
      refute_received {:publication, _}
    end
  end

  test "an embedded native audience cannot smuggle a public grant", context do
    object = restrict(context.object, context.owner)

    data =
      context.activity.data
      |> Map.merge(%{
        "to" => [context.owner.ap_id],
        "cc" => [],
        "object" => Map.put(object.data, "audience", %{"id" => @public})
      })

    assert {:cancel, :public_visibility_withdrawn} = perform(data)
    refute_received {:publication, _}
  end

  test "non-public group audiences and public URI text are not rejected", context do
    object = restrict(context.object, context.owner)

    data =
      context.activity.data
      |> Map.merge(%{
        "to" => [context.owner.ap_id],
        "cc" => [],
        "audience" => ["https://group.example/private"],
        "object" => Map.put(object.data, "content", "A link to " <> @public)
      })

    assert {:ok, %Tesla.Env{status: 202}} = perform(data)
    assert_received {:publication, _}
  end

  defp restrict(object, owner) do
    object
    |> Ecto.Changeset.change(data: Map.merge(object.data, %{"to" => [owner.ap_id], "cc" => []}))
    |> Repo.update!()
  end

  defp perform(data) do
    PublisherWorker.perform(%Oban.Job{
      args: %{
        "op" => "publish_one",
        "module" => Atom.to_string(PublisherProbe),
        "params" => %{"id" => data["id"], "json" => Jason.encode!(data)}
      }
    })
  end
end

# end of publisher_public_audience_test.exs
