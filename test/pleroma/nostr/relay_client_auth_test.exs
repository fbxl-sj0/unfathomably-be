# Unfathomably BE
# File: test/pleroma/nostr/relay_client_auth_test.exs
# Purpose: Qualify recipient-bound foreign relay authentication and replay.
# Responsibilities: Real signer eligibility, wire proofs and lifecycle limits.
# Does not contact external relays or create production messages/accounts.

defmodule Pleroma.Nostr.RelayClientAuthTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Ecto.Changeset
  alias Pleroma.Nostr, as: NostrBridge
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelayClientAuth
  alias Pleroma.Nostr.RelayConnection
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Nostr.Store
  alias Pleroma.Repo

  @relay "wss://private-auth.example.test/inbox"
  @other "wss://other-private.example.test"

  setup do
    clear_config([NostrBridge, :enabled], true)
    clear_config([NostrBridge, :bridge_secret], String.duplicate("client-auth-qa-secret-", 4))
    clear_config([NostrBridge, :external_relays], [@relay, @other])
    clear_config([NostrBridge, :relay_url], "wss://local.example.test/relay")
    reader = insert(:user, local: true, accepts_chat_messages: true)
    assert {:ok, entity} = Identity.local_actor(reader)
    filter = %{"kinds" => [1_059], "#p" => [entity.pubkey], "limit" => 10}
    {:ok, reader: reader, entity: entity, filter: filter}
  end

  @tag :original_private_auth_gap
  test "retains a challenge for a known private subscription", ctx do
    assert {:ok, state} = frame(state(ctx.filter), ["AUTH", "first-challenge"])
    assert state[:auth] && state.auth.challenge == "first-challenge"
    refute_receive {:send_private_auth, _, _}
  end

  @tag :original_private_auth_gap
  test "auth-required private reads produce bound proofs before any replay", ctx do
    assert {:ok, state} = frame(state(ctx.filter), ["AUTH", "recipient-challenge"])
    assert {:ok, state} = frame(state, ["CLOSED", "unfathomably-0", "auth-required: inbox"])
    assert_receive {:send_private_auth, event, "recipient-challenge"}
    assert {:ok, _verified} = Protocol.validate_event(event)
    assert event["kind"] == 22_242
    assert event["pubkey"] == ctx.entity.pubkey
    assert event["content"] == ""
    assert Protocol.tag_values(event, "relay") == [@relay]
    assert Protocol.tag_values(event, "challenge") == ["recipient-challenge"]
    refute Store.get(event["id"])
    refute_receive {:replay_private_subscription, _, _, _}

    assert {:ok, state} = frame(state, ["OK", event["id"], true, ""])
    assert_receive {:replay_private_subscription, "unfathomably-0", filters, challenge}

    assert {:reply, {:text, payload}, ^state} =
             RelayConnection.handle_info(
               {:replay_private_subscription, "unfathomably-0", filters, challenge},
               state
             )

    assert Jason.decode!(payload) == ["REQ", "unfathomably-0", ctx.filter]
  end

  @tag :original_private_auth_gap
  test "one-shot requests retain private filters for authentication", ctx do
    assert {:reply, _request, state} =
             RelayConnection.handle_cast(
               {:request, "private-request", [ctx.filter], self(), 5_000},
               state(nil)
             )

    Process.cancel_timer(state.requests["private-request"].timer)
    assert {:ok, state} = frame(state, ["AUTH", "one-shot"])
    assert {:ok, _state} = frame(state, ["CLOSED", "private-request", "auth-required: inbox"])
    assert_receive {:send_private_auth, _event, "one-shot"}
    refute_receive {:nostr_relay_eose, _, _, _}
  end

  test "a challenge arriving after CLOSED still authenticates", ctx do
    assert {:ok, state} =
             frame(state(ctx.filter), ["CLOSED", "unfathomably-0", "auth-required: inbox"])

    refute_receive {:send_private_auth, _, _}
    assert {:ok, _state} = frame(state, ["AUTH", "late-challenge"])
    assert_receive {:send_private_auth, _event, "late-challenge"}
  end

  test "repeated CLOSED frames retain the original waiter and do not sign again", ctx do
    assert {:ok, state} = frame(state(ctx.filter), ["AUTH", "repeated"])
    closed = ["CLOSED", "unfathomably-0", "auth-required: inbox"]
    assert {:ok, state} = frame(state, closed)
    assert_receive {:send_private_auth, _event, "repeated"}
    assert {:ok, ^state} = frame(state, closed)
    refute_receive {:send_private_auth, _, _}
  end

  test "public and mixed-kind filters never authenticate an actor", ctx do
    for filter <- [
          %{"kinds" => [1], "#p" => [ctx.entity.pubkey]},
          %{"kinds" => [1, 1_059], "#p" => [ctx.entity.pubkey]}
        ] do
      assert {:ok, state} = frame(state(filter), ["AUTH", "public"])
      assert {:ok, _state} = frame(state, ["CLOSED", "unfathomably-0", "auth-required: login"])
      refute_receive {:send_private_auth, _, _}
    end
  end

  test "unknown subscription IDs cannot select a local signer", ctx do
    assert {:ok, state} = frame(state(ctx.filter), ["AUTH", "unknown"])
    assert {:ok, _state} = frame(state, ["CLOSED", "unfathomably-999", "auth-required: login"])
    refute_receive {:send_private_auth, _, _}
  end

  test "ordinary policy refusals stay terminal", ctx do
    assert {:reply, _, state} =
             RelayConnection.handle_cast(
               {:request, "refused", [ctx.filter], self(), 5_000},
               state(nil)
             )

    Process.cancel_timer(state.requests["refused"].timer)
    assert {:ok, state} = frame(state, ["AUTH", "policy"])
    assert {:ok, _state} = frame(state, ["CLOSED", "refused", "restricted: blocked"])
    assert_receive {:nostr_relay_eose, @relay, "refused", {:closed, "restricted: blocked"}}
    refute_receive {:send_private_auth, _, _}
  end

  test "unknown, remote, disabled and deactivated recipients cannot authenticate", ctx do
    unknown = String.duplicate("a", 64)
    remote = insert(:user, local: false)
    Repo.insert!(%Entity{kind: "mirror_profile", pubkey: unknown, user_id: remote.id})
    assert {:error, _} = requested(%{ctx.filter | "#p" => [unknown]})
    Repo.update!(Changeset.change(ctx.reader, accepts_chat_messages: false))
    assert {:error, _} = requested(ctx.filter)
    Repo.update!(Changeset.change(ctx.reader, accepts_chat_messages: true, is_active: false))
    assert {:error, _} = requested(ctx.filter)
  end

  test "changed bridge keys cannot sign as a stored recipient", ctx do
    clear_config([NostrBridge, :bridge_secret], String.duplicate("changed-secret-", 4))
    assert {:error, :private_auth_signer_unavailable} = requested(ctx.filter)
  end

  test "relay authority must be approved and contain no credential/query fragment", ctx do
    for relay <- [
          "wss://unapproved.example.test",
          @relay <> "?token=secret",
          @relay <> "#fragment",
          "wss://user:password@private-auth.example.test/inbox"
        ] do
      assert {:error, _reason} = requested(ctx.filter, relay)
    end
  end

  test "multiple recipients authenticate on one connection before replay", ctx do
    reader = insert(:user, local: true, accepts_chat_messages: true)
    assert {:ok, second} = Identity.local_actor(reader)
    filter = %{ctx.filter | "#p" => [ctx.entity.pubkey, second.pubkey]}
    assert {:ok, auth, [first, last]} = requested(filter)
    assert {:ok, auth, [], []} = RelayClientAuth.acknowledge(auth, first["id"], true)

    assert {:ok, auth, [{"test", _waiter}], []} =
             RelayClientAuth.acknowledge(auth, last["id"], true)

    assert MapSet.size(auth.accepted) == 2
  end

  test "accepted recipients can serve a new private subscription without another signature",
       ctx do
    assert {:ok, auth, [event]} = requested(ctx.filter)
    assert {:ok, auth, _, []} = RelayClientAuth.acknowledge(auth, event["id"], true)
    assert {:ready, auth, _waiter} = RelayClientAuth.request(auth, @relay, "second", [ctx.filter])
    assert MapSet.member?(auth.replayed, "second")
    assert {:error, _} = RelayClientAuth.request(auth, @relay, "second", [ctx.filter])
  end

  test "a rejected proof is terminal and cannot loop within a challenge", ctx do
    assert {:ok, auth, [event]} = requested(ctx.filter)

    assert {:ok, auth, [], [{"test", _waiter}]} =
             RelayClientAuth.acknowledge(auth, event["id"], false)

    assert {:error, _} = RelayClientAuth.request(auth, @relay, "test", [ctx.filter])
  end

  test "old and unrelated acknowledgements do not authenticate", ctx do
    assert {:ok, auth, [event]} = requested(ctx.filter)
    assert :unknown = RelayClientAuth.acknowledge(auth, String.duplicate("0", 64), true)
    assert {:ok, auth} = RelayClientAuth.challenge(auth, "replacement")
    assert :unknown = RelayClientAuth.acknowledge(auth, event["id"], true)
    assert {:ok, _auth, [new_event]} = RelayClientAuth.prepare(auth, @relay)
    assert Protocol.tag_values(new_event, "challenge") == ["replacement"]
  end

  test "stale queued proofs and replay frames are not sent", ctx do
    assert {:ok, auth, [event]} = requested(ctx.filter)
    state = Map.put(state(ctx.filter), :auth, auth)
    assert {:ok, auth} = RelayClientAuth.challenge(auth, "replacement")
    state = Map.put(state, :auth, auth)

    assert {:ok, ^state} =
             RelayConnection.handle_info({:send_private_auth, event, "challenge"}, state)

    assert {:ok, ^state} =
             RelayConnection.handle_info(
               {:replay_private_subscription, "unfathomably-0", [ctx.filter], "challenge"},
               state
             )
  end

  test "recipient suspension prevents queued proofs and authenticated replay", ctx do
    assert {:ok, auth, [event]} = requested(ctx.filter)
    state = Map.put(state(ctx.filter), :auth, auth)
    Repo.update!(Changeset.change(ctx.reader, is_active: false))

    assert {:ok, ^state} =
             RelayConnection.handle_info({:send_private_auth, event, "challenge"}, state)

    assert {:ok, auth, _, []} = RelayClientAuth.acknowledge(auth, event["id"], true)
    state = Map.put(state, :auth, auth)

    assert {:ok, ^state} =
             RelayConnection.handle_info(
               {:replay_private_subscription, "unfathomably-0", [ctx.filter], "challenge"},
               state
             )
  end

  test "changed subscriptions cancel authentication replay", ctx do
    assert {:ok, auth, [event]} = requested(ctx.filter)
    assert {:ok, auth, _, []} = RelayClientAuth.acknowledge(auth, event["id"], true)
    state = Map.put(state(ctx.filter), :auth, auth)
    assert {:ok, state} = RelayConnection.handle_cast({:refresh, []}, state)

    assert {:ok, ^state} =
             RelayConnection.handle_info(
               {:replay_private_subscription, "unfathomably-0", [ctx.filter], "challenge"},
               state
             )
  end

  test "closed one-shot requests forget auth waiters and replay markers", ctx do
    assert {:reply, _, state} =
             RelayConnection.handle_cast(
               {:request, "test", [ctx.filter], self(), 5_000},
               state(nil)
             )

    assert {:ok, auth, [_event]} = requested(ctx.filter)
    state = Map.put(state, :auth, auth)
    assert {:ok, state} = RelayConnection.handle_info({:drop_request, "test"}, state)
    assert state.auth.waiting == %{}
  end

  test "removed live subscriptions cannot send an already queued proof", ctx do
    assert {:ok, auth} = RelayClientAuth.challenge(RelayClientAuth.new(), "challenge")

    assert {:ok, auth, [event]} =
             RelayClientAuth.request(auth, @relay, "unfathomably-0", [ctx.filter])

    state = Map.put(state(ctx.filter), :auth, auth)
    assert {:ok, state} = RelayConnection.handle_cast({:refresh, []}, state)

    assert {:ok, ^state} =
             RelayConnection.handle_info({:send_private_auth, event, "challenge"}, state)

    assert state.auth.pending == %{}
  end

  test "a cancelled unsent proof does not strand a later legitimate request", ctx do
    assert {:ok, auth, [_event]} = requested(ctx.filter)
    auth = RelayClientAuth.drop(auth, "test")

    assert {:ok, _auth, [_event]} =
             RelayClientAuth.request(auth, @relay, "replacement", [ctx.filter])
  end

  test "authentication deadlines fail a request without endless waiting", ctx do
    assert {:reply, _, state} =
             RelayConnection.handle_cast(
               {:request, "test", [ctx.filter], self(), 5_000},
               state(nil)
             )

    Process.cancel_timer(state.requests["test"].timer)
    assert {:ok, auth, [_event]} = requested(ctx.filter)
    token = auth.waiting["test"].token
    state = Map.put(state, :auth, auth)

    assert {:ok, state} =
             RelayConnection.handle_info({:private_auth_timeout, "test", token}, state)

    assert state.auth.waiting == %{}
    assert_receive {:nostr_relay_eose, @relay, "test", {:closed, reason}}
    assert reason == "auth-required: authentication timed out"
  end

  test "invalid and excessive challenges are bounded" do
    for challenge <- ["", String.duplicate("c", 1_025), <<255>>] do
      assert {:error, :invalid_challenge} =
               RelayClientAuth.challenge(RelayClientAuth.new(), challenge)
    end

    auth =
      Enum.reduce(1..8, RelayClientAuth.new(), fn index, auth ->
        assert {:ok, next} = RelayClientAuth.challenge(auth, "challenge-#{index}")
        next
      end)

    assert {:error, :challenge_rate_limited} = RelayClientAuth.challenge(auth, "ninth")
    assert {:ok, ^auth} = RelayClientAuth.challenge(auth, "challenge-8")
  end

  test "too many pending private subscriptions are refused", ctx do
    auth =
      Enum.reduce(1..64, RelayClientAuth.new(), fn index, auth ->
        assert {:ok, next, []} =
                 RelayClientAuth.request(auth, @relay, "pending-#{index}", [ctx.filter])

        next
      end)

    assert {:error, _} = RelayClientAuth.request(auth, @relay, "overflow", [ctx.filter])
  end

  test "connection invalidation cannot bypass the challenge rate limit", ctx do
    state =
      Enum.reduce(1..8, state(ctx.filter), fn index, state ->
        assert {:ok, next} = frame(state, ["AUTH", "challenge-#{index}"])
        next
      end)

    assert {:ok, state} = frame(state, ["AUTH", "ninth"])
    assert state.auth.challenge == nil
    assert state.auth.challenge_count == 8
    assert {:ok, state} = frame(state, ["AUTH", "tenth"])
    assert state.auth.challenge_count == 8
  end

  test "authenticated REQ and inbox EVENT traverse a real loopback WebSocket", ctx do
    dispatch =
      :cowboy_router.compile([{:_, [{"/relay", __MODULE__.WireRelay, %{owner: self()}}]}])

    server = :unfathomably_private_auth_wire_qa

    assert {:ok, _server} =
             :cowboy.start_clear(server, [{:ip, {127, 0, 0, 1}}, {:port, 0}], %{
               env: %{dispatch: dispatch}
             })

    on_exit(fn -> :cowboy.stop_listener(server) end)
    relay = "ws://127.0.0.1:#{:ranch.get_port(server)}/relay"
    clear_config([NostrBridge, :external_relays], [relay])

    with_mock RelayManager, [:passthrough], refresh_connection: fn _relay -> :ok end do
      assert {:ok, client} =
               WebSockex.start_link(relay, RelayConnection, %{state(nil) | relay_url: relay},
                 async: true
               )

      Process.unlink(client)
      on_exit(fn -> if Process.alive?(client), do: Process.exit(client, :shutdown) end)
      assert :ok = Ecto.Adapters.SQL.Sandbox.allow(Repo, self(), client)
      assert_receive {:wire_connected, socket}, 2_000
      WebSockex.cast(client, {:request, "wire-private", [ctx.filter], self(), 8_000})
      assert_receive {:wire_received, ["REQ", "wire-private", filter]}, 2_000
      assert filter == ctx.filter
      send(socket, {:wire_send, ["AUTH", "wire-challenge"]})
      refute_receive {:wire_received, ["AUTH", _]}, 100
      send(socket, {:wire_send, ["CLOSED", "wire-private", "auth-required: inbox"]})
      assert_receive {:wire_received, ["AUTH", event]}, 2_000
      assert {:ok, _verified} = Protocol.validate_event(event)
      assert event["pubkey"] == ctx.entity.pubkey
      assert Protocol.tag_values(event, "relay") == [relay]
      assert Protocol.tag_values(event, "challenge") == ["wire-challenge"]
      refute_receive {:wire_received, ["REQ", _, _]}, 100
      send(socket, {:wire_send, ["OK", event["id"], true, ""]})
      assert_receive {:wire_received, ["REQ", "wire-private", ^filter]}, 2_000
      send(socket, {:wire_send, ["EVENT", "wire-private", %{"id" => "inbox-envelope"}]})

      assert_receive {:nostr_relay_event, ^relay, "wire-private", %{"id" => "inbox-envelope"}},
                     2_000

      send(socket, {:wire_send, ["EOSE", "wire-private"]})
      assert_receive {:nostr_relay_eose, ^relay, "wire-private", :complete}, 2_000
      assert_receive {:wire_received, ["CLOSE", "wire-private"]}, 2_000
    end
  end

  defp requested(filter, relay \\ @relay) do
    assert {:ok, auth} = RelayClientAuth.challenge(RelayClientAuth.new(), "challenge")
    RelayClientAuth.request(auth, relay, "test", [filter])
  end

  defp frame(state, message),
    do: RelayConnection.handle_frame({:text, Jason.encode!(message)}, state)

  defp state(filter) do
    %{
      relay_url: @relay,
      keepalive_timer: nil,
      subscription_count: if(filter, do: 1, else: 0),
      subscription_filters: if(filter, do: [filter], else: nil),
      requests: %{}
    }
  end
end

defmodule Pleroma.Nostr.RelayClientAuthTest.WireRelay do
  @moduledoc false

  def init(request, state), do: {:cowboy_websocket, request, state}

  def websocket_init(state) do
    send(state.owner, {:wire_connected, self()})
    {:ok, state}
  end

  def websocket_handle({:text, payload}, state) do
    send(state.owner, {:wire_received, Jason.decode!(payload)})
    {:ok, state}
  end

  def websocket_handle(_frame, state), do: {:ok, state}

  def websocket_info({:wire_send, message}, state),
    do: {:reply, {:text, Jason.encode!(message)}, state}
end

# end of test/pleroma/nostr/relay_client_auth_test.exs
