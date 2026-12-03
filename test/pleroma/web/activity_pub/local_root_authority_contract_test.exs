# Unfathomably BE
#
# File: test/pleroma/web/activity_pub/local_root_authority_contract_test.exs
# Purpose: Qualify local root/collection authority and rejected-write rollback.
# Responsibilities: Exercise real SQL, C2S actions and explicit moderator roles.
# This file intentionally does NOT contact peers or create production content.

defmodule Pleroma.Web.ActivityPub.LocalRootAuthorityContractTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Utils

  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([:instance, :federating], false)
    clear_config([Pleroma.Nostr, :enabled], false)
    clear_config([Pleroma.ATProto, :enabled], false)
    clear_config([Pleroma.Diaspora, :enabled], false)
    clear_config([:instance, :max_pinned_statuses], 10)
    :ok
  end

  test "a same-host local stranger cannot lock another account's root" do
    actor = actor()
    {_activity, root} = note(actor())
    assert denied?(effect(actor, "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "owning a reply does not grant permission to lock its parent" do
    actor = actor()
    {_activity, root} = note(actor())
    {_reply, _object} = note(actor, %{"inReplyTo" => root.data["id"]})
    assert denied?(effect(actor, "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "the actual root owner can lock its post" do
    actor = actor()
    {_activity, root} = note(actor)
    assert {:ok, _, _} = effect(actor, "Lock", root.data["id"])
    assert comments_disabled?(root)
  end

  test "a same-host account cannot add to another local featured collection" do
    owner = actor()
    {_activity, root} = note(owner)
    assert denied?(effect(actor(), "Add", root.data["id"], owner.featured_address))
    assert pins(owner) == %{}
  end

  test "a same-host account cannot remove another account's pin" do
    owner = actor()
    {_activity, root} = note(owner)
    assert {:ok, _, _} = effect(owner, "Add", root.data["id"], owner.featured_address)
    before = pins(owner)
    assert denied?(effect(actor(), "Remove", root.data["id"], owner.featured_address))
    assert pins(owner) == before
  end

  test "local owners retain featured add and removal" do
    owner = actor()
    {_activity, root} = note(owner)
    assert {:ok, _, _} = effect(owner, "Add", root.data["id"], owner.featured_address)
    assert Map.has_key?(pins(owner), root.data["id"])
    assert {:ok, _, _} = effect(owner, "Remove", root.data["id"], owner.featured_address)
    refute Map.has_key?(pins(owner), root.data["id"])
  end

  test "a normal group member cannot lock the group's root" do
    {group, member, root} = group_root("user")
    assert GroupMembership.role(group, member) == "user"
    assert denied?(effect(member, "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "an explicit local group moderator can lock its root" do
    {_group, moderator, root} = group_root("moderator")
    assert {:ok, _, _} = effect(moderator, "Lock", root.data["id"])
    assert comments_disabled?(root)
  end

  test "moderating another group cannot grant authority over the stored root" do
    {managed, moderator, _other_root} = group_root("moderator")
    {_group, _member, root} = group_root("user")
    data = message(moderator, "Lock", root.data["id"]) |> Map.put("audience", managed.ap_id)
    activity = %Activity{actor: moderator.ap_id, local: true, recipients: [@public], data: data}
    assert denied?(SideEffects.handle(activity, local: true))
    refute comments_disabled?(root)
  end

  test "group membership alone cannot add a featured item" do
    {group, member, root} = group_root("user")
    assert denied?(effect(member, "Add", root.data["id"], group.featured_address))
    assert pins(group) == %{}
  end

  test "an explicit local group moderator retains pin management" do
    {group, moderator, root} = group_root("moderator")
    assert {:ok, _, _} = effect(moderator, "Add", root.data["id"], group.featured_address)
    assert Map.has_key?(pins(group), root.data["id"])
    assert {:ok, _, _} = effect(moderator, "Remove", root.data["id"], group.featured_address)
    assert pins(group) == %{}
  end

  test "banned group moderators have no root authority" do
    {group, moderator, root} = group_root("moderator")
    membership = GroupMembership.get(group, moderator)
    Repo.update!(Ecto.Changeset.change(membership, state: "banned"))
    assert denied?(effect(moderator, "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "revoked cached moderator flags cannot authorize a local lock" do
    moderator = actor(is_moderator: true)
    {_activity, root} = note(actor())
    User.set_cache(moderator)
    Repo.update!(Ecto.Changeset.change(moderator, is_moderator: false))
    assert denied?(effect(moderator, "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "disabled delegated moderators cannot lock group roots" do
    {_group, moderator, root} = group_root("moderator")
    Repo.update!(Ecto.Changeset.change(moderator, is_active: false))
    assert denied?(effect(moderator, "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "remote-only legacy same-origin lock handling is unchanged" do
    author = actor(local: false, ap_id: remote_id("author"))
    editor = actor(local: false, ap_id: remote_id("editor"))
    {_activity, root} = note(author)
    assert {:ok, _, _} = effect(editor, "Lock", root.data["id"], nil, false)
    assert comments_disabled?(root)
  end

  test "unrelated remote locks retain their compatibility acknowledgement" do
    author = actor(local: false, ap_id: remote_id("author"))

    editor =
      actor(local: false, ap_id: "https://unrelated.example/actor/" <> Ecto.UUID.generate())

    {_activity, root} = note(author)
    assert {:ok, _, _} = effect(editor, "Lock", root.data["id"], nil, false)
    refute comments_disabled?(root)
  end

  test "actorless local roots do not grant same-host authority" do
    {_activity, root} = note(actor())
    {:ok, root} = Object.update_data(root, %{"actor" => nil, "attributedTo" => nil})
    assert denied?(effect(actor(), "Lock", root.data["id"]))
    refute comments_disabled?(root)
  end

  test "a denied local pipeline lock leaves no persisted activity" do
    editor = actor()
    {_activity, root} = note(actor())
    data = message(editor, "Lock", root.data["id"])
    before = counts()

    assert {:error, {:client_mutation_denied, :unauthorized_lock_actor}} =
             Pipeline.common_pipeline(data, local: true)

    assert counts() == before
    refute Activity.get_by_ap_id(data["id"])
    refute comments_disabled?(root)
  end

  test "C2S denied locks return forbidden without storing an envelope" do
    editor = actor()
    {_activity, root} = note(actor())
    before = counts()
    assert request(editor, message(editor, "Lock", root.data["id"])).status == 403
    assert counts() == before
    refute comments_disabled?(root)
  end

  test "C2S denied featured adds return forbidden and leave pins unchanged" do
    owner = actor()
    editor = actor()
    {_activity, root} = note(owner)
    before = counts()

    assert request(editor, message(editor, "Add", root.data["id"], owner.featured_address)).status ==
             403

    assert counts() == before
    assert pins(owner) == %{}
  end

  test "C2S cannot impersonate a shared group by supplying an actor" do
    {group, member, root} = group_root("user")
    data = message(member, "Lock", root.data["id"]) |> Map.put("actor", group.ap_id)
    assert request(member, data).status == 403
    refute comments_disabled?(root)
  end

  test "C2S owners retain deletion of their own posts" do
    owner = actor()
    {_activity, root} = note(owner)
    assert request(owner, message(owner, "Delete", root.data["id"])).status == 201
    assert Object.get_by_ap_id(root.data["id"]).data["type"] == "Tombstone"
  end

  test "C2S reply ownership cannot authorize deletion of the foreign root" do
    editor = actor()
    {_activity, root} = note(actor())
    {_reply, _object} = note(editor, %{"inReplyTo" => root.data["id"]})
    assert request(editor, message(editor, "Delete", root.data["id"])).status == 403
    assert Object.get_by_ap_id(root.data["id"]).data["type"] == "Note"
  end

  test "C2S owners can remove their replies without removing the root" do
    owner = actor()
    {_activity, root} = note(actor())
    {_reply, object} = note(owner, %{"inReplyTo" => root.data["id"]})
    assert request(owner, message(owner, "Delete", object.data["id"])).status == 201
    assert Object.get_by_ap_id(object.data["id"]).data["type"] == "Tombstone"
    assert Object.get_by_ap_id(root.data["id"]).data["type"] == "Note"
  end

  test "C2S explicit group moderators use the central delete policy" do
    {_group, moderator, root} = group_root("moderator")
    assert request(moderator, message(moderator, "Delete", root.data["id"])).status == 201
    assert Object.get_by_ap_id(root.data["id"]).data["type"] == "Tombstone"
  end

  test "C2S moderator flags cannot bypass configured message capabilities" do
    clear_config([:instance, :moderator_privileges], [])
    moderator = actor(is_moderator: true)
    {_activity, root} = note(actor())
    assert request(moderator, message(moderator, "Delete", root.data["id"])).status == 403
    assert Object.get_by_ap_id(root.data["id"]).data["type"] == "Note"
  end

  test "C2S reply editors cannot update the foreign root" do
    editor = actor()
    {_activity, root} = note(actor())
    {_reply, _object} = note(editor, %{"inReplyTo" => root.data["id"]})
    incoming = Map.merge(root.data, %{"actor" => editor.ap_id, "content" => "claimed"})
    assert request(editor, message(editor, "Update", incoming)).status == 400
    assert Object.get_by_ap_id(root.data["id"]).data["content"] == root.data["content"]
  end

  test "C2S cannot undo another actor's Lock" do
    owner = actor()
    editor = actor()
    {_activity, root} = note(owner)
    lock = saved_action(owner, "Lock", root.data["id"])
    {:ok, _root} = Object.update_data(root, %{"commentsEnabled" => false})
    assert request(editor, message(editor, "Undo", lock.data["id"])).status == 403
    assert comments_disabled?(root)
  end

  test "C2S can undo its own Lock using original activity ownership" do
    owner = actor()
    {_activity, root} = note(owner)
    lock = saved_action(owner, "Lock", root.data["id"])
    {:ok, _root} = Object.update_data(root, %{"commentsEnabled" => false})
    assert request(owner, message(owner, "Undo", lock.data["id"])).status == 201
    refute comments_disabled?(root)
  end

  test "unsupported local collection writes do not leave successful envelopes" do
    owner = actor()
    {_activity, root} = note(owner)
    # The validator recognizes group-shaped collection URLs for compatibility;
    # no actual local collection owner can authorize this unknown destination.
    data = message(owner, "Add", root.data["id"], owner.ap_id <> "/moderators")
    before = counts()
    result = request(owner, data)
    assert result.status in [400, 403]
    assert counts() == before
  end

  defp actor(attrs \\ []) do
    nonce = Ecto.UUID.generate()
    name = "root-" <> nonce
    ap_id = Keyword.get(attrs, :ap_id, Pleroma.Web.Endpoint.url() <> "/users/" <> name)

    attrs =
      attrs
      |> Keyword.put_new(:nickname, name)
      |> Keyword.put_new(:email, name <> "@example.invalid")
      |> Keyword.put_new(:ap_id, ap_id)
      |> Keyword.put_new(:featured_address, ap_id <> "/collections/featured")
      |> Keyword.put_new(:follower_address, ap_id <> "/followers")
      |> Keyword.put_new(:following_address, ap_id <> "/following")

    insert(:user, attrs)
  end

  defp note(owner, changes \\ %{}) do
    activity = insert(:note_activity, user: owner)
    object = Object.get_by_ap_id(activity.data["object"])

    changes =
      Map.put_new(
        changes,
        "context",
        Pleroma.Web.Endpoint.url() <> "/contexts/" <> Ecto.UUID.generate()
      )

    {:ok, object} = Object.update_data(object, changes)
    {activity, object}
  end

  defp group_root(role) do
    group = actor(actor_type: "Group")
    member = actor()

    %GroupMembership{}
    |> GroupMembership.changeset(%{
      group_id: group.id,
      account_id: member.id,
      role: role,
      state: "active"
    })
    |> Repo.insert!()

    {_activity, root} = note(actor(), %{"audience" => group.ap_id})
    {group, member, root}
  end

  defp message(actor, type, object, target \\ nil) do
    %{
      "id" => Utils.generate_activity_id(),
      "type" => type,
      "actor" => actor.ap_id,
      "object" => object,
      "to" => [@public],
      "cc" => []
    }
    |> then(fn data -> if target, do: Map.put(data, "target", target), else: data end)
  end

  defp effect(actor, type, object, target \\ nil, local \\ true) do
    SideEffects.handle(
      %Activity{
        actor: actor.ap_id,
        local: local,
        recipients: [@public],
        data: message(actor, type, object, target)
      },
      local: local
    )
  end

  defp saved_action(actor, type, object) do
    Repo.insert!(%Activity{
      actor: actor.ap_id,
      local: true,
      recipients: [@public],
      data: message(actor, type, object)
    })
  end

  defp request(actor, data) do
    conn =
      Plug.Test.conn(:post, "/users/#{actor.nickname}/outbox")
      |> Plug.Conn.assign(:user, actor)
      |> Phoenix.Controller.put_view(Pleroma.Web.MastodonAPI.StatusView)
      |> Phoenix.Controller.put_format("json")

    ActivityPubController.update_outbox(conn, Map.put(data, "nickname", actor.nickname))
  end

  defp denied?(result), do: match?({:error, {:client_mutation_denied, _}}, result)
  defp pins(actor), do: User.get_by_id(actor.id).pinned_objects

  defp comments_disabled?(object),
    do: Object.get_by_ap_id(object.data["id"]).data["commentsEnabled"] == false

  defp counts, do: {Repo.aggregate(Activity, :count, :id), Repo.aggregate(Oban.Job, :count, :id)}
  defp remote_id(label), do: "https://remote.example/actors/#{label}/" <> Ecto.UUID.generate()
end

# end of test/pleroma/web/activity_pub/local_root_authority_contract_test.exs
