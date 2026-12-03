# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.DeleteValidationTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.CommonAPI

  require Pleroma.Constants

  import Pleroma.Factory

  describe "deletes" do
    setup do
      user = insert(:user)
      {:ok, post_activity} = CommonAPI.post(user, %{status: "cancel me daddy"})

      {:ok, valid_post_delete, _} = Builder.delete(user, post_activity.data["object"])
      {:ok, valid_user_delete, _} = Builder.delete(user, user.ap_id)

      %{user: user, valid_post_delete: valid_post_delete, valid_user_delete: valid_user_delete}
    end

    test "it is valid for a post deletion", %{valid_post_delete: valid_post_delete} do
      {:ok, valid_post_delete, _} = ObjectValidator.validate(valid_post_delete, [])

      assert valid_post_delete["deleted_activity_id"]
    end

    test "it preserves empty summary on moderator removal deletes", %{
      valid_post_delete: valid_post_delete
    } do
      delete =
        valid_post_delete
        |> Map.put("summary", "")

      assert {:ok, delete, _} = ObjectValidator.validate(delete, [])
      assert delete["summary"] == ""
    end

    test "it is valid when the object was pruned but the Create activity remains", %{
      user: user,
      valid_post_delete: valid_post_delete
    } do
      object_id = valid_post_delete["object"]
      object = Object.get_by_ap_id(object_id)

      {:ok, _object} = Object.prune(object)
      {:ok, pruned_delete, _} = Builder.delete(user, object_id)

      assert {:ok, _delete, meta} = ObjectValidator.validate(pruned_delete, [])
      assert %{state: :pruned_object_with_create, object_id: ^object_id} = meta[:delete_target]

      other = insert(:user)
      spoofed_delete = Map.put(pruned_delete, "actor", other.ap_id)

      assert {:error, changeset} = ObjectValidator.validate(spoofed_delete, [])
      assert {:actor, {"is not allowed to modify object", []}} in changeset.errors
    end

    test "it marks a repeated delete for a tombstoned object as idempotent", %{
      valid_post_delete: valid_post_delete
    } do
      {:ok, first_delete, _meta} = Pipeline.common_pipeline(valid_post_delete, local: true)

      duplicate_delete =
        valid_post_delete
        |> Map.put("id", "#{valid_post_delete["id"]}/duplicate")

      assert {:ok, _delete, meta} = ObjectValidator.validate(duplicate_delete, [])

      assert %{state: :tombstone_duplicate, existing_delete: existing_delete} =
               meta[:delete_target]

      assert existing_delete.id == first_delete.id
    end

    test "it is invalid if the object isn't in a list of certain types", %{
      valid_post_delete: valid_post_delete
    } do
      object = Object.get_by_ap_id(valid_post_delete["object"])

      data =
        object.data
        |> Map.put("type", "Like")

      {:ok, _object} =
        object
        |> Ecto.Changeset.change(%{data: data})
        |> Object.update_and_set_cache()

      {:error, cng} = ObjectValidator.validate(valid_post_delete, [])
      assert {:object, {"object not in allowed types", []}} in cng.errors
    end

    test "it is valid for a user deletion", %{valid_user_delete: valid_user_delete} do
      assert match?({:ok, _, _}, ObjectValidator.validate(valid_user_delete, []))
    end

    test "it's invalid if the id is missing", %{valid_post_delete: valid_post_delete} do
      no_id =
        valid_post_delete
        |> Map.delete("id")

      {:error, cng} = ObjectValidator.validate(no_id, [])

      assert {:id, {"can't be blank", [validation: :required]}} in cng.errors
    end

    test "it's invalid if the object doesn't exist", %{valid_post_delete: valid_post_delete} do
      missing_object =
        valid_post_delete
        |> Map.put("object", "http://does.not/exist")

      {:error, cng} = ObjectValidator.validate(missing_object, [])

      assert {:object, {"can't find object", []}} in cng.errors
    end

    test "it accepts embedded remote tombstones as no-op deletes" do
      actor =
        insert(:user,
          local: false,
          ap_id: "https://remote-tombstone.example/users/alice",
          follower_address: "https://remote-tombstone.example/users/alice/followers"
        )

      delete = %{
        "id" => "https://remote-tombstone.example/activities/delete/1",
        "type" => "Delete",
        "actor" => actor.ap_id,
        "object" => %{
          "id" => "https://remote-tombstone.example/objects/already-gone",
          "type" => "Tombstone"
        },
        "to" => [actor.follower_address],
        "cc" => []
      }

      assert {:ok, _delete, meta} = ObjectValidator.validate(delete, [])
      assert %{state: :remote_tombstone} = meta[:delete_target]
      assert meta[:do_not_federate]
    end

    test "it rejects malformed embedded tombstones without raising", %{
      valid_post_delete: valid_post_delete
    } do
      malformed_tombstone =
        valid_post_delete
        |> Map.put("object", %{"id" => ["not", "an", "id"], "type" => "Tombstone"})

      assert {:error, cng} = ObjectValidator.validate(malformed_tombstone, [])
      refute cng.valid?
    end

    test "it rejects a different actor even on the same domain",
         %{valid_post_delete: valid_post_delete} do
      valid_user = insert(:user)

      valid_other_actor =
        valid_post_delete
        |> Map.put("actor", valid_user.ap_id)

      {:error, same_domain_changeset} = ObjectValidator.validate(valid_other_actor, [])
      assert {:actor, {"is not allowed to modify object", []}} in same_domain_changeset.errors

      invalid_other_actor =
        valid_post_delete
        |> Map.put("actor", "https://gensokyo.2hu/users/raymoo")

      {:error, cng} = ObjectValidator.validate(invalid_other_actor, [])

      assert {:actor, {"is not allowed to modify object", []}} in cng.errors
    end

    test "a remote account cannot delete another account's post on the same domain" do
      author =
        insert(:user,
          local: false,
          ap_id: "https://posts.example/users/alice",
          follower_address: "https://posts.example/users/alice/followers"
        )

      other =
        insert(:user,
          local: false,
          ap_id: "https://posts.example/users/bob",
          follower_address: "https://posts.example/users/bob/followers"
        )

      {:ok, object} =
        Object.create(%{
          "id" => "https://posts.example/objects/post-1",
          "type" => "Note",
          "actor" => author.ap_id,
          "to" => [Pleroma.Constants.as_public()],
          "cc" => [],
          "content" => "A post"
        })

      delete = %{
        "id" => "https://posts.example/activities/delete-post-1",
        "type" => "Delete",
        "actor" => other.ap_id,
        "object" => object.data["id"],
        "to" => [Pleroma.Constants.as_public()],
        "cc" => []
      }

      assert {:error, changeset} = ObjectValidator.validate(delete, [])
      assert {:actor, {"is not allowed to modify object", []}} in changeset.errors
      assert {:ok, _, _} = ObjectValidator.validate(Map.put(delete, "actor", author.ap_id), [])
    end

    test "a PeerTube channel owner can delete its Video but another same-origin account cannot" do
      owner =
        insert(:user,
          local: false,
          ap_id: "https://peertube.example/accounts/owner",
          follower_address: "https://peertube.example/accounts/owner/followers"
        )

      channel =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://peertube.example/video-channels/owner",
          follower_address: "https://peertube.example/video-channels/owner/followers",
          actor_extensions: %{"attributedTo" => [owner.ap_id]}
        )

      outsider =
        insert(:user,
          local: false,
          ap_id: "https://peertube.example/accounts/outsider",
          follower_address: "https://peertube.example/accounts/outsider/followers"
        )

      video_id = "https://peertube.example/videos/watch/video-1"

      {:ok, object} =
        Object.create(%{
          "id" => video_id,
          "type" => "Video",
          "actor" => channel.ap_id,
          "attributedTo" => channel.ap_id,
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        })

      assert object.data["id"] == video_id

      delete = %{
        "id" => "#{video_id}/delete",
        "type" => "Delete",
        "actor" => owner.ap_id,
        "object" => video_id,
        "to" => [Pleroma.Constants.as_public()],
        "cc" => []
      }

      assert {:ok, _, _} = ObjectValidator.validate(delete, [])

      assert {:error, changeset} =
               ObjectValidator.validate(Map.put(delete, "actor", outsider.ap_id), [])

      assert {:actor, {"is not allowed to modify object", []}} in changeset.errors
    end

    test "a remote account cannot delete another actor on the same domain" do
      author =
        insert(:user,
          local: false,
          ap_id: "https://actors.example/users/alice",
          follower_address: "https://actors.example/users/alice/followers"
        )

      other =
        insert(:user,
          local: false,
          ap_id: "https://actors.example/users/bob",
          follower_address: "https://actors.example/users/bob/followers"
        )

      delete = %{
        "id" => "https://actors.example/activities/delete-alice",
        "type" => "Delete",
        "actor" => other.ap_id,
        "object" => author.ap_id,
        "to" => [Pleroma.Constants.as_public()],
        "cc" => []
      }

      assert {:error, changeset} = ObjectValidator.validate(delete, [])
      assert {:actor, {"is not allowed to modify object", []}} in changeset.errors
      assert {:ok, _, _} = ObjectValidator.validate(Map.put(delete, "actor", author.ap_id), [])
    end

    test "a remote account cannot delete another account's chat message on the same domain" do
      author =
        insert(:user,
          local: false,
          ap_id: "https://chat.example/users/alice",
          follower_address: "https://chat.example/users/alice/followers"
        )

      other =
        insert(:user,
          local: false,
          ap_id: "https://chat.example/users/bob",
          follower_address: "https://chat.example/users/bob/followers"
        )

      recipient = insert(:user)

      {:ok, object} =
        Object.create(%{
          "id" => "https://chat.example/objects/message-1",
          "type" => "ChatMessage",
          "actor" => author.ap_id,
          "to" => [recipient.ap_id],
          "content" => "private message"
        })

      delete = %{
        "id" => "https://chat.example/activities/delete-message-1",
        "type" => "Delete",
        "actor" => other.ap_id,
        "object" => object.data["id"],
        "to" => [recipient.ap_id],
        "cc" => []
      }

      assert {:error, cng} = ObjectValidator.validate(delete, [])
      assert {:actor, {"is not allowed to modify object", []}} in cng.errors

      author_delete = Map.put(delete, "actor", author.ap_id)
      assert {:ok, _, _} = ObjectValidator.validate(author_delete, [])
    end

    test "it allows local group managers to remove remote group posts" do
      group = insert(:user, local: true, actor_type: "Group")
      moderator = insert(:user)

      {:ok, _membership} = GroupMembership.ensure_owner(group, moderator)

      remote_author =
        insert(:user,
          local: false,
          ap_id: "https://remote-delete.example/users/alice",
          follower_address: "https://remote-delete.example/users/alice/followers"
        )

      {:ok, object} =
        Object.create(%{
          "id" => "https://remote-delete.example/objects/group-post",
          "actor" => remote_author.ap_id,
          "type" => "Note",
          "to" => [Pleroma.Constants.as_public(), group.ap_id],
          "cc" => [],
          "audience" => group.ap_id
        })

      delete = %{
        "id" => "https://#{Pleroma.Web.Endpoint.host()}/activities/delete/group-post",
        "actor" => moderator.ap_id,
        "type" => "Delete",
        "object" => object.data["id"],
        "to" => [Pleroma.Constants.as_public()],
        "cc" => [group.ap_id],
        "audience" => group.ap_id,
        "summary" => ""
      }

      assert {:ok, delete, _meta} = ObjectValidator.validate(delete, [])
      assert delete["summary"] == ""
    end

    test "it's only valid if the actor of the object is a privileged local user",
         %{valid_post_delete: valid_post_delete} do
      clear_config([:instance, :moderator_privileges], [:messages_delete])

      user =
        insert(:user, local: true, is_moderator: true, ap_id: "https://gensokyo.2hu/users/raymoo")

      post_delete_with_moderator_actor =
        valid_post_delete
        |> Map.put("actor", user.ap_id)

      {:ok, _, meta} = ObjectValidator.validate(post_delete_with_moderator_actor, [])

      assert meta[:do_not_federate]

      clear_config([:instance, :moderator_privileges], [])

      {:error, cng} = ObjectValidator.validate(post_delete_with_moderator_actor, [])

      assert {:actor, {"is not allowed to modify object", []}} in cng.errors
    end
  end
end
