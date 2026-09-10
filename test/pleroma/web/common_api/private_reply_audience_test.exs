# Unfathomably BE: private reply audience regression tests.
# File: private_reply_audience_test.exs
# Covers local publication and remote group normalization, without live peers.

defmodule Pleroma.Web.CommonAPI.PrivateReplyAudienceTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Addressing
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI

  test "a private reply to a group post addresses only its author in both composer modes" do
    author = insert(:user)
    replier = insert(:user)
    bystander = insert(:user)
    group = insert(:user, actor_type: "Group", is_locked: false)

    {:ok, parent} =
      CommonAPI.post(author, %{
        status: "@#{bystander.nickname} public group discussion",
        group_id: group.id,
        visibility: "public"
      })

    for explicit <- [true, false] do
      params = reply_params(author, parent, explicit)
      assert {:ok, reply} = CommonAPI.post(replier, params)
      object = Object.normalize(reply, fetch: false)

      assert object.data["to"] == [author.ap_id]
      assert object.data["cc"] == []
      assert object.data["inReplyTo"] == parent.data["object"]
      assert Visibility.get_visibility(reply) == "direct"
      assert Addressing.addressed_group_ap_ids(object.data) == []
      refute group.ap_id in reply.recipients
      refute bystander.ap_id in reply.recipients
    end
  end

  test "a private reply to a followers-only post does not restore the follower audience" do
    author = insert(:user)
    replier = insert(:user)
    assert {:ok, _, _} = User.follow(replier, author)
    {:ok, parent} = CommonAPI.post(author, %{status: "Followers only", visibility: "private"})

    for explicit <- [true, false] do
      assert {:ok, reply} = CommonAPI.post(replier, reply_params(author, parent, explicit))
      object = Object.normalize(reply, fetch: false)

      assert object.data["to"] == [author.ap_id]
      assert object.data["cc"] == []
      assert Visibility.get_visibility(reply) == "direct"
      refute author.follower_address in reply.recipients
      refute replier.follower_address in reply.recipients
    end
  end

  test "narrowing a direct thread does not restore bystanders or add outsiders" do
    author = insert(:user)
    replier = insert(:user)
    bystander = insert(:user)
    outsider = insert(:user)

    {:ok, parent} =
      CommonAPI.post(author, %{
        status: "Private discussion",
        visibility: "direct",
        to: [replier.ap_id, bystander.ap_id]
      })

    params =
      author
      |> reply_params(parent, true)
      |> Map.put(:to, [author.ap_id, outsider.ap_id])

    assert {:ok, reply} = CommonAPI.post(replier, params)
    assert Object.normalize(reply, fetch: false).data["to"] == [author.ap_id]
    refute bystander.ap_id in reply.recipients
    refute outsider.ap_id in reply.recipients
  end

  test "ordinary public replies still inherit group context" do
    author = insert(:user)
    replier = insert(:user)
    group = insert(:user, actor_type: "Group", is_locked: false)
    {:ok, parent} = CommonAPI.post(author, %{status: "Group post", group_id: group.id})

    assert {:ok, reply} =
             CommonAPI.post(replier, %{status: "Public reply", in_reply_to_status_id: parent.id})

    assert group.ap_id in Addressing.addressed_group_ap_ids(Object.normalize(reply).data)
  end

  test "normalization cannot infer a private group audience from a parent or body link" do
    author = insert(:user)
    group = insert(:user, actor_type: "Group", is_locked: false)
    {:ok, parent} = CommonAPI.post(author, %{status: "Group post", group_id: group.id})

    private = %{
      "type" => "Note",
      "to" => [author.ap_id],
      "cc" => [],
      "inReplyTo" => parent.data["object"],
      "content" => ~s(<a href="#{group.ap_id}">A group link</a>)
    }

    normalized =
      private
      |> Addressing.put_replied_to_groups()
      |> Addressing.put_mentioned_groups()

    refute Map.has_key?(normalized, "audience")
    refute Map.has_key?(normalized, "pleroma_internal")

    explicitly_addressed = Map.put(private, "to", [group.ap_id])
    normalized = Addressing.put_replied_to_groups(explicitly_addressed)
    assert group.ap_id in Addressing.addressed_group_ap_ids(normalized)
  end

  defp reply_params(author, parent, explicit) do
    params = %{
      status: "Private reply",
      visibility: "direct",
      in_reply_to_status_id: parent.id
    }

    if explicit do
      Map.put(params, :to, [author.ap_id])
    else
      Map.put(params, :status, "@#{author.nickname} Private reply")
    end
  end
end

# end of private_reply_audience_test.exs
