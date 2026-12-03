# Unfathomably BE
# File: test/pleroma/nostr/relay_privacy_test.exs
# Purpose: Exercise signed relay authentication and recipient/group read privacy.
# Responsibilities: History, COUNT, live/cluster delivery and ephemeral envelopes.
# Does not connect to external relays, publish production posts or decrypt live wraps.

defmodule Pleroma.Nostr.RelayPrivacyTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.GroupMembership
  alias Pleroma.Nostr, as: NostrBridge
  alias Pleroma.Nostr.Community
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.PrivateMessages
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelayAuth
  alias Pleroma.Nostr.RelayHub
  alias Pleroma.Nostr.RelaySocket
  alias Pleroma.Nostr.RelayVisibility
  alias Pleroma.Nostr.Semantics
  alias Pleroma.Nostr.Store
  alias Pleroma.Repo

  @key String.duplicate("1", 64)
  @other_key String.duplicate("2", 64)
  @sender_key String.duplicate("3", 64)
  @recipient Nostr.Crypto.pubkey(@key)
  @other_recipient Nostr.Crypto.pubkey(@other_key)
  @realm "wss://private.example.test/nostr"

  setup do
    Enum.each(RelayHub.child_specs(), fn child_spec ->
      case start_supervised(child_spec) do
        {:ok, _pid} -> :ok
        {:error, {:already_started, _pid}} -> :ok
        {:error, {{:already_started, _pid}, _child}} -> :ok
      end
    end)

    {:ok, state} = RelaySocket.init(%{})
    challenge = Map.get(state, :auth_challenge, RelayAuth.challenge())

    if Map.has_key?(state, :auth_challenge) do
      assert_receive {:nostr_auth_challenge, ^challenge}
    end

    {:ok, state: state, challenge: challenge}
  end

  @tag :original_privacy_gap
  test "anonymous stored reads contain public posts but not recipient ciphertext" do
    public = signed(1, [], "public")
    private = signed(1_059, [["p", @recipient]], "ciphertext")
    assert {:ok, _, _} = Store.put(public)
    assert {:ok, _, _} = Store.put(private)
    assert Enum.map(Store.query([%{}]), & &1.id) == [public["id"]]
  end

  @tag :original_privacy_gap
  test "anonymous live reads cannot expose another person's gift wrap", %{state: state} do
    private = signed(1_059, [["p", @recipient]], "ciphertext")
    {:push, _messages, state} = request(state, ["REQ", "live", %{"limit" => 0}])
    assert {:ok, ^state} = RelaySocket.handle_info({:nostr_event, private}, state)
  end

  @tag :original_privacy_gap
  test "authentication proofs are never broadcast to subscribers", %{challenge: challenge} do
    event = authentication(@key, challenge, NostrBridge.relay_url())
    assert :ok = RelayHub.broadcast(event)
    refute_receive {:nostr_event, ^event}
    assert {:error, :authentication_event} = Store.put(event)
  end

  test "a connection receives a fresh cryptographic challenge", %{
    state: state,
    challenge: challenge
  } do
    assert byte_size(challenge) >= 40
    refute challenge == RelayAuth.challenge()

    assert {:push, {:text, encoded}, ^state} =
             RelaySocket.handle_info({:nostr_auth_challenge, challenge}, state)

    assert Jason.decode!(encoded) == ["AUTH", challenge]
  end

  test "signed authentication validates the exact authority and clock window" do
    challenge = RelayAuth.challenge()
    event = authentication(@key, challenge, "wss://PRIVATE.example.test:443/nostr/")
    assert {:ok, @recipient} = RelayAuth.authenticate(event, challenge, @realm)

    for claimed <- [
          "ws://private.example.test/nostr",
          "wss://other.example.test/nostr",
          "wss://private.example.test/elsewhere",
          "wss://user@private.example.test/nostr",
          @realm <> "?challenge=wrong",
          @realm <> "#relay"
        ] do
      invalid = authentication(@key, challenge, claimed)
      assert {:error, :invalid_auth} = RelayAuth.authenticate(invalid, challenge, @realm)
    end

    assert {:error, :invalid_auth} = RelayAuth.authenticate(event, "different", @realm)

    assert {:error, :invalid_auth} =
             RelayAuth.authenticate(
               Map.put(event, "sig", String.duplicate("0", 128)),
               challenge,
               @realm
             )

    expired = authentication(@key, challenge, @realm, System.system_time(:second) - 601)
    assert {:error, :invalid_auth} = RelayAuth.authenticate(expired, challenge, @realm)

    assert {:error, :invalid_auth} =
             RelayAuth.authenticate(event, challenge, @realm, event["created_at"] - 601)
  end

  test "duplicate challenge or relay tags do not authenticate" do
    challenge = RelayAuth.challenge()

    for tags <- [
          [["challenge", challenge], ["challenge", challenge], ["relay", @realm]],
          [["challenge", challenge], ["relay", @realm], ["relay", @realm]],
          [["relay", @realm]]
        ] do
      event = signed(22_242, tags, "", @key)
      assert {:error, :invalid_auth} = RelayAuth.authenticate(event, challenge, @realm)
    end
  end

  test "AUTH retains all accepted keys without granting writer or group roles", %{state: state} do
    first = authenticate_socket(state, @key)
    second = authenticate_socket(first, @other_key)
    assert second.authenticated_pubkeys == MapSet.new([@recipient, @other_recipient])
    assert authenticate_socket(second, @key).authenticated_pubkeys == second.authenticated_pubkeys

    invalid = authentication(@key, "another-connection", NostrBridge.relay_url())
    {:push, {:text, encoded}, unchanged} = request(second, ["AUTH", invalid])
    assert ["OK", _, false, _] = Jason.decode!(encoded)
    assert unchanged.authenticated_pubkeys == second.authenticated_pubkeys

    assert {:error, "restricted", _} =
             Community.authorize(signed(1, [], "post", @key), @realm, :client)
  end

  test "private-only history and counts request authentication", %{state: state} do
    for command <- ["REQ", "COUNT"] do
      {:push, {:text, encoded}, _state} =
        request(state, [command, "private", %{"kinds" => [1_059]}])

      assert ["CLOSED", "private", "auth-required:" <> _reason] = Jason.decode!(encoded)
    end

    {:push, frames, state} =
      request(state, ["REQ", "mixed", %{"kinds" => [1]}, %{"kinds" => [1_059]}])

    assert Enum.any?(frames, fn {:text, encoded} ->
             Jason.decode!(encoded) == ["EOSE", "mixed"]
           end)

    assert Map.has_key?(state.subscriptions, "mixed")
  end

  test "history and COUNT include only authenticated recipients", %{state: state} do
    mine = signed(1_059, [["p", @recipient]], "mine")
    other = signed(1_059, [["p", @other_recipient]], "other")
    assert {:ok, _, _} = Store.put(mine)
    assert {:ok, _, _} = Store.put(other)
    state = authenticate_socket(state, @key)
    assert Enum.map(Store.query([%{}], state.authenticated_pubkeys), & &1.id) == [mine["id"]]
    refute RelayVisibility.allowed?(mine, MapSet.new([mine["pubkey"]]), nil)

    {:push, {:text, count}, _state} = request(state, ["COUNT", "count", %{"kinds" => [1_059]}])
    assert Jason.decode!(count) == ["COUNT", "count", %{"count" => 1}]

    {:push, frames, _state} = request(state, ["REQ", "history", %{"kinds" => [1_059]}])

    assert Enum.map(frames, fn {:text, frame} -> Jason.decode!(frame) end) ==
             [["EVENT", "history", mine], ["EOSE", "history"]]
  end

  test "SQL recipient matching cannot mistake a different tag for p" do
    malformed = signed(1_059, [["q", "p", @recipient]], "not-addressed")
    assert {:ok, _, _} = Store.put(malformed)
    assert Store.query([%{}], MapSet.new([@recipient])) == []
  end

  test "private envelopes cannot crowd public history out of the candidate cap" do
    clear_config([NostrBridge, :max_query_candidates], 2)
    public = signed(1, [], "public", @sender_key, System.system_time(:second) - 30)
    assert {:ok, _, _} = Store.put(public)

    for index <- 1..3 do
      event = signed(1_059, [["p", @other_recipient]], "ciphertext #{index}")
      assert {:ok, _, _} = Store.put(event)
    end

    assert Enum.map(Store.query([%{}]), & &1.id) == [public["id"]]
    assert Enum.map(Store.query([%{}], MapSet.new([@recipient])), & &1.id) == [public["id"]]
  end

  test "legacy encrypted messages are visible to sender and recipient, not strangers" do
    event = signed(4, [["p", @recipient]], "encrypted")
    assert {:ok, _, _} = Store.put(event)
    assert Store.query([%{}]) == []
    assert [_] = Store.query([%{}], MapSet.new([@recipient]))
    assert [_] = Store.query([%{}], MapSet.new([event["pubkey"]]))
    assert Store.query([%{}], MapSet.new([@other_recipient])) == []
  end

  test "bare seals and rumors never become relay-readable public history" do
    for kind <- [13, 14] do
      event = signed(kind, [["p", @recipient]], "sealed")
      assert {:ok, _, _} = Store.put(event)
      refute RelayVisibility.allowed?(event, MapSet.new([@recipient]), nil)
    end

    assert Store.query([%{}]) == []
    assert Store.query([%{}], MapSet.new([@recipient])) == []
  end

  test "live wraps accept bounded routing metadata without persistence or chat projection", %{
    state: state
  } do
    event =
      signed(21_059, [["p", @recipient, @realm], ["alt", "live encrypted message"]], "ciphertext")

    assert :ok = Semantics.bridgeable?(event)
    assert {:ok, stored, true} = Store.put(event)
    assert Store.get(event["id"]) == nil
    count = Repo.aggregate(Activity, :count)
    assert :ok = PrivateMessages.import(event, stored, @realm)
    assert Repo.aggregate(Activity, :count) == count

    state = authenticate_socket(state, @key)

    {:push, _frames, state} =
      request(state, ["REQ", "live", %{"kinds" => [21_059], "limit" => 0}])

    assert {:push, [{:text, encoded}], ^state} =
             RelaySocket.handle_info({:nostr_event, event}, state)

    assert Jason.decode!(encoded) == ["EVENT", "live", event]
    refute RelayVisibility.allowed?(event, MapSet.new([@other_recipient]), nil)
  end

  test "live wraps reject absent, duplicate or malformed recipients" do
    for tags <- [[], [["p", @recipient], ["p", @other_recipient]], [["p", @recipient <> "\n"]]] do
      assert {:error, "invalid", _} = Semantics.bridgeable?(signed(21_059, tags, "ciphertext"))
    end

    assert {:error, "restricted", _} = Semantics.bridgeable?(signed(22_242, [], ""))
  end

  test "public group traffic and discoverable private metadata remain public" do
    group_entity("public", @realm, %{})
    group_entity("private", @realm, %{"private" => true, "member_pubkeys" => [@recipient]})
    public = signed(9, [["h", "public"]], "public group")
    private = signed(9, [["h", "private"]], "private group")
    metadata = signed(39_000, [["d", "private"]], "")
    assert RelayVisibility.allowed?(public, MapSet.new(), @realm)
    assert RelayVisibility.allowed?(metadata, MapSet.new(), @realm)
    refute RelayVisibility.allowed?(private, MapSet.new(), @realm)
    assert RelayVisibility.allowed?(private, MapSet.new([@recipient]), @realm)
    refute RelayVisibility.allowed?(private, MapSet.new([@other_recipient]), @realm)
    assert {:ok, _, _} = Store.put(private, relay_url: @realm)
    assert Store.query([%{}]) == []
    assert [_] = Store.query([%{}], MapSet.new([@recipient]))
  end

  test "hidden group metadata requires roster membership and exact relay provenance" do
    group_entity("hidden", @realm, %{
      "private" => true,
      "hidden" => true,
      "member_pubkeys" => [@recipient]
    })

    event = signed(39_000, [["d", "hidden"]], "")
    refute RelayVisibility.allowed?(event, MapSet.new(), @realm)
    assert RelayVisibility.allowed?(event, MapSet.new([@recipient]), @realm)

    refute RelayVisibility.allowed?(
             event,
             MapSet.new([@recipient]),
             "wss://elsewhere.example.test"
           )

    refute RelayVisibility.allowed?(event, MapSet.new([@recipient]), nil)
  end

  test "private local membership changes apply to an already authenticated reader" do
    entity = group_entity("local", @realm, %{"private" => true}, "local_group")
    account = insert(:user)

    Repo.insert!(
      Entity.changeset(%Entity{}, %{kind: "local_actor", pubkey: @recipient, user_id: account.id})
    )

    event = signed(9, [["h", "local"]], "members only")
    readers = MapSet.new([@recipient])
    refute RelayVisibility.allowed?(event, readers, @realm)

    membership =
      Repo.insert!(
        GroupMembership.changeset(%GroupMembership{}, %{
          group_id: entity.user_id,
          account_id: account.id,
          state: "active"
        })
      )

    assert RelayVisibility.allowed?(event, readers, @realm)
    Repo.update!(GroupMembership.changeset(membership, %{state: "banned"}))
    refute RelayVisibility.allowed?(event, readers, @realm)
  end

  test "cluster fanout retains origin realm for recipient and public group decisions", %{
    state: state
  } do
    group_entity("fork", @realm, %{"private" => true, "member_pubkeys" => [@recipient]})
    group_entity("fork", "wss://public.example.test", %{})
    event = signed(9, [["h", "fork"]], "private fork")
    {:push, _frames, state} = request(state, ["REQ", "all", %{"limit" => 0}])

    Phoenix.PubSub.broadcast(
      Pleroma.PubSub,
      RelayHub.cluster_topic(),
      {:nostr_relay_event, :other_node, event, @realm}
    )

    assert_receive {:nostr_event, ^event, @realm}
    assert {:ok, ^state} = RelaySocket.handle_info({:nostr_event, event, @realm}, state)
    authenticated = authenticate_socket(state, @key)

    assert {:push, [{:text, _encoded}], ^authenticated} =
             RelaySocket.handle_info({:nostr_event, event, @realm}, authenticated)

    assert {:push, [{:text, _encoded}], ^state} =
             RelaySocket.handle_info({:nostr_event, event, "wss://public.example.test"}, state)
  end

  test "rejected replacement subscriptions are closed rather than left active", %{state: state} do
    {:push, _frames, state} = request(state, ["REQ", "replace", %{"limit" => 0}])
    {:push, {:text, encoded}, state} = request(state, ["REQ", "replace", %{"kinds" => [1_059]}])
    assert ["CLOSED", "replace", _reason] = Jason.decode!(encoded)
    refute Map.has_key?(state.subscriptions, "replace")
  end

  test "history requests share the bounded per-connection work budget", %{state: state} do
    state = %{state | event_count: 120}
    {:push, {:text, encoded}, _state} = request(state, ["COUNT", "excess", %{}])
    assert ["CLOSED", "excess", "rate-limited:" <> _reason] = Jason.decode!(encoded)
  end

  defp request(state, frame),
    do: RelaySocket.handle_in({Jason.encode!(frame), opcode: :text}, state)

  defp authenticate_socket(state, key) do
    event = authentication(key, state.auth_challenge, NostrBridge.relay_url())
    {:push, {:text, encoded}, authenticated} = request(state, ["AUTH", event])
    assert Jason.decode!(encoded) == ["OK", event["id"], true, ""]
    authenticated
  end

  defp authentication(key, challenge, relay, now \\ System.system_time(:second)) do
    signed(22_242, [["challenge", challenge], ["relay", relay]], "", key, now)
  end

  defp signed(kind, tags, content, key \\ @sender_key, now \\ System.system_time(:second)) do
    {:ok, event} = Protocol.sign_event(kind, tags, content, key, created_at: now)
    event
  end

  defp group_entity(id, realm, metadata, kind \\ "mirror_group") do
    user = insert(:user, actor_type: "Group", local: kind == "local_group")

    Repo.insert!(
      Entity.changeset(%Entity{}, %{
        kind: kind,
        pubkey: Nostr.Crypto.pubkey(@sender_key),
        relay_url: realm,
        group_id: id,
        user_id: user.id,
        metadata: metadata
      })
    )
  end
end

# end of test/pleroma/nostr/relay_privacy_test.exs
