# Pleroma: A lightweight social networking server
# Copyright © 2017-2021 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.CommonAPI.ActivityDraftTest do
  use Pleroma.DataCase

  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.ActivityDraft

  import Pleroma.Factory

  describe "create/2 for group posts" do
    test "uses Page for top-level group roots" do
      user = insert(:user)
      group = insert(:user, actor_type: "Group")

      assert {:ok, draft} =
               ActivityDraft.create(user, %{
                 status: "This is the body that should federate as a group post.",
                 spoiler_text: "A Lemmy-style thread title",
                 group_id: group.id,
                 visibility: "public"
               })

      assert draft.object["type"] == "Page"
      assert draft.object["name"] == "A Lemmy-style thread title"
      assert draft.object["summary"] == "A Lemmy-style thread title"
      assert draft.object["content"] =~ "This is the body"
      assert draft.object["audience"] == group.ap_id
      refute Map.has_key?(draft.object, "inReplyTo")
    end

    test "keeps group replies as Notes" do
      user = insert(:user)
      group = insert(:user, actor_type: "Group")

      {:ok, root} =
        CommonAPI.post(user, %{
          status: "A root post",
          spoiler_text: "Root title",
          group_id: group.id,
          visibility: "public"
        })

      assert root.object.data["type"] == "Page"
      assert root.object.data["name"] == "Root title"

      assert {:ok, draft} =
               ActivityDraft.create(user, %{
                 status: "A reply that should remain a comment.",
                 group_id: group.id,
                 in_reply_to_status_id: root.id,
                 visibility: "public"
               })

      assert draft.object["type"] == "Note"
      assert draft.object["audience"] == group.ap_id
      assert draft.object["inReplyTo"] == root.object.data["id"]
      refute Map.has_key?(draft.object, "name")
    end

    test "targets an advertised remote group wall" do
      user = insert(:user)

      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          actor_extensions: %{
            "wall" => "https://smithereen.example/groups/1/wall",
            "featureState" => %{"wall" => "sm:Open"}
          }
        )

      assert {:ok, draft} =
               ActivityDraft.create(user, %{
                 status: "A post for the advertised wall",
                 group_id: group.id,
                 visibility: "public"
               })

      assert draft.object["target"] == %{
               "id" => "https://smithereen.example/groups/1/wall",
               "type" => "Collection",
               "attributedTo" => group.ap_id
             }
    end

    test "links an authoritative BoardTopic and targets replies to it" do
      author = insert(:user)

      group =
        insert(:user,
          actor_type: "Group",
          ap_id: "https://smithereen.example/groups/1",
          local: false
        )

      {:ok, root} = CommonAPI.post(author, %{status: "A board opening note"})

      opener_data =
        root.object.data
        |> Map.put("type", "Note")
        |> Map.put("target", group.ap_id)
        |> Map.update("to", [group.ap_id], &Enum.uniq([group.ap_id | List.wrap(&1)]))

      assert {:ok, _opener} =
               root.object
               |> Pleroma.Object.change(%{data: opener_data})
               |> Pleroma.Object.update_and_set_cache()

      topic_id = "https://smithereen.example/topics/1"

      assert {:ok, topic} =
               Pleroma.Object.create(%{
                 "attributedTo" => group.ap_id,
                 "author" => author.ap_id,
                 "firstComment" => root.object.data["id"],
                 "id" => topic_id,
                 "name" => "A board topic",
                 "type" => "BoardTopic"
               })

      assert {:ok, ^topic, []} =
               Pleroma.Web.ActivityPub.SpecializedSideEffects.handle(topic, [])

      linked_opener = Pleroma.Object.get_by_ap_id(root.object.data["id"])

      assert linked_opener.data["target"] == %{
               "attributedTo" => group.ap_id,
               "id" => topic_id,
               "type" => "BoardTopic"
             }

      assert group.ap_id in linked_opener.data["to"]

      assert {:ok, draft} =
               ActivityDraft.create(author, %{
                 status: "A reply that belongs to the board",
                 in_reply_to_status_id: root.id,
                 visibility: "public"
               })

      assert draft.object["target"] == %{
               "attributedTo" => group.ap_id,
               "id" => topic_id,
               "type" => "BoardTopic"
             }
    end

    test "inherits the canonical group when an ordinary client replies without group_id" do
      author = insert(:user)
      replier = insert(:user)
      group = insert(:user, actor_type: "Group", local: false)

      {:ok, root} =
        CommonAPI.post(author, %{
          status: "A remote group root",
          group_id: group.ap_id,
          visibility: "public"
        })

      assert {:ok, draft} =
               ActivityDraft.create(replier, %{
                 status: "A client reply without Unfathomably group fields",
                 in_reply_to_status_id: root.id,
                 visibility: "public"
               })

      assert draft.object["audience"] == group.ap_id
      assert draft.object["inReplyTo"] == root.object.data["id"]
      assert group.ap_id in Enum.uniq(draft.to ++ draft.cc)

      assert {:ok, reply} =
               CommonAPI.post(replier, %{
                 status: "The persisted client reply",
                 in_reply_to_status_id: root.id,
                 visibility: "public"
               })

      assert reply.object.data["audience"] == group.ap_id
      assert reply.data["audience"] == group.ap_id
      assert group.ap_id in reply.recipients
    end

    test "rejects a malformed group id without invoking the FlakeId decoder" do
      user = insert(:user)

      assert {:error, "Group target was not found"} =
               ActivityDraft.create(user, %{
                 status: "A post with an invalid group target",
                 group_id: "000001a0-c178-d7f4-69aa-b06c520b0000",
                 visibility: "public"
               })
    end
  end

  test "create/2 with a quote post" do
    user = insert(:user)
    another_user = insert(:user)

    {:ok, direct} = CommonAPI.post(user, %{status: ".", visibility: "direct"})
    {:ok, private} = CommonAPI.post(user, %{status: ".", visibility: "private"})
    {:ok, unlisted} = CommonAPI.post(user, %{status: ".", visibility: "unlisted"})
    {:ok, local} = CommonAPI.post(user, %{status: ".", visibility: "local"})
    {:ok, public} = CommonAPI.post(user, %{status: ".", visibility: "public"})

    {:error, _} = ActivityDraft.create(user, %{status: "nice", quote_id: direct.id})
    {:ok, _} = ActivityDraft.create(user, %{status: "nice", quote_id: private.id})
    {:error, _} = ActivityDraft.create(another_user, %{status: "nice", quote_id: private.id})
    {:ok, _} = ActivityDraft.create(user, %{status: "nice", quote_id: unlisted.id})
    {:error, _} = ActivityDraft.create(another_user, %{status: "nice", quote_id: unlisted.id})
    {:ok, _} = ActivityDraft.create(user, %{status: "nice", quote_id: local.id})
    {:ok, _} = ActivityDraft.create(another_user, %{status: "nice", quote_id: local.id})
    {:ok, _} = ActivityDraft.create(user, %{status: "nice", quote_id: public.id})
    {:ok, _} = ActivityDraft.create(another_user, %{status: "nice", quote_id: public.id})
  end
end
