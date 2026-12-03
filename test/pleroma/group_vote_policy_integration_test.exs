# Project: Unfathomably backend
# File: test/pleroma/group_vote_policy_integration_test.exs
# Purpose: Protect the local API path for Lemmy-compatible group vote policies.
# Responsibilities:
#   - prove restricted votes are rejected before persistence
#   - prove existing votes remain undoable after a policy change
# This file does not test remote HTTP delivery or frontend rendering.

defmodule Pleroma.GroupVotePolicyIntegrationTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.GroupVotePolicy
  alias Pleroma.GroupVoteSettings
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.CommonAPI

  test "local API rejects post likes from non-members when votes require subscription" do
    group = insert(:user, actor_type: "Group", local: true)
    author = insert(:user)
    voter = insert(:user)
    post = insert_group_addressed_post(author, group)

    assert {:ok, _settings} =
             GroupVoteSettings.update(group, %{"post_upvotes" => "subscribed"})

    assert {:error, _reason} = CommonAPI.favorite(voter, post.id)

    object = Object.get_by_ap_id(post.data["object"])
    refute Utils.get_existing_like(voter.ap_id, object)
  end

  test "a voter can undo an existing like after moderators disable new likes" do
    group = insert(:user, actor_type: "Group", local: true)
    author = insert(:user)
    voter = insert(:user)
    post = insert_group_addressed_post(author, group)

    assert {:ok, _like} = CommonAPI.favorite(voter, post.id)

    assert {:ok, _settings} =
             GroupVoteSettings.update(group, %{"post_upvotes" => "disabled"})

    assert {:ok, _undo} = CommonAPI.unfavorite(post.id, voter)

    object = Object.get_by_ap_id(post.data["object"])
    refute Utils.get_existing_like(voter.ap_id, object)
  end

  test "a normalized ActivityPub Dislike obeys the group's downvote policy" do
    group = insert(:user, actor_type: "Group", local: true)
    author = insert(:user)
    voter = insert(:user, local: false)
    post = insert_group_addressed_post(author, group)

    assert {:ok, _settings} =
             GroupVoteSettings.update(group, %{"post_downvotes" => "disabled"})

    object = Object.get_by_ap_id(post.data["object"])

    dislike = %{
      "type" => "EmojiReact",
      "content" => "👎",
      "actor" => voter.ap_id,
      "object" => object.data["id"]
    }

    assert {:reject, {:group_vote_restricted, group_ap_id}} =
             GroupVotePolicy.check_activity(dislike,
               activity_actor: voter,
               object_data: object.data
             )

    assert group_ap_id == group.ap_id
  end

  defp insert_group_addressed_post(author, group) do
    {:ok, post} = CommonAPI.post(author, %{status: "group voting policy test"})
    object = Object.get_by_ap_id(post.data["object"])

    recipients =
      object.data
      |> Map.get("to", [])
      |> List.wrap()
      |> Kernel.++([group.ap_id])
      |> Enum.uniq()

    object
    |> Ecto.Changeset.change(data: Map.put(object.data, "to", recipients))
    |> Repo.update!()

    post
  end
end

# end of test/pleroma/group_vote_policy_integration_test.exs
