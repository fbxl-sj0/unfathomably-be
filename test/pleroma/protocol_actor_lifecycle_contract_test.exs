# Unfathomably BE
# ----------------
#
# File: test/pleroma/protocol_actor_lifecycle_contract_test.exs
#
# Purpose:
#   Qualify current SQL activation at Nostr and diaspora publication boundaries.
#
# Responsibilities:
#   - distinguish new work from explicit deactivation cleanup
#   - retain active remote ActivityPub projection support
#   - prove contact-list queue failures remain observable
#   - exercise private-message sender checks without live protocol traffic
#
# This file intentionally does NOT contact relays/pods or create production
# content. Fixtures and event persistence use the existing isolated test SQL.

defmodule Pleroma.ProtocolActorLifecycleContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Diaspora
  alias Pleroma.Diaspora.Entity, as: DiasporaEntity
  alias Pleroma.Diaspora.Protocol, as: DiasporaProtocol
  alias Pleroma.Diaspora.Publisher, as: DiasporaPublisher
  alias Pleroma.Diaspora.Record, as: DiasporaRecord
  alias Pleroma.FollowingRelationship
  alias Pleroma.Nostr.Bridge
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.Keys
  alias Pleroma.Nostr.PrivateMessages
  alias Pleroma.Nostr.RelayHub
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Workers.DiasporaDeliveryWorker

  @relay "wss://relay.example.org"
  @local_relay "wss://local.example/relay"
  @pod "https://pod.example.org"
  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([Pleroma.Nostr],
      enabled: true,
      bridge_secret: String.duplicate("private-lifecycle-fixture-", 2),
      relay_url: @local_relay,
      external_relays: [@relay],
      discovery_relays: [],
      profile_discovery_relays: [],
      allow_user_relays: true
    )

    clear_config([Pleroma.Diaspora, :enabled], true)
    :ok
  end

  test "a stale active struct cannot sign new Nostr content" do
    actor = fresh_user()
    disable(actor)
    User.set_cache(actor)

    with_publishers(fn ->
      assert {:error, :inactive_user} ==
               Bridge.publish_actor_event(actor, 1, [], "new work", [@relay])

      assert events() == []
      refute Identity.get_by_user(actor)
    end)
  end

  test "inactive Nostr profile jobs do not advertise fresh metadata" do
    actor = fresh_user()
    assert {:ok, _} = Identity.local_actor(actor)
    disable(actor)
    User.set_cache(actor)

    with_publishers(fn ->
      assert :ok == Bridge.publish_profile(actor)
      assert events() == []
    end)
  end

  test "missing user IDs do not mint Nostr identities" do
    assert {:error, :user_not_found} == Identity.local_actor(%User{})
  end

  test "inactive users without an identity cannot create one" do
    actor = fresh_user()
    disable(actor)
    assert {:error, :inactive_user} == Identity.local_actor(actor)
    refute Identity.get_by_user(actor)
  end

  test "existing inactive identities remain readable for cleanup" do
    actor = fresh_user()
    assert {:ok, entity} = Identity.local_actor(actor)
    disable(actor)
    assert {:ok, current} = Identity.local_actor(actor)
    assert current.id == entity.id
    assert current.pubkey == entity.pubkey
  end

  test "active remote ActivityPub authors retain Nostr projection support" do
    actor = fresh_user(local: false)

    with_publishers(fn ->
      assert :ok == Bridge.publish_actor_event(actor, 1, [], "proxy", [@relay])
      assert Enum.any?(events(), &(&1["kind"] == 1))
      assert Identity.get_by_user(actor).kind == "local_actor"
    end)
  end

  test "inactive queued Nostr Creates emit no events" do
    actor = fresh_user()
    activity = insert(:note_activity, user: actor)
    disable(actor)
    User.set_cache(actor)

    with_publishers(fn ->
      assert :ok == Bridge.publish_activity(activity)
      assert events() == []
    end)
  end

  test "inactive queued Nostr follows emit no contacts" do
    actor = fresh_user()
    {target, _entity} = nostr_target()
    activity = action(actor, "Follow", target.ap_id)
    disable(actor)

    with_publishers(fn ->
      assert :ok == Bridge.publish_activity(activity)
      assert events() == []
    end)
  end

  test "inactive queued Nostr reactions emit no events" do
    actor = fresh_user()
    activity = action(actor, "Like", "https://remote.example/objects/target")
    disable(actor)

    with_publishers(fn ->
      assert :ok == Bridge.publish_activity(activity)
      assert events() == []
    end)
  end

  test "inactive Nostr deletes retain the original key without profile advertisements" do
    actor = fresh_user()
    activity = insert(:note_activity, user: actor)

    with_publishers(fn ->
      assert :ok ==
               Bridge.publish_actor_event(actor, 1, [], "owned", [@relay],
                 ap_activity_id: activity.id,
                 ap_object_id: activity.data["object"]
               )

      [original] = Enum.filter(events(), &(&1["kind"] == 1))
      disable(actor)
      assert :ok == Bridge.publish_activity(action(actor, "Delete", activity.data["object"]))
      [deleted] = events()
      assert deleted["kind"] == 5
      assert deleted["pubkey"] == original["pubkey"]
    end)
  end

  test "inactive Nostr Undo uses removal work rather than fresh content" do
    actor = fresh_user()
    activity = insert(:note_activity, user: actor)

    with_publishers(fn ->
      assert :ok ==
               Bridge.publish_actor_event(actor, 1, [], "owned", [@relay],
                 ap_activity_id: activity.id
               )

      _ = events()
      disable(actor)
      assert :ok == Bridge.publish_activity(action(actor, "Undo", activity.data["id"]))
      assert Enum.map(events(), & &1["kind"]) == [5]
    end)
  end

  test "inactive Nostr unfollows publish only the contact removal snapshot" do
    actor = fresh_user()
    {target, _entity} = nostr_target()
    assert {:ok, _} = Identity.local_actor(actor)
    disable(actor)

    with_publishers(fn ->
      assert :ok == Bridge.publish_unfollow(action(actor, "Undo", target.ap_id), actor, target)
      assert Enum.map(events(), & &1["kind"]) == [3]
    end)
  end

  test "inactive NIP29 leave and group-list cleanup skip profile metadata" do
    actor = fresh_user()
    {target, entity} = nostr_target()

    entity
    |> Ecto.Changeset.change(
      kind: "mirror_group",
      group_id: "room",
      metadata: %{"community_standard" => "nip29"}
    )
    |> Repo.update!()

    assert {:ok, _} = Identity.local_actor(actor)
    disable(actor)

    with_publishers(fn ->
      assert :ok == Bridge.publish_unfollow(action(actor, "Undo", target.ap_id), actor, target)
      assert Enum.map(events(), & &1["kind"]) == [9_022, 10_009]
    end)
  end

  test "inactive cleanup does not create a previously nonexistent Nostr identity" do
    actor = fresh_user()
    disable(actor)

    with_publishers(fn ->
      assert {:error, :inactive_user} ==
               Bridge.publish_actor_event(actor, 5, [], "", [@relay])

      assert events() == []
      refute Identity.get_by_user(actor)
    end)
  end

  test "contact event kind alone does not authorize inactive publication" do
    actor = fresh_user()
    assert {:ok, _} = Identity.local_actor(actor)
    disable(actor)

    with_publishers(fn ->
      assert {:error, :inactive_user} == Bridge.publish_actor_event(actor, 3, [], "", [@relay])
      assert events() == []
    end)
  end

  test "a contact queue failure is returned instead of false success" do
    actor = fresh_user()
    {target, _entity} = nostr_target()
    assert {:ok, _entity} = Identity.local_actor(actor)

    with_publishers(
      fn ->
        assert {:error, :fixture_queue_unavailable} ==
                 Bridge.publish_activity(action(actor, "Follow", target.ap_id))

        refute_received :subscription_sync
      end,
      fail_contacts: true
    )
  end

  test "inactive direct follows are refused before changing the relationship" do
    actor = fresh_user()
    {target, _entity} = nostr_target()
    disable(actor)

    with_publishers(fn ->
      assert {:error, :inactive_user} == Bridge.follow(actor, target)
      refute Repo.get_by(FollowingRelationship, follower_id: actor.id, following_id: target.id)
      assert events() == []
    end)
  end

  test "inactive private-message senders cannot emit gift wraps" do
    sender = fresh_user()
    {recipient, _entity} = nostr_target()
    disable(sender)

    assert :ok ==
             PrivateMessages.publish_chat_message(
               action(sender, "Create", recipient.ap_id),
               sender,
               recipient,
               "private fixture",
               fn _, _, _ -> flunk("inactive sender emitted a gift wrap") end
             )
  end

  test "inactive private relay-list jobs cannot advertise new inbox metadata" do
    sender = fresh_user()
    assert {:ok, entity} = Identity.local_actor(sender)
    {:ok, key} = Keys.private_key("actor:#{sender.id}")
    disable(sender)

    assert :ok ==
             PrivateMessages.publish_relay_list(sender, entity, key, [@relay], fn _, _, _ ->
               flunk("inactive sender advertised private relays")
             end)
  end

  test "spoofing local flags cannot authorize a remote private-message sender" do
    sender = fresh_user(local: false)
    {recipient, _entity} = nostr_target()

    assert :ok ==
             PrivateMessages.publish_chat_message(
               action(sender, "Create", recipient.ap_id),
               %{sender | local: true},
               recipient,
               "private fixture",
               fn _, _, _ -> flunk("remote sender emitted local gift wraps") end
             )
  end

  test "active private messages retain native gift-wrap delivery" do
    sender = fresh_user()
    {recipient, _entity} = nostr_target()
    parent = self()

    assert :ok ==
             PrivateMessages.publish_chat_message(
               action(sender, "Create", recipient.ap_id),
               sender,
               recipient,
               "private fixture",
               fn event, _relays, _mapping ->
                 send(parent, {:gift_wrap, event["kind"]})
                 :ok
               end
             )

    assert_receive {:gift_wrap, 1_059}
    assert_receive {:gift_wrap, 1_059}
  end

  test "current active SQL permits private sends from stale inactive structs" do
    sender = fresh_user()
    {recipient, _entity} = nostr_target()
    parent = self()

    assert :ok ==
             PrivateMessages.publish_chat_message(
               action(sender, "Create", recipient.ap_id),
               %{sender | is_active: false},
               recipient,
               "private fixture",
               fn event, _, _ ->
                 send(parent, {:gift_wrap, event["kind"]})
                 :ok
               end
             )

    assert_receive {:gift_wrap, 1_059}
  end

  test "inactive diaspora Creates produce no envelopes or records" do
    actor = fresh_user()
    _ = diaspora_follower(actor)
    activity = insert(:note_activity, user: actor)
    disable(actor)
    User.set_cache(actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(activity)
      assert diaspora_messages() == []
      refute Repo.get_by(DiasporaRecord, ap_activity_id: activity.id)
    end)
  end

  test "inactive diaspora profile jobs do not republish cached metadata" do
    actor = fresh_user()
    _ = diaspora_follower(actor)
    activity = action(actor, "Update", %{"id" => actor.ap_id, "type" => "Person"})
    disable(actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(activity)
      assert diaspora_messages() == []
    end)
  end

  test "inactive diaspora follows do not advertise new contact state" do
    actor = fresh_user()
    {target, _entity} = diaspora_target()
    disable(actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(action(actor, "Follow", target.ap_id))
      assert diaspora_messages() == []
    end)
  end

  test "inactive diaspora likes produce no new signed interactions" do
    actor = fresh_user()
    _ = diaspora_follower(actor)
    {record, _root} = diaspora_record(actor)
    disable(actor)
    activity = action(actor, "Like", record.ap_object_id)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(activity)
      assert diaspora_messages() == []
      refute Repo.get_by(DiasporaRecord, ap_activity_id: activity.id)
    end)
  end

  test "inactive diaspora Undo retains contact withdrawal" do
    actor = fresh_user()
    {target, _entity} = diaspora_target()
    follow = action(actor, "Follow", target.ap_id)
    disable(actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(action(actor, "Undo", follow.data["id"]))
      assert_contact_withdrawal(diaspora_messages())
    end)
  end

  test "inactive diaspora direct unfollows retain current identity and withdrawal" do
    actor = fresh_user()
    {target, _entity} = diaspora_target()
    disable(actor)

    with_publishers(fn ->
      assert :ok ==
               DiasporaPublisher.publish_unfollow(
                 action(actor, "Undo", target.ap_id),
                 actor,
                 target
               )

      assert_contact_withdrawal(diaspora_messages())
    end)
  end

  test "inactive diaspora owners retain retraction of exported posts" do
    actor = fresh_user()
    _ = diaspora_follower(actor)
    {record, _root} = diaspora_record(actor)
    disable(actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(action(actor, "Delete", record.ap_object_id))
      messages = diaspora_messages()

      assert Enum.any?(messages, fn {_type, xml} ->
               is_binary(xml) and String.contains?(xml, "<retraction>") and
                 String.contains?(xml, record.guid)
             end)
    end)
  end

  test "cached local flags do not export remote SQL owners through diaspora" do
    actor = fresh_user(local: false)
    _ = diaspora_follower(actor)
    activity = insert(:note_activity, user: actor)
    User.set_cache(%{actor | local: true})

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(activity)
      assert diaspora_messages() == []
    end)
  end

  test "deleted diaspora owners cannot withdraw contacts using stale keys" do
    actor = fresh_user()
    {target, _entity} = diaspora_target()
    activity = action(actor, "Undo", target.ap_id)
    Repo.delete!(actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish_unfollow(activity, actor, target)
      assert diaspora_messages() == []
    end)
  end

  test "active diaspora publication retains normal envelope delivery" do
    actor = fresh_user()
    _ = diaspora_follower(actor)
    activity = insert(:note_activity, user: actor)

    with_publishers(fn ->
      assert :ok == DiasporaPublisher.publish(activity)
      messages = diaspora_messages()

      assert Enum.any?(messages, fn {_type, xml} ->
               is_binary(xml) and String.contains?(xml, "<status_message>")
             end)

      assert Repo.get_by(DiasporaRecord, ap_activity_id: activity.id)
    end)
  end

  test "reactivated SQL authors remain eligible despite stale inactive structs" do
    actor = fresh_user()

    with_publishers(fn ->
      assert :ok ==
               Bridge.publish_actor_event(%{actor | is_active: false}, 1, [], "active", [@relay])

      assert Enum.any?(events(), &(&1["kind"] == 1))
    end)
  end

  test "new content cannot borrow an inactive cleanup marker" do
    actor = fresh_user()
    assert {:ok, _} = Identity.local_actor(actor)
    disable(actor)

    with_publishers(fn ->
      assert {:error, :inactive_user} ==
               Bridge.publish_actor_event(actor, 1, [], "new work", [@relay], cleanup: true)

      assert events() == []
    end)
  end

  test "Nostr profile publication uses current SQL display metadata" do
    actor = fresh_user()
    Repo.update!(Ecto.Changeset.change(actor, name: "Current SQL profile"))

    with_publishers(fn ->
      assert :ok == Bridge.publish_profile(actor)
      [profile] = Enum.filter(events(), &(&1["kind"] == 0))
      assert Jason.decode!(profile["content"])["display_name"] == "Current SQL profile"
    end)
  end

  test "missing persisted Nostr owners cannot mint a proxy identity" do
    actor = fresh_user()
    Repo.delete!(actor)
    assert {:error, :user_not_found} == Identity.local_actor(actor)
  end

  defp fresh_user(attrs \\ []) do
    nonce = Ecto.UUID.generate()

    # The reused isolated database retains older cohorts. Namespace all unique
    # identity columns, rather than relying on a process-local factory sequence.
    attrs =
      attrs
      |> Keyword.put_new(:ap_id, "https://local.example/users/#{nonce}")
      |> Keyword.put_new(:nickname, "protocol-#{nonce}")
      |> Keyword.put_new(:email, "protocol-#{nonce}@example.invalid")

    insert(:user, attrs)
  end

  defp disable(user), do: Repo.update!(Ecto.Changeset.change(user, is_active: false))

  defp action(actor, type, object) do
    Repo.insert!(%Activity{
      actor: actor.ap_id,
      recipients: [@public],
      local: true,
      data: %{
        "id" => Utils.generate_activity_id(),
        "type" => type,
        "actor" => actor.ap_id,
        "object" => object,
        "to" => [@public],
        "cc" => []
      }
    })
  end

  defp nostr_target do
    # NIP-17 inboxes are explicitly advertised; public relay hints are not
    # consent to receive encrypted direct messages on those relays.
    user =
      fresh_user(
        local: false,
        actor_extensions: %{
          "nostr" => %{"dm_relays" => [@relay]}
        }
      )

    pubkey = Nostr.Crypto.pubkey(String.duplicate("2", 64))

    entity =
      %Entity{}
      |> Entity.changeset(%{
        user_id: user.id,
        kind: "mirror_profile",
        pubkey: pubkey,
        relay_url: @relay
      })
      |> Repo.insert!()

    {user, entity}
  end

  defp diaspora_target do
    user = fresh_user(local: false)
    guid = Ecto.UUID.generate()

    entity =
      %DiasporaEntity{}
      |> DiasporaEntity.changeset(%{
        user_id: user.id,
        diaspora_id: "reader-#{guid}@pod.example.org",
        guid: guid,
        pod_url: @pod,
        receive_url: @pod <> "/receive/users/" <> guid,
        public_key: user.keys
      })
      |> Repo.insert!()

    {user, entity}
  end

  defp diaspora_follower(actor) do
    {user, entity} = diaspora_target()

    Repo.insert!(%FollowingRelationship{
      follower_id: user.id,
      following_id: actor.id,
      state: :follow_accept
    })

    entity
  end

  defp diaspora_record(actor) do
    activity = insert(:note_activity, user: actor)
    guid = Ecto.UUID.generate()
    author = Diaspora.diaspora_id(actor)

    record =
      %DiasporaRecord{}
      |> DiasporaRecord.changeset(%{
        guid: guid,
        author: author,
        type: "status_message",
        local: true,
        data: %{
          "type" => "status_message",
          "guid" => guid,
          "author" => author,
          "public" => "true"
        },
        raw_xml: "<status_message></status_message>",
        ap_activity_id: activity.id,
        ap_activity_uri: activity.data["id"],
        ap_object_id: activity.data["object"]
      })
      |> Repo.insert!()

    {record, activity}
  end

  defp with_publishers(operation, options \\ []) do
    parent = self()

    with_mocks [
      {RelayManager, [:passthrough],
       [
         publish: fn event, _relays ->
           if Keyword.get(options, :fail_contacts, false) and event["kind"] == 3 do
             {:error, :fixture_queue_unavailable}
           else
             send(parent, {:nostr_event, event})
             :ok
           end
         end,
         sync_now: fn ->
           send(parent, :subscription_sync)
           :ok
         end
       ]},
      {RelayHub, [:passthrough], [broadcast: fn _event -> :ok end]},
      {DiasporaProtocol, [:passthrough],
       [
         build_public_envelope: fn actor, xml ->
           send(parent, {:diaspora_message, :envelope, xml, actor.id})
           {:ok, "fixture-envelope"}
         end,
         build_private_payload: fn _envelope, _key -> {:ok, %{"fixture" => "private"}} end
       ]},
      {DiasporaDeliveryWorker, [:passthrough],
       [
         enqueue_delivery: fn url, body, content_type ->
           send(parent, {:diaspora_message, :delivery, body, {url, content_type}})
           {:ok, %Oban.Job{}}
         end
       ]}
    ] do
      operation.()
    end
  end

  defp events(acc \\ []) do
    receive do
      {:nostr_event, event} -> events([event | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp diaspora_messages(acc \\ []) do
    receive do
      {:diaspora_message, type, body, _owner_or_url} -> diaspora_messages([{type, body} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp assert_contact_withdrawal(messages) do
    assert Enum.any?(messages, fn {_type, xml} ->
             is_binary(xml) and String.contains?(xml, "<contact>") and
               String.contains?(xml, "<following>false</following>") and
               String.contains?(xml, "<sharing>false</sharing>")
           end)

    assert Enum.any?(messages, &(elem(&1, 0) == :delivery))
  end
end

# end of test/pleroma/protocol_actor_lifecycle_contract_test.exs
