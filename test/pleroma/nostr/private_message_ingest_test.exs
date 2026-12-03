# Unfathomably BE
# File: test/pleroma/nostr/private_message_ingest_test.exs
# Purpose: Exercise native gift-wrap admission, retry and stable chat projection.
# Responsibilities: Real encryption/SQL, failure classification and capability boundaries.
# Does not access public relays or create production activity.

defmodule Pleroma.Nostr.PrivateMessageIngestTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Ecto.Changeset
  alias Nostr.Event, as: WireEvent
  alias Nostr.NIP17
  alias Nostr.NIP44
  alias Nostr.Tag
  alias Oban.Job
  alias Pleroma.Activity
  alias Pleroma.Nostr, as: NostrBridge
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Community
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.Keys
  alias Pleroma.Nostr.PrivateMessages
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.Store
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.NostrIngestWorker

  @sender_key String.duplicate("01", 32)
  @wrap_key String.duplicate("03", 32)
  @relay "wss://native-inbox.example.test"
  @secret String.duplicate("private-message-qa-", 4)
  @dedup_cache :nostr_ingest_dedup_cache

  setup do
    clear_config([NostrBridge, :enabled], true)
    clear_config([NostrBridge, :bridge_secret], @secret)
    clear_config([NostrBridge, :relay_url], @relay)
    clear_config([NostrBridge, :external_relays], [])
    clear_config([NostrBridge, :profile_discovery_relays], [])

    if Process.whereis(@dedup_cache) == nil do
      start_supervised!({Cachex, name: @dedup_cache})
    end

    recipient = insert(:user, local: true, accepts_chat_messages: true)
    assert {:ok, entity} = Identity.local_actor(recipient)
    assert {:ok, private_key} = Keys.private_key("actor:#{recipient.id}")
    event = encrypted_event(entity.pubkey)
    {:ok, recipient: recipient, entity: entity, recipient_key: private_key, event: event}
  end

  @tag :original_private_recovery_gap
  test "random outer keys are accepted for an eligible local recipient", %{event: event} do
    refute Identity.get_profile(event["pubkey"])
    assert :ok = Community.authorize(event, @relay, :relay)
    assert :ok = Community.authorize(event, @relay, :client)
  end

  @tag :original_private_recovery_gap
  test "missing bridge keys are operational failure, not successfully discarded ciphertext", %{
    event: event
  } do
    clear_config([NostrBridge, :bridge_secret], nil)
    assert {:ok, stored, true} = Store.put(event, relay_url: @relay)

    assert {:error, :private_message_key_unavailable} =
             PrivateMessages.import(event, stored, @relay)
  end

  @tag :original_private_recovery_gap
  test "generic worker errors retry instead of cancelling an immutable event", %{event: event} do
    with_mock Bridge,
      ingest_event: fn _event, _relay, :relay ->
        {:error, "error", "temporary storage failure"}
      end do
      assert {:error, {"error", "temporary storage failure"}} =
               NostrIngestWorker.perform(job(event))
    end
  end

  test "recipient approval is not a general unknown-writer permission", %{
    event: event,
    recipient: recipient
  } do
    unknown = signed(1, [], "public", @wrap_key)
    assert {:error, "restricted", _reason} = Community.authorize(unknown, @relay, :client)

    unavailable = encrypted_event(Nostr.Crypto.pubkey(@wrap_key))
    assert {:error, "restricted", _reason} = Community.authorize(unavailable, @relay, :relay)

    Repo.update!(Changeset.change(recipient, accepts_chat_messages: false))
    assert {:error, "restricted", _reason} = Community.authorize(event, @relay, :relay)
    Repo.update!(Changeset.change(recipient, accepts_chat_messages: true, is_active: false))
    assert {:error, "restricted", _reason} = Community.authorize(event, @relay, :relay)
  end

  test "standard recipient relay hints and expiration metadata are valid", %{
    event: event,
    recipient_key: key
  } do
    tags = [
      ["p", recipient(event), @relay],
      ["expiration", Integer.to_string(System.system_time(:second) + 600)],
      ["alt", "encrypted message"]
    ]

    hinted = rewrap(event, key, tags)
    assert :ok = PrivateMessages.validate(hinted)
    assert {:ok, _message} = PrivateMessages.decode_message(hinted, key, recipient(event))
    malformed = rewrap(event, key, [["p", recipient(event), "not a relay"]])
    assert {:error, "invalid", _reason} = PrivateMessages.validate(malformed)
  end

  test "a changed secret cannot turn a local key mismatch into invalid-message success", %{
    event: event
  } do
    clear_config([NostrBridge, :bridge_secret], String.duplicate("other-secret-", 4))
    assert {:ok, stored, true} = Store.put(event, relay_url: @relay)
    assert {:error, :private_message_key_mismatch} = PrivateMessages.import(event, stored, @relay)
  end

  test "key configuration failures snooze without consuming the finite transport budget", %{
    event: event
  } do
    for reason <- [":private_message_key_unavailable", ":private_message_key_mismatch"] do
      with_mock Bridge,
        ingest_event: fn _event, _relay, :relay -> {:error, "error", reason} end do
        assert {:snooze, 300} = NostrIngestWorker.perform(job(event))
      end
    end
  end

  test "invalid and policy failures stay terminal while failed work can replay", %{event: event} do
    for prefix <- ["invalid", "restricted", "duplicate"] do
      with_mock Bridge,
        ingest_event: fn _event, _relay, :relay -> {:error, prefix, "terminal"} end do
        assert {:cancel, {^prefix, "terminal"}} = NostrIngestWorker.perform(job(event))
      end
    end

    states =
      NostrIngestWorker.new(%{
        "event" => event,
        "event_id" => event["id"],
        "provenance" => "native",
        "relay_url" => @relay
      }).changes.unique.states

    assert :executing in states
    assert :retryable in states
    assert :completed in states
    refute :discarded in states
    refute :cancelled in states

    assert {:ok, true} = Cachex.put(@dedup_cache, {"native", event["id"]}, :queued)

    with_mock Bridge,
      ingest_event: fn _event, _relay, :relay -> {:error, "error", "retry later"} end do
      assert {:error, _reason} = NostrIngestWorker.perform(job(event))
    end

    assert {:ok, nil} = Cachex.get(@dedup_cache, {"native", event["id"]})
  end

  test "projection errors contain stages, never plaintext or changeset payloads", %{event: event} do
    assert {:ok, stored, true} = Store.put(event, relay_url: @relay)

    with_mock CommonAPI,
      post_chat_message: fn _sender, _recipient, _content, _opts ->
        {:error, %{private_content: "secret payload"}}
      end do
      assert {:error, :private_message_chat_projection_failed} =
               PrivateMessages.import(event, stored, @relay)
    end
  end

  test "a stored but unprojected wrap recovers on duplicate delivery exactly once", %{
    event: event
  } do
    before = Repo.aggregate(Activity, :count)

    with_mock CommonAPI,
      post_chat_message: fn _sender, _recipient, _content, _opts ->
        {:error, :temporarily_unavailable}
      end do
      assert {:error, "error", ":private_message_chat_projection_failed"} =
               Bridge.ingest_event(event, @relay, :relay)
    end

    assert %{ap_activity_id: nil} = Store.get(event["id"])
    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)
    assert %{ap_activity_id: activity_id} = Store.get(event["id"])
    assert is_binary(activity_id)
    assert Repo.aggregate(Activity, :count) == before + 1

    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)
    assert Repo.aggregate(Activity, :count) == before + 1
    assert Store.get(event["id"]).ap_activity_id == activity_id
  end

  test "rewrapping one verified rumor reuses its durable object and activity", %{
    event: event,
    recipient_key: key
  } do
    other = rewrap(event, key, [["p", recipient(event), @relay]])
    refute event["id"] == other["id"]
    assert {:ok, first_message} = PrivateMessages.decode_message(event, key, recipient(event))
    assert {:ok, second_message} = PrivateMessages.decode_message(other, key, recipient(event))
    assert first_message.rumor_id == second_message.rumor_id

    before = Repo.aggregate(Activity, :count)
    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)
    assert {:ok, ^other} = Bridge.ingest_event(other, @relay, :relay)
    first = Store.get(event["id"])
    second = Store.get(other["id"])
    assert first.ap_activity_id == second.ap_activity_id
    assert Repo.aggregate(Activity, :count) == before + 1

    assert %Object{data: %{"type" => "ChatMessage"}} =
             Object.get_cached_by_ap_id(first.ap_object_id)
  end

  test "blocked senders and malformed encrypted bodies do not create chats", %{
    event: event,
    recipient: target
  } do
    assert {:ok, sender} =
             Identity.resolve(%{
               type: :profile,
               pubkey: Nostr.Crypto.pubkey(@sender_key),
               relays: [@relay]
             })

    assert {:ok, _block} = User.block(target, sender)
    assert {:ok, stored, true} = Store.put(event, relay_url: @relay)
    before = Repo.aggregate(Activity, :count)
    assert :ok = PrivateMessages.import(event, stored, @relay)
    assert Repo.aggregate(Activity, :count) == before

    invalid = signed(1_059, [["p", recipient(event)]], "not encrypted", @wrap_key)
    assert {:ok, stored, true} = Store.put(invalid, relay_url: @relay)
    assert :ok = PrivateMessages.import(invalid, stored, @relay)
    assert Repo.aggregate(Activity, :count) == before
  end

  test "private subscriptions include only active chat recipients", %{
    recipient: target,
    entity: entity
  } do
    inactive = insert(:user, local: true)
    disabled = insert(:user, local: true, accepts_chat_messages: false)
    assert {:ok, inactive_entity} = Identity.local_actor(inactive)
    Repo.update!(Changeset.change(inactive, is_active: false))
    assert {:ok, disabled_entity} = Identity.local_actor(disabled)
    filters = Bridge.filters_for_relay(@relay)
    private = Enum.filter(filters, &(1_059 in Map.get(&1, "kinds", [])))
    assert Enum.any?(private, &(entity.pubkey in &1["#p"]))
    refute Enum.any?(private, &(inactive_entity.pubkey in &1["#p"]))
    refute Enum.any?(private, &(disabled_entity.pubkey in &1["#p"]))
    assert Enum.any?(filters, &(Map.get(&1, "kinds") == [21_059] and &1["limit"] == 0))

    Repo.update!(Changeset.change(target, accepts_chat_messages: false))
    private = Enum.filter(Bridge.filters_for_relay(@relay), &(1_059 in Map.get(&1, "kinds", [])))
    refute Enum.any?(private, &(entity.pubkey in &1["#p"]))
  end

  test "expired envelopes are deterministic invalid worker outcomes", %{
    event: event,
    recipient_key: key
  } do
    expired = rewrap(event, key, [["p", recipient(event)], ["expiration", "1"]])
    assert {:cancel, {"invalid", _reason}} = NostrIngestWorker.perform(job(expired))
  end

  test "unadvertised trust, role and mint records cannot grant application authority", %{
    entity: entity,
    recipient: user
  } do
    before = Repo.aggregate(Activity, :count)
    {:ok, key} = Keys.private_key("actor:#{user.id}")

    for {kind, tags} <- [
          {10_040, [["30382:rank", entity.pubkey, @relay]]},
          {33_534, [["d", "administrator"], ["can", "allowpubkey"]]},
          {38_000, [["d", "mint"], ["u", "https://untrusted-mint.example.test"]]}
        ] do
      event = signed(kind, tags, "", key)
      assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :client)
      assert Store.get(event["id"]).ap_activity_id == nil
    end

    assert Repo.aggregate(Activity, :count) == before
    refute User.get_by_id(user.id).is_admin
    refute 43 in NostrBridge.supported_nips()
    refute 85 in NostrBridge.supported_nips()
    refute 87 in NostrBridge.supported_nips()
  end

  defp job(event), do: %Job{args: %{"event" => event, "relay_url" => @relay}}
  defp recipient(event), do: Protocol.tag_value(event, "p")

  defp encrypted_event(recipient_pubkey) do
    {:ok, wraps} = NIP17.send_dm(@sender_key, [recipient_pubkey], "private hello")
    wraps |> Enum.find(&(&1.recipient == recipient_pubkey)) |> Map.fetch!(:event) |> wire_event()
  end

  defp rewrap(event, recipient_key, tags) do
    {:ok, seal} = NIP44.decrypt(event["content"], recipient_key, event["pubkey"])
    ciphertext = NIP44.encrypt(seal, @wrap_key, recipient(event))
    signed(1_059, tags, ciphertext, @wrap_key)
  end

  test "durable projection recovery rejects a mismatched stored recipient", %{
    event: event,
    recipient_key: key
  } do
    assert {:ok, ^event} = Bridge.ingest_event(event, @relay, :relay)
    first = Store.get(event["id"])
    activity = Repo.get!(Activity, first.ap_activity_id)
    changed = Map.put(activity.data, "to", ["https://different-recipient.example.test/actor"])
    Repo.update!(Changeset.change(activity, data: changed))

    other = rewrap(event, key, [["p", recipient(event), @relay]])

    assert {:error, "error", ":private_message_chat_projection_failed"} =
             Bridge.ingest_event(other, @relay, :relay)

    assert Store.get(other["id"]).ap_activity_id == nil
  end

  defp signed(kind, tags, content, key) do
    {:ok, event} = Protocol.sign_event(kind, tags, content, key)
    event
  end

  defp wire_event(%WireEvent{} = event) do
    %{
      "id" => event.id,
      "pubkey" => event.pubkey,
      "kind" => event.kind,
      "tags" => Enum.map(event.tags, &wire_tag/1),
      "created_at" => DateTime.to_unix(event.created_at),
      "content" => event.content,
      "sig" => event.sig
    }
  end

  defp wire_tag(%Tag{type: type, data: nil}), do: [Atom.to_string(type)]
  defp wire_tag(%Tag{type: type, data: data, info: info}), do: [Atom.to_string(type), data | info]
end

# end of test/pleroma/nostr/private_message_ingest_test.exs
