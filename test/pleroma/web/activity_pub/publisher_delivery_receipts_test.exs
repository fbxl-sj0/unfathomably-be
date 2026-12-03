# Project: Unfathomably ActivityPub federation
# File: publisher_delivery_receipts_test.exs
# Purpose: Protect Delete recipients across failed and partial scheduling.
# Responsibilities: Receipt lifetime and durable inbox-job regression coverage.
# This file does not deliver requests or create production activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.PublisherDeliveryReceiptsTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Oban.Job
  alias Pleroma.Activity
  alias Pleroma.Delivery
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Publisher
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Federator.Publisher, as: FederatorPublisher

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:instance, :allow_relay], false)

    actor = insert(:user)
    first = remote_user("first.example")
    second = remote_user("second.example")

    object =
      insert(:note,
        user: actor,
        data: %{"type" => "Tombstone", "actor" => actor.ap_id, "to" => [@public], "cc" => []}
      )

    for user <- [first, second] do
      assert {:ok, _receipt} = Delivery.create(object.id, user.id)
    end

    activity = %Activity{
      actor: actor.ap_id,
      local: true,
      object: object,
      recipients: [@public],
      data: %{
        "id" => actor.ap_id <> "/deletes/" <> Ecto.UUID.generate(),
        "type" => "Delete",
        "actor" => actor.ap_id,
        "object" => object.data["id"],
        "to" => [@public],
        "cc" => []
      }
    }

    %{actor: actor, activity: activity, object: object, first: first, second: second}
  end

  test "failed scheduling preserves non-followers for a successful retry", context do
    with_mock FederatorPublisher, [:passthrough],
      enqueue_one: fn _module, _params, _options -> {:error, :test_queue_unavailable} end do
      assert {:error, {:delivery_enqueue_failed, _inbox, :test_queue_unavailable}} =
               Publisher.publish(context.actor, context.activity)

      assert_receipts(context)
      assert queued_inboxes(context.activity) == []
    end

    assert :ok = Publisher.publish(context.actor, context.activity)
    assert queued_inboxes(context.activity) == expected_inboxes(context)
    refute_receipts(context)
  end

  test "partial scheduling retains receipts and retry deduplicates the queued inbox", context do
    activity =
      %{context.activity | recipients: [@public, context.first.ap_id]}
      |> Map.update!(:data, &Map.put(&1, "to", [@public, context.first.ap_id]))

    with_mock FederatorPublisher, [:passthrough],
      enqueue_one: fn module, params, options ->
        if params[:inbox] == context.second.inbox do
          {:error, :test_queue_unavailable}
        else
          :meck.passthrough([module, params, options])
        end
      end do
      assert {:error, {:delivery_enqueue_failed, _inbox, :test_queue_unavailable}} =
               Publisher.publish(context.actor, activity)

      assert queued_inboxes(activity) == [context.first.inbox]
      assert_receipts(context)
    end

    assert :ok = Publisher.publish(context.actor, activity)
    assert queued_inboxes(activity) == expected_inboxes(context)
    refute_receipts(context)
  end

  test "successful scheduling clears receipts only after both jobs exist", context do
    assert :ok = Publisher.publish(context.actor, context.activity)
    assert queued_inboxes(context.activity) == expected_inboxes(context)
    refute_receipts(context)
  end

  test "a directly addressed Create recipient receives a later Delete", context do
    note =
      insert(:note,
        user: context.actor,
        data: %{"to" => [context.first.ap_id], "cc" => []}
      )

    create_activity =
      insert(:note_activity, user: context.actor, note: note)
      |> Map.update!(:data, &Map.merge(&1, %{"to" => [context.first.ap_id], "cc" => []}))

    assert :ok = Publisher.publish(context.actor, create_activity)
    assert queued_inboxes(create_activity) == [context.first.inbox]
    assert Delivery.get(note.id, context.first.id)

    delete_activity = %Activity{
      actor: context.actor.ap_id,
      local: true,
      object: note,
      recipients: [@public],
      data: %{
        "id" => context.actor.ap_id <> "/deletes/" <> Ecto.UUID.generate(),
        "type" => "Delete",
        "actor" => context.actor.ap_id,
        "object" => note.data["id"],
        "to" => [@public],
        "cc" => []
      }
    }

    assert :ok = Publisher.publish(context.actor, delete_activity)
    assert queued_inboxes(delete_activity) == [context.first.inbox]
    refute Delivery.get(note.id, context.first.id)
  end

  test "a reply Delete reaches the parent author and addressed peer", context do
    parent = insert(:note_activity, user: context.first, local: false)

    assert {:ok, reply} =
             CommonAPI.post(context.actor, %{
               status: "Reply addressed to a reader",
               in_reply_to_status_id: parent.id,
               to: [context.second.ap_id]
             })

    object = Object.normalize(reply, fetch: false)
    assert context.second.ap_id in object.data["to"]
    refute Delivery.get(object.id, context.first.id)
    refute Delivery.get(object.id, context.second.id)

    assert {:ok, delete} = CommonAPI.delete(reply.id, context.actor)
    assert :ok = Publisher.publish(context.actor, delete)
    assert queued_inboxes(delete) == expected_inboxes(context)
  end

  test "blind-recipient scheduling retains receipts until a successful retry", context do
    activity =
      %{context.activity | recipients: [@public, context.first.ap_id]}
      |> Map.update!(:data, &Map.put(&1, "bcc", [context.first.ap_id]))

    with_mock FederatorPublisher, [:passthrough],
      enqueue_one: fn _module, _params, _options -> {:error, :test_queue_unavailable} end do
      assert {:error, {:delivery_enqueue_failed, _inbox, :test_queue_unavailable}} =
               Publisher.publish(context.actor, activity)

      assert_receipts(context)
    end

    assert :ok = Publisher.publish(context.actor, activity)
    assert queued_inboxes(activity) == expected_inboxes(context)
    refute_receipts(context)
  end

  test "disabled federation does not consume delivery receipts", context do
    clear_config([:instance, :federating], false)

    assert :ok = Publisher.publish(context.actor, context.activity)
    assert queued_inboxes(context.activity) == []
    assert_receipts(context)
  end

  test "other activity types do not consume delivery receipts", context do
    activity =
      Map.update!(context.activity, :data, fn data ->
        data
        |> Map.put("type", "Update")
        |> Map.put("object", Map.put(context.object.data, "type", "Note"))
      end)

    assert :ok = Publisher.publish(context.actor, activity)
    assert_receipts(context)
  end

  test "an enqueue exception leaves delivery receipts available", context do
    with_mock FederatorPublisher, [:passthrough],
      enqueue_one: fn _module, _params, _options -> raise "test enqueue exception" end do
      assert_raise RuntimeError, "test enqueue exception", fn ->
        Publisher.publish(context.actor, context.activity)
      end

      assert_receipts(context)
    end
  end

  test "relay scheduling failure also preserves the original recipient set", context do
    clear_config([:instance, :allow_relay], true)
    relay = remote_user("relay.example")

    with_mocks [
      {Relay, [:passthrough], [following: fn -> [relay.ap_id] end]},
      {FederatorPublisher, [:passthrough],
       [
         enqueue_one: fn module, params, options ->
           if params[:inbox] == relay.inbox do
             {:error, :test_queue_unavailable}
           else
             :meck.passthrough([module, params, options])
           end
         end
       ]}
    ] do
      assert {:error, {:delivery_enqueue_failed, _inbox, :test_queue_unavailable}} =
               Publisher.publish(context.actor, context.activity)

      assert queued_inboxes(context.activity) == expected_inboxes(context)
      assert_receipts(context)
    end

    with_mock Relay, [:passthrough], following: fn -> [relay.ap_id] end do
      assert :ok = Publisher.publish(context.actor, context.activity)

      assert queued_inboxes(context.activity) ==
               Enum.sort(expected_inboxes(context) ++ [relay.inbox])

      refute_receipts(context)
    end
  end

  defp remote_user(host) do
    insert(:user,
      local: false,
      domain: host,
      inbox: "https://" <> host <> "/inbox",
      shared_inbox: nil
    )
  end

  defp assert_receipts(context) do
    for user <- [context.first, context.second] do
      assert Delivery.get(context.object.id, user.id)
    end
  end

  defp refute_receipts(context) do
    for user <- [context.first, context.second] do
      refute Delivery.get(context.object.id, user.id)
    end
  end

  defp expected_inboxes(context), do: Enum.sort([context.first.inbox, context.second.inbox])

  defp queued_inboxes(activity) do
    query =
      from(job in Job,
        where: job.worker == "Pleroma.Workers.PublisherWorker",
        where: fragment("?->'params'->>'id' = ?", job.args, ^activity.data["id"]),
        select: fragment("?->'params'->>'inbox'", job.args)
      )

    query
    |> Repo.all()
    |> Enum.sort()
  end
end

# end of publisher_delivery_receipts_test.exs
