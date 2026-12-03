# Unfathomably BE
# File: test/pleroma/nostr/private_message_outbox_test.exs
# Purpose: Protect explicit NIP-17 inbox consent and durable publish failures.
# Responsibilities: Recipient destinations, consent withdrawal and queue ordering.
# Does not contact public relays or create production messages/accounts.

defmodule Pleroma.Nostr.PrivateMessageOutboxTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Ecto.Changeset
  alias Nostr.Crypto
  alias Pleroma.Nostr, as: NostrBridge
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.PrivateMessages
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.RelayHub
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Nostr.Store
  alias Pleroma.Repo

  @recipient_key String.duplicate("02", 32)
  @recipient_pubkey Crypto.pubkey(@recipient_key)
  @local "wss://local-private.example.test/relay"
  @public "wss://public-profile.example.test"
  @inbox "wss://recipient-inbox.example.test"
  @group "wss://strict-group.example.test"

  setup do
    clear_config([NostrBridge, :enabled], true)
    clear_config([NostrBridge, :bridge_secret], String.duplicate("outbox-qa-secret-", 4))
    clear_config([NostrBridge, :relay_url], @local)
    clear_config([NostrBridge, :external_relays], [@public, @inbox])
    clear_config([NostrBridge, :profile_discovery_relays], [@public])
    clear_config([NostrBridge, :group_relays], [@group])

    sender = insert(:user, local: true)
    recipient = insert(:user, local: false, actor_extensions: %{"nostr" => %{}})

    entity =
      Repo.insert!(%Entity{
        kind: "mirror_profile",
        pubkey: @recipient_pubkey,
        user_id: recipient.id,
        relay_url: @public
      })

    activity = insert(:note_activity, user: sender)
    {:ok, sender: sender, recipient: recipient, entity: entity, activity: activity}
  end

  @tag :original_private_outbox_gap
  test "an ordinary public profile relay is not private inbox consent", %{
    sender: sender,
    recipient: recipient
  } do
    assert {:error, _reason} =
             PrivateMessages.validate_outbound(sender, recipient, "hello", nostr_ingest: false)
  end

  test "publishing without a private inbox does not generate outbound frames", ctx do
    assert {:error, :private_message_inbox_unavailable} =
             publish(ctx, ctx.recipient, fn _event, _relays, _mapping ->
               flunk("unconsented private publish")
             end)
  end

  @tag :original_private_outbox_gap
  test "recipient wraps go only to advertised private inboxes", ctx do
    recipient = inbox(ctx.recipient, [@inbox])

    assert :ok =
             PrivateMessages.validate_outbound(ctx.sender, recipient, "hello",
               nostr_ingest: false
             )

    parent = self()

    assert :ok =
             publish(ctx, recipient, fn event, relays, _mapping ->
               send(parent, {:wrap, Protocol.tag_values(event, "p"), relays})
               :ok
             end)

    assert_receive {:wrap, [@recipient_pubkey], [@inbox]}
    assert_receive {:wrap, [_sender_pubkey], sender_relays}
    assert @local in sender_relays
  end

  test "empty inbox preferences withdraw consent without public fallback", ctx do
    recipient = inbox(ctx.recipient, [])

    assert {:error, _reason} =
             PrivateMessages.validate_outbound(ctx.sender, recipient, "hello", [])

    assert {:error, :private_message_inbox_unavailable} =
             publish(ctx, recipient, fn _event, _relays, _mapping ->
               flunk("revoked private publish")
             end)
  end

  test "policy-disallowed inboxes cannot trigger public fallback", ctx do
    recipient = inbox(ctx.recipient, [@inbox])

    with_mock NostrBridge, [:passthrough], allowed_relay?: fn relay -> relay != @inbox end do
      assert {:error, :private_message_inbox_unavailable} =
               publish(ctx, recipient, fn _event, _relays, _mapping ->
                 flunk("disallowed private publish")
               end)
    end
  end

  @tag :original_private_outbox_gap
  test "failed private inbox persistence remains retryable" do
    event = relay_list([["relay", @inbox]])

    with_mock Identity, [:passthrough],
      update_nostr_extension: fn _pubkey, _update -> {:error, :db_unavailable} end do
      assert {:error, :private_message_inbox_update_failed} =
               PrivateMessages.import_relay_list(event, @public)
    end
  end

  test "invalid inbox metadata is terminal without a database update" do
    event = relay_list([["unexpected", "not an inbox"]])

    with_mock Identity, [:passthrough],
      update_nostr_extension: fn _pubkey, _update -> flunk("invalid inbox update") end do
      assert :ok = PrivateMessages.import_relay_list(event, @public)
    end
  end

  test "an empty signed inbox list removes earlier readiness", ctx do
    inbox(ctx.recipient, [@inbox])
    assert :ok = PrivateMessages.import_relay_list(relay_list([]), @public)
    recipient = Repo.reload!(ctx.recipient)
    assert recipient.actor_extensions["nostr"]["dm_relays"] == []

    assert {:error, _reason} =
             PrivateMessages.validate_outbound(ctx.sender, recipient, "hello", [])
  end

  test "ordinary ActivityPub chat recipients keep their existing behavior", %{sender: sender} do
    recipient = insert(:user, local: false)
    assert :ok = PrivateMessages.validate_outbound(sender, recipient, "hello", [])
  end

  @tag :original_private_outbox_gap
  test "a failed delivery enqueue is not a successful signed publish" do
    parent = self()

    with_mocks [
      {RelayManager, [:passthrough],
       [
         publish: fn event, _relays ->
           send(parent, {:queued_event, event})
           {:error, :queue_unavailable}
         end
       ]},
      {RelayHub, [:passthrough],
       [
         broadcast: fn _event ->
           send(parent, :broadcast)
           :ok
         end
       ]}
    ] do
      assert {:error, :queue_unavailable} = Bridge.publish_relay_event(1, [], "queue failure")
      assert_receive {:queued_event, event}
      assert Store.get(event["id"])
      refute_receive :broadcast
    end
  end

  test "a successful signed publish queues durably before local announcement" do
    parent = self()

    with_mocks [
      {RelayManager, [:passthrough],
       [
         publish: fn _event, _relays ->
           send(parent, :enqueued)
           :ok
         end
       ]},
      {RelayHub, [:passthrough],
       [
         broadcast: fn _event ->
           send(parent, :broadcast)
           :ok
         end
       ]}
    ] do
      assert :ok = Bridge.publish_relay_event(1, [], "queue success")
      assert_receive :enqueued
      assert_receive :broadcast
    end
  end

  test "failed local persistence cannot enqueue or announce a signed event" do
    with_mocks [
      {Store, [:passthrough], [put: fn _event, _opts -> {:error, :db_unavailable} end]},
      {RelayManager, [:passthrough],
       [publish: fn _event, _relays -> flunk("unpersisted delivery") end]},
      {RelayHub, [:passthrough], [broadcast: fn _event -> flunk("unpersisted announcement") end]}
    ] do
      assert {:error, :db_unavailable} = Bridge.publish_relay_event(1, [], "storage failure")
    end
  end

  @tag :original_private_outbox_gap
  test "omitted native-ingest options remain boolean-safe", ctx do
    recipient = inbox(ctx.recipient, [@inbox])
    assert :ok = PrivateMessages.validate_outbound(ctx.sender, recipient, "hello", [])
  end

  defp publish(ctx, recipient, publisher) do
    PrivateMessages.publish_chat_message(ctx.activity, ctx.sender, recipient, "hello", publisher)
  end

  defp inbox(recipient, relays) do
    Repo.update!(
      Changeset.change(recipient, actor_extensions: %{"nostr" => %{"dm_relays" => relays}})
    )
  end

  defp relay_list(tags) do
    {:ok, event} = Protocol.sign_event(10_050, tags, "", @recipient_key)
    event
  end
end

# end of test/pleroma/nostr/private_message_outbox_test.exs
