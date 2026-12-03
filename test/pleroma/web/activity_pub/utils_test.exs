# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.UtilsTest do
  use Pleroma.DataCase, async: true
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.AdminAPI.AccountView
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  require Pleroma.Constants

  describe "fetch the latest Follow" do
    test "fetches the latest Follow activity" do
      %Activity{data: %{"type" => "Follow"}} = activity = insert(:follow_activity)
      follower = User.get_cached_by_ap_id(activity.data["actor"])
      followed = User.get_cached_by_ap_id(activity.data["object"])

      assert activity == Utils.fetch_latest_follow(follower, followed)
    end
  end

  describe "determine_explicit_mentions()" do
    test "works with an object that has mentions" do
      object = %{
        "tag" => [
          %{
            "type" => "Mention",
            "href" => "https://example.com/~alyssa",
            "name" => "Alyssa P. Hacker"
          }
        ]
      }

      assert Utils.determine_explicit_mentions(object) == ["https://example.com/~alyssa"]
    end

    test "works with an object that does not have mentions" do
      object = %{
        "tag" => [
          %{"type" => "Hashtag", "href" => "https://example.com/tag/2hu", "name" => "2hu"}
        ]
      }

      assert Utils.determine_explicit_mentions(object) == []
    end

    test "works with an object that has mentions and other tags" do
      object = %{
        "tag" => [
          %{
            "type" => "Mention",
            "href" => "https://example.com/~alyssa",
            "name" => "Alyssa P. Hacker"
          },
          %{"type" => "Hashtag", "href" => "https://example.com/tag/2hu", "name" => "2hu"}
        ]
      }

      assert Utils.determine_explicit_mentions(object) == ["https://example.com/~alyssa"]
    end

    test "works with an object that has no tags" do
      object = %{}

      assert Utils.determine_explicit_mentions(object) == []
    end

    test "works with an object that has only IR tags" do
      object = %{"tag" => ["2hu"]}

      assert Utils.determine_explicit_mentions(object) == []
    end

    test "works with an object has tags as map" do
      object = %{
        "tag" => %{
          "type" => "Mention",
          "href" => "https://example.com/~alyssa",
          "name" => "Alyssa P. Hacker"
        }
      }

      assert Utils.determine_explicit_mentions(object) == ["https://example.com/~alyssa"]
    end
  end

  describe "maybe_handle_group_posts/1" do
    test "repeats public posts into local groups addressed through audience" do
      poster = insert(:user)
      group = insert(:user, actor_type: "Group")

      object =
        insert(:note,
          user: poster,
          data: %{
            "audience" => group.ap_id,
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      activity =
        insert(:note_activity,
          user: poster,
          note: object,
          data_attrs: %{
            "audience" => group.ap_id,
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      assert :ok = Utils.maybe_handle_group_posts(activity)
      assert Utils.get_existing_announce(group.ap_id, object)
    end

    test "repeats public posts into local groups addressed through attributedTo group objects" do
      poster = insert(:user)
      group = insert(:user, actor_type: "Group")

      object =
        insert(:note,
          user: poster,
          data: %{
            "attributedTo" => [
              poster.ap_id,
              %{"type" => "Group", "id" => group.ap_id}
            ],
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      activity =
        insert(:note_activity,
          user: poster,
          note: object,
          data_attrs: %{
            "object" => object.data,
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      assert :ok = Utils.maybe_handle_group_posts(activity)
      assert Utils.get_existing_announce(group.ap_id, object)
    end
  end

  describe "make_like_data" do
    setup do
      user = insert(:user)
      other_user = insert(:user)
      third_user = insert(:user)
      [user: user, other_user: other_user, third_user: third_user]
    end

    test "addresses actor's follower address if the activity is public", %{
      user: user,
      other_user: other_user,
      third_user: third_user
    } do
      expected_to = Enum.sort([user.ap_id, other_user.follower_address])
      expected_cc = Enum.sort(["https://www.w3.org/ns/activitystreams#Public", third_user.ap_id])

      {:ok, activity} =
        CommonAPI.post(user, %{
          status:
            "hey @#{other_user.nickname}, @#{third_user.nickname} how about beering together this weekend?"
        })

      %{"to" => to, "cc" => cc} = Utils.make_like_data(other_user, activity, nil)
      assert Enum.sort(to) == expected_to
      assert Enum.sort(cc) == expected_cc
    end

    test "does not adress actor's follower address if the activity is not public", %{
      user: user,
      other_user: other_user,
      third_user: third_user
    } do
      expected_to = Enum.sort([user.ap_id])
      expected_cc = [third_user.ap_id]

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "@#{other_user.nickname} @#{third_user.nickname} bought a new swimsuit!",
          visibility: "private"
        })

      %{"to" => to, "cc" => cc} = Utils.make_like_data(other_user, activity, nil)
      assert Enum.sort(to) == expected_to
      assert Enum.sort(cc) == expected_cc
    end

    test "normalizes malformed object addressing", %{other_user: other_user} do
      public = Pleroma.Constants.as_public()
      remote_actor = "https://remote.example/users/missing"

      object = %Object{
        data: %{
          "id" => "https://remote.example/objects/bad-like-target",
          "actor" => remote_actor,
          "type" => "Note",
          "to" => [public, nil, %{"id" => "https://ignored.example/users/alice"}],
          "cc" => %{"bad" => "shape"}
        }
      }

      %{"to" => to, "cc" => cc} = Utils.make_like_data(other_user, object, nil)

      assert Enum.sort(to) == Enum.sort([other_user.follower_address, remote_actor])
      assert cc == [public]
    end
  end

  describe "make_json_ld_header/1" do
    test "makes jsonld header" do
      assert %{
               "@context" => [
                 "https://www.w3.org/ns/activitystreams",
                 "https://w3id.org/security/v1",
                 context
               ]
             } = Utils.make_json_ld_header()

      assert context["litepub"] == "http://litepub.social/ns#"
      assert context["sc"] == "http://schema.org#"
      assert context["PhotoAlbum"] == "sm:PhotoAlbum"
      assert context["BoardTopic"] == "sm:BoardTopic"
      assert context["TopicCreationRequest"] == "sm:TopicCreationRequest"
      assert context["viewPrivacy"] == "sm:viewPrivacy"
      assert context["commentPrivacy"] == "sm:commentPrivacy"
      assert context["allowedTo"] == "sm:allowedTo"
      assert context["except"] == "sm:except"

      refute "http://localhost:4001/schemas/litepub-0.1.jsonld" in Utils.make_json_ld_header()[
               "@context"
             ]
    end

    test "includes language if specified" do
      assert %{
               "@context" => [
                 "https://www.w3.org/ns/activitystreams",
                 "https://w3id.org/security/v1",
                 context,
                 %{"@language" => "pl"}
               ]
             } = Utils.make_json_ld_header(%{"language" => "pl"})

      assert context["litepub"] == "http://litepub.social/ns#"
    end
  end

  describe "get_existing_votes" do
    test "fetches existing votes" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "How do I pronounce LaTeX?",
          poll: %{
            options: ["laytekh", "lahtekh", "latex"],
            expires_in: 20,
            multiple: true
          }
        })

      object = Object.normalize(activity, fetch: false)
      {:ok, votes, object} = CommonAPI.vote(other_user, object, [0, 1])
      assert Enum.sort(Utils.get_existing_votes(other_user.ap_id, object)) == Enum.sort(votes)
    end

    test "fetches only Create activities" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "Are we living in a society?",
          poll: %{
            options: ["yes", "no"],
            expires_in: 20
          }
        })

      object = Object.normalize(activity, fetch: false)
      {:ok, [vote], object} = CommonAPI.vote(other_user, object, [0])
      {:ok, _activity} = CommonAPI.favorite(user, activity.id)
      [fetched_vote] = Utils.get_existing_votes(other_user.ap_id, object)
      assert fetched_vote.id == vote.id
    end
  end

  describe "update_follow_state_for_all/2" do
    test "updates the state of all Follow activities with the same actor and object" do
      user = insert(:user, is_locked: true)
      follower = insert(:user)

      {:ok, _, _, follow_activity} = CommonAPI.follow(follower, user)
      {:ok, _, _, follow_activity_two} = CommonAPI.follow(follower, user)

      data =
        follow_activity_two.data
        |> Map.put("state", "accept")

      cng = Ecto.Changeset.change(follow_activity_two, data: data)

      {:ok, follow_activity_two} = Repo.update(cng)

      {:ok, follow_activity_two} =
        Utils.update_follow_state_for_all(follow_activity_two, "accept")

      assert refresh_record(follow_activity).data["state"] == "accept"
      assert refresh_record(follow_activity_two).data["state"] == "accept"
    end

    test "also updates the state of accepted follows" do
      user = insert(:user)
      follower = insert(:user)

      {:ok, _, _, follow_activity} = CommonAPI.follow(follower, user)
      {:ok, _, _, follow_activity_two} = CommonAPI.follow(follower, user)

      {:ok, follow_activity_two} =
        Utils.update_follow_state_for_all(follow_activity_two, "reject")

      assert refresh_record(follow_activity).data["state"] == "reject"
      assert refresh_record(follow_activity_two).data["state"] == "reject"
    end
  end

  describe "update_follow_state/2" do
    test "updates the state of the given follow activity" do
      user = insert(:user, is_locked: true)
      follower = insert(:user)

      {:ok, _, _, follow_activity} = CommonAPI.follow(follower, user)
      {:ok, _, _, follow_activity_two} = CommonAPI.follow(follower, user)

      data =
        follow_activity_two.data
        |> Map.put("state", "accept")

      cng = Ecto.Changeset.change(follow_activity_two, data: data)

      {:ok, follow_activity_two} = Repo.update(cng)

      {:ok, follow_activity_two} = Utils.update_follow_state(follow_activity_two, "reject")

      assert refresh_record(follow_activity).data["state"] == "pending"
      assert refresh_record(follow_activity_two).data["state"] == "reject"
    end
  end

  describe "update_element_in_object/3" do
    test "updates likes" do
      user = insert(:user)
      activity = insert(:note_activity)
      object = Object.normalize(activity, fetch: false)

      assert {:ok, updated_object} =
               Utils.update_element_in_object(
                 "like",
                 [user.ap_id],
                 object
               )

      assert updated_object.data["likes"] == [user.ap_id]
      assert updated_object.data["like_count"] == 1
    end
  end

  describe "add_like_to_object/2" do
    test "add actor to likes" do
      user = insert(:user)
      user2 = insert(:user)
      object = insert(:note)

      assert {:ok, updated_object} =
               Utils.add_like_to_object(
                 %Activity{data: %{"actor" => user.ap_id}},
                 object
               )

      assert updated_object.data["likes"] == [user.ap_id]
      assert updated_object.data["like_count"] == 1

      assert {:ok, updated_object2} =
               Utils.add_like_to_object(
                 %Activity{data: %{"actor" => user2.ap_id}},
                 updated_object
               )

      assert updated_object2.data["likes"] == [user2.ap_id, user.ap_id]
      assert updated_object2.data["like_count"] == 2
    end
  end

  describe "remove_like_from_object/2" do
    test "removes ap_id from likes" do
      user = insert(:user)
      user2 = insert(:user)
      object = insert(:note, data: %{"likes" => [user.ap_id, user2.ap_id], "like_count" => 2})

      assert {:ok, updated_object} =
               Utils.remove_like_from_object(
                 %Activity{data: %{"actor" => user.ap_id}},
                 object
               )

      assert updated_object.data["likes"] == [user2.ap_id]
      assert updated_object.data["like_count"] == 1
    end
  end

  describe "get_existing_like/2" do
    test "fetches existing like" do
      note_activity = insert(:note_activity)
      assert object = Object.normalize(note_activity, fetch: false)

      user = insert(:user)
      refute Utils.get_existing_like(user.ap_id, object)
      {:ok, like_activity} = CommonAPI.favorite(user, note_activity.id)

      assert ^like_activity = Utils.get_existing_like(user.ap_id, object)
    end
  end

  describe "get_get_existing_announce/2" do
    test "returns nil if announce not found" do
      actor = insert(:user)
      refute Utils.get_existing_announce(actor.ap_id, %{data: %{"id" => "test"}})
    end

    test "fetches existing announce" do
      note_activity = insert(:note_activity)
      assert object = Object.normalize(note_activity, fetch: false)
      actor = insert(:user)

      {:ok, announce} = CommonAPI.repeat(note_activity.id, actor)
      assert Utils.get_existing_announce(actor.ap_id, object) == announce
    end

    test "returns one activity when legacy duplicate announces exist" do
      note_activity = insert(:note_activity)
      assert object = Object.normalize(note_activity, fetch: false)
      actor = insert(:user)

      announce_data = %{
        "type" => "Announce",
        "actor" => actor.ap_id,
        "object" => object.data["id"],
        "to" => [actor.follower_address, note_activity.actor],
        "cc" => [Pleroma.Constants.as_public()],
        "context" => note_activity.data["context"]
      }

      first =
        Repo.insert!(%Activity{
          actor: actor.ap_id,
          data: announce_data,
          recipients: announce_data["to"]
        })

      second =
        Repo.insert!(%Activity{
          actor: actor.ap_id,
          data: announce_data,
          recipients: announce_data["to"]
        })

      assert existing = Utils.get_existing_announce(actor.ap_id, object)
      assert existing.id in [first.id, second.id]
    end
  end

  describe "fetch_latest_block/2" do
    test "fetches last block activities" do
      user1 = insert(:user)
      user2 = insert(:user)

      assert {:ok, %Activity{} = _} = CommonAPI.block(user1, user2)
      assert {:ok, %Activity{} = _} = CommonAPI.block(user1, user2)
      assert {:ok, %Activity{} = activity} = CommonAPI.block(user1, user2)

      assert Utils.fetch_latest_block(user1, user2) == activity
    end
  end

  describe "recipient_in_message/3" do
    test "returns true when recipient in `to`" do
      recipient = insert(:user)
      actor = insert(:user)
      assert Utils.recipient_in_message(recipient, actor, %{"to" => recipient.ap_id})

      assert Utils.recipient_in_message(
               recipient,
               actor,
               %{"to" => [recipient.ap_id], "cc" => ""}
             )
    end

    test "returns true when recipient in `cc`" do
      recipient = insert(:user)
      actor = insert(:user)
      assert Utils.recipient_in_message(recipient, actor, %{"cc" => recipient.ap_id})

      assert Utils.recipient_in_message(
               recipient,
               actor,
               %{"cc" => [recipient.ap_id], "to" => ""}
             )
    end

    test "returns true when recipient in `bto`" do
      recipient = insert(:user)
      actor = insert(:user)
      assert Utils.recipient_in_message(recipient, actor, %{"bto" => recipient.ap_id})

      assert Utils.recipient_in_message(
               recipient,
               actor,
               %{"bcc" => "", "bto" => [recipient.ap_id]}
             )
    end

    test "returns true when recipient in `bcc`" do
      recipient = insert(:user)
      actor = insert(:user)
      assert Utils.recipient_in_message(recipient, actor, %{"bcc" => recipient.ap_id})

      assert Utils.recipient_in_message(
               recipient,
               actor,
               %{"bto" => "", "bcc" => [recipient.ap_id]}
             )
    end

    test "returns true when message without addresses fields" do
      recipient = insert(:user)
      actor = insert(:user)
      assert Utils.recipient_in_message(recipient, actor, %{"bccc" => recipient.ap_id})

      assert Utils.recipient_in_message(
               recipient,
               actor,
               %{"btod" => "", "bccc" => [recipient.ap_id]}
             )
    end

    test "returns false" do
      recipient = insert(:user)
      actor = insert(:user)
      refute Utils.recipient_in_message(recipient, actor, %{"to" => "ap_id"})
    end
  end

  describe "lazy_put_activity_defaults/2" do
    test "returns map with id and published data" do
      note_activity = insert(:note_activity)
      object = Object.normalize(note_activity, fetch: false)
      res = Utils.lazy_put_activity_defaults(%{"context" => object.data["id"]})
      assert res["context"] == object.data["id"]
      assert res["id"]
      assert res["published"]
    end

    test "returns map with fake id and published data" do
      assert %{
               "context" => "pleroma:fakecontext",
               "id" => "pleroma:fakeid",
               "published" => _
             } = Utils.lazy_put_activity_defaults(%{}, true)
    end

    test "returns activity data with object" do
      note_activity = insert(:note_activity)
      object = Object.normalize(note_activity, fetch: false)

      res =
        Utils.lazy_put_activity_defaults(%{
          "context" => object.data["id"],
          "object" => %{}
        })

      assert res["context"] == object.data["id"]
      assert res["id"]
      assert res["published"]
      assert res["object"]["id"]
      assert res["object"]["published"]
      assert res["object"]["context"] == object.data["id"]
    end
  end

  describe "make_flag_data" do
    test "returns empty map when params is invalid" do
      assert Utils.make_flag_data(%{}, %{}) == %{}
    end

    test "returns map with Flag object" do
      reporter = insert(:user)
      target_account = insert(:user)
      {:ok, activity} = CommonAPI.post(target_account, %{status: "foobar"})
      context = Utils.generate_context_id()
      content = "foobar"

      target_ap_id = target_account.ap_id
      object_ap_id = activity.object.data["id"]

      res =
        Utils.make_flag_data(
          %{
            actor: reporter,
            context: context,
            account: target_account,
            statuses: [%{"id" => activity.data["id"]}],
            content: content
          },
          %{}
        )

      note_obj = %{
        "type" => "Note",
        "id" => object_ap_id,
        "content" => content,
        "published" => activity.object.data["published"],
        "actor" =>
          AccountView.render("show.json", %{user: target_account, skip_visibility_check: true})
      }

      assert %{
               "type" => "Flag",
               "content" => ^content,
               "context" => ^context,
               "object" => [^target_ap_id, ^note_obj],
               "state" => "open"
             } = res
    end

    test "returns map with Flag object with a non-Create Activity" do
      reporter = insert(:user)
      posting_account = insert(:user)
      target_account = insert(:user)

      {:ok, activity} = CommonAPI.post(posting_account, %{status: "foobar"})
      {:ok, like} = CommonAPI.favorite(target_account, activity.id)
      context = Utils.generate_context_id()
      content = "foobar"

      target_ap_id = target_account.ap_id
      object_ap_id = activity.object.data["id"]

      res =
        Utils.make_flag_data(
          %{
            actor: reporter,
            context: context,
            account: target_account,
            statuses: [%{"id" => like.data["id"]}],
            content: content
          },
          %{}
        )

      note_obj = %{
        "type" => "Note",
        "id" => object_ap_id,
        "content" => content,
        "published" => activity.object.data["published"],
        "actor" =>
          AccountView.render("show.json", %{user: posting_account, skip_visibility_check: true})
      }

      assert %{
               "type" => "Flag",
               "content" => ^content,
               "context" => ^context,
               "object" => [^target_ap_id, ^note_obj],
               "state" => "open"
             } = res
    end

    test "uses attributedTo authority for a native object without actor" do
      reporter = insert(:user)

      target_account =
        insert(:user,
          local: false,
          ap_id: "https://activitypods.example/alice",
          follower_address: "https://activitypods.example/alice/followers"
        )

      {:ok, object} =
        Object.create(%{
          "id" => "https://activitypods.example/alice/data/project-1",
          "type" => "pair:Project",
          "attributedTo" => target_account.ap_id,
          "content" => "Native ActivityPods coordination state"
        })

      res =
        Utils.make_flag_data(
          %{
            actor: reporter,
            context: Utils.generate_context_id(),
            account: target_account,
            statuses: [object],
            content: "Report the native project"
          },
          %{}
        )

      assert [target_ap_id, reported_object] = res["object"]
      assert target_ap_id == target_account.ap_id
      assert reported_object["id"] == object.data["id"]

      assert reported_object["actor"] ==
               AccountView.render("show.json", %{
                 user: target_account,
                 skip_visibility_check: true
               })
    end
  end

  describe "strip_report_status_data/1" do
    test "reduces reported statuses to ActivityPub object ids" do
      reporter = insert(:user)
      target_account = insert(:user)
      {:ok, activity} = CommonAPI.post(target_account, %{status: "foobar"})

      note_id = activity.object.data["id"]

      report = %Activity{
        data: %{
          "type" => "Flag",
          "actor" => reporter.ap_id,
          "object" => [
            target_account.ap_id,
            activity.object.data,
            note_id,
            %{"id" => note_id},
            nil,
            42
          ]
        }
      }

      assert {:ok, stripped} = Utils.strip_report_status_data(report)
      assert stripped.data["object"] == [target_account.ap_id, note_id, note_id, note_id]
    end
  end

  describe "add_announce_to_object/2" do
    test "adds actor to announcement" do
      user = insert(:user)
      object = insert(:note)

      activity =
        insert(:note_activity,
          data: %{
            "actor" => user.ap_id,
            "cc" => [Pleroma.Constants.as_public()]
          }
        )

      assert {:ok, updated_object} = Utils.add_announce_to_object(activity, object)
      assert updated_object.data["announcements"] == [user.ap_id]
      assert updated_object.data["announcement_count"] == 1
    end
  end

  describe "remove_announce_from_object/2" do
    test "removes actor from announcements" do
      user = insert(:user)
      user2 = insert(:user)

      object =
        insert(:note,
          data: %{"announcements" => [user.ap_id, user2.ap_id], "announcement_count" => 2}
        )

      activity = insert(:note_activity, data: %{"actor" => user.ap_id})

      assert {:ok, updated_object} = Utils.remove_announce_from_object(activity, object)
      assert updated_object.data["announcements"] == [user2.ap_id]
      assert updated_object.data["announcement_count"] == 1
    end
  end

  describe "get_cached_emoji_reactions/1" do
    test "returns the normalized data or an emtpy list" do
      object = insert(:note)
      assert Utils.get_cached_emoji_reactions(object) == []

      object = insert(:note, data: %{"reactions" => [["x", ["lain"]]]})
      assert Utils.get_cached_emoji_reactions(object) == [["x", ["lain"], nil]]

      object = insert(:note, data: %{"reactions" => %{}})
      assert Utils.get_cached_emoji_reactions(object) == []
    end
  end

  describe "add_emoji_reaction_to_object/1" do
    test "works with legacy 2-tuple format" do
      user = insert(:user)
      other_user = insert(:user)
      third_user = insert(:user)

      note =
        insert(:note,
          user: user,
          data: %{
            "reactions" => [["😿", [other_user.ap_id]]]
          }
        )

      _activity = insert(:note_activity, user: user, note: note)

      Utils.add_emoji_reaction_to_object(
        %Activity{data: %{"content" => "😿", "actor" => third_user.ap_id}},
        note
      )
    end
  end

  describe "assign_report_to_account/2" do
    test "assigns report to an account" do
      reporter = insert(:user)
      target_account = insert(:user)
      %{id: assigned_id} = insert(:user)

      {:ok, report} = CommonAPI.report(reporter, %{account_id: target_account.id})

      {:ok, report} = Utils.assign_report_to_account(report, assigned_id)

      assert %{data: %{"assigned_account" => ^assigned_id}} = report
    end
  end

  describe "add_participation_to_object/2" do
    test "add actor to participations" do
      user = insert(:user)
      user2 = insert(:user)
      object = insert(:event)

      assert {:ok, updated_object} =
               Utils.add_participation_to_object(
                 %Activity{data: %{"actor" => user.ap_id}},
                 object
               )

      assert updated_object.data["participations"] == [user.ap_id]
      assert updated_object.data["participation_count"] == 1

      assert {:ok, updated_object2} =
               Utils.add_participation_to_object(
                 %Activity{data: %{"actor" => user2.ap_id}},
                 updated_object
               )

      assert updated_object2.data["participations"] == [user2.ap_id, user.ap_id]
      assert updated_object2.data["participation_count"] == 2
    end
  end

  describe "remove_participation_from_object/2" do
    test "removes ap_id from participations" do
      user = insert(:user)
      user2 = insert(:user)

      object =
        insert(:event,
          data: %{"participations" => [user.ap_id, user2.ap_id], "participation_count" => 2}
        )

      assert {:ok, updated_object} =
               Utils.remove_participation_from_object(
                 %Activity{data: %{"actor" => user.ap_id}},
                 object
               )

      assert updated_object.data["participations"] == [user2.ap_id]
      assert updated_object.data["participation_count"] == 1
    end
  end
end
