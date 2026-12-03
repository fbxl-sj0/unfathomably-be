# Project: Unfathomably ActivityPub relay
# File: relay_delivery_contract_test.exs
# Purpose: Prove relay-client handshakes at the outbound HTTP boundary.
# Responsibilities: Message identity, destination, acceptance, replay and cleanup.
# This file does not host an open relay hub or deliver requests to public peers.

defmodule Pleroma.Web.ActivityPub.RelayDeliveryContractTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory
  import Tesla.Mock

  alias Oban.Job
  alias Pleroma.Activity
  alias Pleroma.Web.ActivityPub.IncomingActivity
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Workers.PublisherWorker

  @publisher "Pleroma.Workers.PublisherWorker"
  @pending ~w(available scheduled retryable)

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:instance, :allow_relay], false)
    clear_config([:instance, :federation_publisher_modules], [Pleroma.Web.ActivityPub.Publisher])

    relay = Relay.get_actor()
    peer = remote_peer()
    owner = self()

    mock(fn
      %{method: :post, url: url, body: body, headers: headers} ->
        assert url == peer.inbox

        send(
          owner,
          {:relay_delivery,
           %{method: :post, url: url, body: Jason.decode!(body), headers: headers}}
        )

        %Tesla.Env{status: 202, body: ""}

      request ->
        flunk("Unexpected relay HTTP request: #{inspect({request.method, request.url})}")
    end)

    %{relay: relay, peer: peer}
  end

  test "outbound Follow reaches the advertised inbox and its matching Accept establishes the subscription",
       context do
    assert {:ok, %Activity{} = follow} = Relay.follow(context.peer.ap_id)
    assert_subscription(context.peer, false)
    assert drain(follow) > 0
    delivery = assert_delivery(follow, context.relay, context.peer)

    assert delivery.body["type"] == "Follow"
    assert Utils.get_ap_id(delivery.body["object"]) == context.peer.ap_id

    accept = response(context.peer, context.relay, follow, "Accept")
    assert {:ok, %Activity{}} = IncomingActivity.handle(accept)
    assert_subscription(context.peer, true)

    assert_replayed(IncomingActivity.handle(accept))
    assert_subscription(context.peer, true)
    refute_receive {:relay_delivery, _}
  end

  test "an unrelated actor cannot accept the relay's Follow", context do
    assert {:ok, %Activity{} = follow} = Relay.follow(context.peer.ap_id)
    assert drain(follow) > 0
    assert_delivery(follow, context.relay, context.peer)

    other = remote_peer()

    assert {:error, _reason} =
             IncomingActivity.handle(response(other, context.relay, follow, "Accept"))

    assert_subscription(context.peer, false)
    refute_receive {:relay_delivery, _}
  end

  test "a peer Reject does not leave an accepted or pending subscription", context do
    assert {:ok, %Activity{} = follow} = Relay.follow(context.peer.ap_id)
    assert drain(follow) > 0
    assert_delivery(follow, context.relay, context.peer)

    assert {:ok, %Activity{}} =
             IncomingActivity.handle(response(context.peer, context.relay, follow, "Reject"))

    assert_unsubscribed(context.peer)
    refute_receive {:relay_delivery, _}
  end

  test "a remote actor Follow emits exactly one matching Accept even after replay", context do
    refute context.relay.is_locked

    follow = %{
      "id" => context.peer.ap_id <> "/follows/" <> Ecto.UUID.generate(),
      "type" => "Follow",
      "actor" => context.peer.ap_id,
      "object" => context.relay.ap_id,
      "to" => [context.relay.ap_id],
      "cc" => []
    }

    assert {:ok, %Activity{}} = IncomingActivity.handle(follow)
    accept = matching_accept(context.relay, follow["id"])
    assert drain(accept) > 0
    delivery = assert_delivery(accept, context.relay, context.peer)

    assert delivery.body["type"] == "Accept"
    assert delivery.body["object"]["id"] == follow["id"]
    assert delivery.body["object"]["type"] == "Follow"
    assert Utils.get_ap_id(delivery.body["object"]["actor"]) == context.peer.ap_id
    assert Utils.get_ap_id(delivery.body["object"]["object"]) == context.relay.ap_id

    assert_replayed(IncomingActivity.handle(follow))
    assert matching_accept(context.relay, follow["id"]).id == accept.id
    drain(accept)
    refute_receive {:relay_delivery, _}
  end

  test "unfollow delivers an Undo for the original Follow and removes the subscription",
       context do
    assert {:ok, %Activity{} = follow} = Relay.follow(context.peer.ap_id)
    assert drain(follow) > 0
    assert_delivery(follow, context.relay, context.peer)

    assert {:ok, %Activity{}} =
             IncomingActivity.handle(response(context.peer, context.relay, follow, "Accept"))

    assert_subscription(context.peer, true)
    assert {:ok, %Activity{} = undo} = Relay.unfollow(context.peer.ap_id)
    assert drain(undo) > 0
    delivery = assert_delivery(undo, context.relay, context.peer)

    assert delivery.body["type"] == "Undo"
    assert Utils.get_ap_id(delivery.body["object"]) == follow.data["id"]
    assert_unsubscribed(context.peer)
    refute_receive {:relay_delivery, _}
  end

  # Inline actor IDs and URI references identify the same remote account. The
  # native serializer retains a URI inside the embedded Follow response.
  test "embedded remote actor IDs retain the native matching Accept wire reference", context do
    follow = %{
      "id" => context.peer.ap_id <> "/embedded-follows/" <> Ecto.UUID.generate(),
      "type" => "Follow",
      "actor" => %{"id" => context.peer.ap_id, "type" => "Application"},
      "object" => context.relay.ap_id,
      "to" => [context.relay.ap_id],
      "cc" => []
    }

    assert {:ok, %Activity{}} = IncomingActivity.handle(follow)
    accept = matching_accept(context.relay, follow["id"])
    assert drain(accept) > 0
    delivery = assert_delivery(accept, context.relay, context.peer)

    assert delivery.body["type"] == "Accept"
    assert delivery.body["object"]["id"] == follow["id"]
    assert delivery.body["object"]["type"] == "Follow"
    assert delivery.body["object"]["actor"] == context.peer.ap_id
    assert delivery.body["object"]["object"] == context.relay.ap_id
  end

  defp remote_peer do
    id = Ecto.UUID.generate()

    insert(:user,
      local: false,
      actor_type: "Application",
      nickname: "relay-#{id}@relay-contract.example",
      ap_id: "https://relay-contract.example/actors/" <> id,
      inbox: "https://8.8.8.8/native-relay/" <> id <> "/inbox",
      shared_inbox: nil
    )
  end

  defp response(peer, relay, follow, type) do
    %{
      "id" => peer.ap_id <> "/responses/" <> Ecto.UUID.generate(),
      "type" => type,
      "actor" => peer.ap_id,
      "object" => follow.data["id"],
      "to" => [relay.ap_id],
      "cc" => []
    }
  end

  defp assert_subscription(peer, accepted) do
    assert {:ok, entries} = Relay.list()
    assert [entry] = Enum.filter(entries, &(&1.actor == peer.ap_id))
    assert entry.followed_back == accepted
  end

  defp assert_unsubscribed(peer) do
    assert {:ok, entries} = Relay.list()
    refute Enum.any?(entries, &(&1.actor == peer.ap_id))
  end

  defp matching_accept(relay, follow_id) do
    candidates =
      Repo.all(
        from(activity in Activity,
          where: activity.actor == ^relay.ap_id,
          where: fragment("?->>'type' = 'Accept'", activity.data)
        )
      )

    assert [accept] = Enum.filter(candidates, &(Utils.get_ap_id(&1.data["object"]) == follow_id))
    accept
  end

  # Execute real persisted jobs, then apply only their engine acknowledgement.
  # No scheduler or worker is mocked; unrelated QA jobs are never drained.
  defp drain(activity) do
    fanout =
      Repo.all(
        from(job in Job,
          where: job.worker == @publisher and job.state in @pending,
          where: fragment("?->>'op' = 'publish'", job.args),
          where: fragment("?->>'activity_id' = ?", job.args, ^activity.id),
          order_by: job.id
        )
      )

    Enum.each(fanout, &perform/1)

    deliveries =
      Repo.all(
        from(job in Job,
          where: job.worker == @publisher and job.state in @pending,
          where: fragment("?->>'op' = 'publish_one'", job.args),
          where: fragment("?->'params'->>'id' = ?", job.args, ^activity.data["id"]),
          order_by: job.id
        )
      )

    Enum.each(deliveries, &perform/1)
    length(deliveries)
  end

  defp perform(job) do
    case job.args["op"] do
      "publish" ->
        assert :ok = PublisherWorker.perform(job)

      "publish_one" ->
        assert {:ok, %Tesla.Env{status: status}} = PublisherWorker.perform(job)
        assert status in 200..299
    end

    job
    |> Ecto.Changeset.change(state: "completed", completed_at: DateTime.utc_now())
    |> Repo.update!()
  end

  defp assert_delivery(activity, actor, peer) do
    assert_receive {:relay_delivery, delivery}
    assert delivery.method == :post
    assert delivery.url == peer.inbox
    assert delivery.body["id"] == activity.data["id"]
    assert Utils.get_ap_id(delivery.body["actor"]) == actor.ap_id

    signatures =
      for {name, value} <- delivery.headers,
          String.downcase(name) in ["signature", "signature-input", "authorization"],
          do: value

    assert Enum.join(signatures, " ") =~ actor.ap_id
    refute_receive {:relay_delivery, _}
    delivery
  end

  defp assert_replayed(result) do
    assert match?({:ok, %Activity{}}, result) or result == {:error, :already_present}
  end
end

# end of relay_delivery_contract_test.exs
