# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ReplyPolicyTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ObjectValidators.ArticleNotePageValidator
  alias Pleroma.Web.ActivityPub.ReplyPolicy
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  require Pleroma.Constants

  test "a root lock closes descendants and rejects local and incoming replies" do
    author = insert(:user)
    first_replier = insert(:user)
    blocked_replier = insert(:user)

    {:ok, root} = CommonAPI.post(author, %{status: "Root"})
    {:ok, child} = CommonAPI.post(first_replier, %{status: "Child", in_reply_to_id: root.id})

    root_object = Object.normalize(root, fetch: false)
    child_object = Object.normalize(child, fetch: false)
    {:ok, _root_object} = Object.update_data(root_object, %{"commentsEnabled" => false})

    refute ReplyPolicy.open?(child_object)

    assert {:error, errors} =
             CommonAPI.post(blocked_replier, %{
               status: "Local bypass attempt",
               in_reply_to_id: child.id
             })

    assert String.contains?(errors, "discussion is locked")

    remote_replier =
      insert(:user,
        local: false,
        ap_id: "https://remote.example/users/replier",
        follower_address: "https://remote.example/users/replier/followers"
      )

    remote_reply = %{
      "id" => "https://remote.example/statuses/reply",
      "type" => "Note",
      "actor" => remote_replier.ap_id,
      "attributedTo" => remote_replier.ap_id,
      "inReplyTo" => child_object.data["id"],
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [],
      "content" => "Remote bypass attempt",
      "context" => child_object.data["context"]
    }

    changeset = ArticleNotePageValidator.cast_and_validate(remote_reply)
    refute changeset.valid?
    assert {"reply thread is locked", []} = changeset.errors[:inReplyTo]
  end

  test "a local group manager retains authority below a locked group thread" do
    owner = insert(:user)
    author = insert(:user)
    group = insert(:user, local: true, actor_type: "Group")
    {:ok, _membership} = GroupMembership.ensure_owner(group, owner)

    {:ok, root} = CommonAPI.post(author, %{status: "Group root"})
    {:ok, child} = CommonAPI.post(author, %{status: "Group child", in_reply_to_id: root.id})

    root_object = Object.normalize(root, fetch: false)

    {:ok, _root_object} =
      Object.update_data(root_object, %{
        "commentsEnabled" => false,
        "audience" => group.ap_id
      })

    assert :ok = ReplyPolicy.allowed?(child, owner)

    assert {:ok, _reply} =
             CommonAPI.post(owner, %{status: "Moderator reply", in_reply_to_id: child.id})
  end

  test "an object author retains authority to reply to their own locked object" do
    author = insert(:user, local: false)
    stranger = insert(:user, local: false)

    locked_object =
      insert(:note,
        user: author,
        data: %{
          "actor" => author.ap_id,
          "attributedTo" => author.ap_id,
          "commentsEnabled" => false,
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      )

    assert :ok = ReplyPolicy.allowed?(locked_object, author)
    assert {:error, :locked} = ReplyPolicy.allowed?(locked_object, stranger)
  end

  test "accepts a normal remote thread beyond the former 64-ancestor limit" do
    remote_actor =
      insert(:user,
        local: false,
        ap_id: "https://remote.example/users/deep-thread",
        follower_address: "https://remote.example/users/deep-thread/followers"
      )

    deepest_object =
      Enum.reduce(0..66, nil, fn index, parent ->
        insert(:note,
          user: remote_actor,
          data: %{
            "id" => "https://remote.example/statuses/deep-#{index}",
            "actor" => remote_actor.ap_id,
            "attributedTo" => remote_actor.ap_id,
            "commentsEnabled" => true,
            "inReplyTo" => parent && parent.data["id"],
            "to" => [Pleroma.Constants.as_public()],
            "cc" => []
          }
        )
      end)

    assert :ok = ReplyPolicy.allowed?(deepest_object, remote_actor)
    assert :ok = ReplyPolicy.check(deepest_object, remote_actor)

    root = Object.get_by_ap_id("https://remote.example/statuses/deep-0")
    {:ok, _root} = Object.update_data(root, %{"commentsEnabled" => false})
    stranger = insert(:user)
    assert {:error, :locked} = ReplyPolicy.check(deepest_object, stranger)
  end

  test "reports a cycle separately while retaining the fail-closed compatibility API" do
    author = insert(:user)
    object = insert(:note, user: author)
    {:ok, object} = Object.update_data(object, %{"inReplyTo" => object.data["id"]})

    assert {:error, :cycle} = ReplyPolicy.check(object, author)
    assert {:error, :locked} = ReplyPolicy.allowed?(object, author)
    refute ReplyPolicy.open?(object)
  end

  test "bounds cached ancestor work and identifies budget exhaustion" do
    author = insert(:user)

    deepest =
      Enum.reduce(0..257, nil, fn _index, parent ->
        insert(:note,
          user: author,
          data: %{"inReplyTo" => parent && parent.data["id"]}
        )
      end)

    assert {:error, :maximum_depth} = ReplyPolicy.check(deepest, author)
    assert {:error, :locked} = ReplyPolicy.allowed?(deepest, author)
  end
end

# end of test/pleroma/web/activity_pub/reply_policy_test.exs
