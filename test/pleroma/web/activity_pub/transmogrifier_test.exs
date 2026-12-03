# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably ActivityPub
# File: transmogrifier_test.exs
# Purpose: Check inbound and outbound ActivityPub representation conversion.
# Responsibilities: Cover supported wire forms and resulting pipeline effects.
# Does not contact external federation peers.

defmodule Pleroma.Web.ActivityPub.TransmogrifierTest do
  use Oban.Testing, repo: Pleroma.Repo
  use Pleroma.DataCase

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.AdminAPI.AccountView
  alias Pleroma.Web.CommonAPI

  require Pleroma.Constants

  import Mock
  import Pleroma.Factory
  import ExUnit.CaptureLog

  setup_all do
    clear_config([:instance, :federating], true)
    Tesla.Mock.mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)
    :ok
  end

  setup do: clear_config([:instance, :max_remote_account_fields])

  describe "handle_incoming" do
    test "it accepts an idless Follow Undo with an embedded local actor" do
      local_user = insert(:user)
      remote_user = insert(:user, local: false)

      follow_data = %{
        "type" => "Follow",
        "id" => "https://remote.example/activities/follow",
        "actor" => remote_user.ap_id,
        "object" => local_user.ap_id
      }

      assert {:ok, _activity} = Transmogrifier.handle_incoming(follow_data)
      assert User.following?(remote_user, local_user)

      undo_data = %{
        "type" => "Undo",
        "id" => "https://remote.example/activities/undo-follow",
        "actor" => remote_user.ap_id,
        "object" => %{
          "type" => "Follow",
          "actor" => remote_user.ap_id,
          "object" => %{"id" => local_user.ap_id, "type" => "Person"}
        }
      }

      assert {:ok, _activity} = Transmogrifier.handle_incoming(undo_data)
      refute User.following?(remote_user, local_user)
    end

    test "it rejects a Follow Undo whose embedded actor disagrees with the Undo actor" do
      local_user = insert(:user)
      remote_user = insert(:user, local: false)

      follow_data = %{
        "type" => "Follow",
        "id" => "https://remote.example/activities/follow",
        "actor" => remote_user.ap_id,
        "object" => local_user.ap_id
      }

      assert {:ok, _activity} = Transmogrifier.handle_incoming(follow_data)

      undo_data = %{
        "type" => "Undo",
        "id" => "https://remote.example/activities/undo-follow",
        "actor" => remote_user.ap_id,
        "object" => %{
          "type" => "Follow",
          "actor" => "https://attacker.example/users/attacker",
          "object" => %{"id" => local_user.ap_id, "type" => "Person"}
        }
      }

      assert :error = Transmogrifier.handle_incoming(undo_data)
      assert User.following?(remote_user, local_user)
    end

    test "it works for incoming unfollows with an existing follow" do
      user = insert(:user)

      follow_data =
        File.read!("test/fixtures/mastodon-follow-activity.json")
        |> Jason.decode!()
        |> Map.put("object", user.ap_id)

      {:ok, %Activity{data: _, local: false}} = Transmogrifier.handle_incoming(follow_data)

      data =
        File.read!("test/fixtures/mastodon-unfollow-activity.json")
        |> Jason.decode!()
        |> Map.put("object", follow_data)

      {:ok, %Activity{data: data, local: false}} = Transmogrifier.handle_incoming(data)

      assert data["type"] == "Undo"
      assert data["object"]["type"] == "Follow"
      assert data["object"]["object"] == user.ap_id
      assert data["actor"] == "http://mastodon.example.org/users/admin"

      refute User.following?(User.get_cached_by_ap_id(data["actor"]), user)
    end

    test "it accepts Flag activities" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "test post"})
      object = Object.normalize(activity, fetch: false)

      note_obj = %{
        "type" => "Note",
        "id" => activity.object.data["id"],
        "content" => "test post",
        "published" => object.data["published"],
        "actor" =>
          "show.json"
          |> AccountView.render(%{user: user, skip_visibility_check: true})
          |> Jason.encode!()
          |> Jason.decode!()
      }

      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "cc" => [user.ap_id],
        "object" => [user.ap_id, activity.data["id"]],
        "type" => "Flag",
        "content" => "blocked AND reported!!!",
        "actor" => other_user.ap_id
      }

      assert {:ok, activity} = Transmogrifier.handle_incoming(message)

      assert activity.data["object"] == [user.ap_id, note_obj]
      assert activity.data["content"] == "blocked AND reported!!!"
      assert activity.data["actor"] == other_user.ap_id
      assert activity.data["cc"] == []
    end

    test "it retains a late group Announce for an existing unassociated Create" do
      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          ap_id: "https://nodebb.example/category/1"
        )

      poster =
        insert(:user,
          local: false,
          domain: "nodebb.example",
          ap_id: "https://nodebb.example/user/alice"
        )

      object =
        insert(:note,
          user: poster,
          data: %{
            "id" => "https://nodebb.example/post/1",
            "to" => [Pleroma.Constants.as_public()],
            "cc" => [],
            "attributedTo" => poster.ap_id
          }
        )

      create =
        insert(:note_activity,
          user: poster,
          note: object,
          local: false,
          data_attrs: %{
            "id" => "https://nodebb.example/activity/create/1",
            "to" => object.data["to"],
            "cc" => []
          }
        )

      announce = %{
        "id" => "https://nodebb.example/activity/announce/1",
        "type" => "Announce",
        "actor" => group.ap_id,
        "object" => Map.put(create.data, "object", object.data),
        "to" => [Pleroma.Constants.as_public()],
        "cc" => [],
        "published" => object.data["published"]
      }

      create_id = create.data["id"]

      Tesla.Mock.mock(fn
        %{method: :get, url: ^create_id} ->
          %Tesla.Env{
            status: 200,
            body: Jason.encode!(Map.put(create.data, "object", object.data)),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:ok, %Activity{data: data}} = Transmogrifier.handle_incoming(announce)
      assert data["type"] == "Announce"
      assert data["actor"] == group.ap_id
      assert data["object"] == object.data["id"]
    end

    test "it unwraps Mbin group announces around Flag activities" do
      user = insert(:user)

      reporter =
        insert(:user,
          local: false,
          ap_id: "https://mbin.example/u/reporter",
          follower_address: "https://mbin.example/u/reporter/followers"
        )

      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          ap_id: "https://mbin.example/m/main",
          follower_address: "https://mbin.example/m/main/followers"
        )

      {:ok, reported_activity} = CommonAPI.post(user, %{status: "test post"})
      object = Object.normalize(reported_activity, fetch: false)

      note_obj = %{
        "type" => "Note",
        "id" => reported_activity.object.data["id"],
        "content" => "test post",
        "published" => object.data["published"],
        "actor" =>
          "show.json"
          |> AccountView.render(%{user: user, skip_visibility_check: true})
          |> Jason.encode!()
          |> Jason.decode!()
      }

      flag = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => reporter.ap_id <> "/reports/1",
        "actor" => reporter.ap_id,
        "content" => "reported from a magazine",
        "object" => [user.ap_id, reported_activity.data["id"]],
        "to" => [user.ap_id],
        "cc" => [group.ap_id],
        "type" => "Flag"
      }

      announce = %{
        "id" => "https://mbin.example/activities/announce/flag/1",
        "actor" => group.ap_id,
        "object" => flag,
        "published" => "2026-06-24T00:00:00Z",
        "to" => [Pleroma.Constants.as_public()],
        "cc" => [group.follower_address],
        "type" => "Announce"
      }

      flag_id = flag["id"]

      Tesla.Mock.mock(fn
        %{method: :get, url: ^flag_id} ->
          %Tesla.Env{
            status: 200,
            body: Jason.encode!(flag),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        env ->
          HttpRequestMock.request(env)
      end)

      assert {:ok, activity} = Transmogrifier.handle_incoming(announce)

      assert activity.data["type"] == "Flag"
      assert activity.data["object"] == [user.ap_id, note_obj]
      assert activity.data["content"] == "reported from a magazine"
      assert activity.data["actor"] == reporter.ap_id
      assert activity.data["cc"] == []
    end

    test "it rejects Flag activities when both reporter and reported account are remote" do
      reporter = insert(:user, local: false, domain: "mastodon.cat")
      reported = insert(:user, local: false, domain: "nicecrew.digital")

      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => reporter.ap_id,
        "content" => "blocked AND reported!!!",
        "object" => [reported.ap_id, "https://nicecrew.digital/objects/report-status"],
        "type" => "Flag"
      }

      assert {:reject, reason} = Transmogrifier.handle_incoming(message)
      assert reason =~ "third-party report"
      refute "Flag" |> Pleroma.Activity.Queries.by_type() |> Pleroma.Repo.one()
    end

    test "it acknowledges View and Read activities without storing receipt state" do
      for type <- ["View", "Read"] do
        message = %{
          "id" => "https://friendica.example/activities/#{String.downcase(type)}/1",
          "actor" => "https://friendica.example/profile/alice",
          "object" => "https://social.example/objects/1",
          "type" => type
        }

        assert {:ok, :ignored} = Transmogrifier.handle_incoming(message)
        refute Activity.get_by_ap_id(message["id"])
      end
    end

    test "it records a PeerTube reply approval from the channel's advertised owner" do
      owner =
        insert(:user,
          local: false,
          ap_id: "https://peertube.example/accounts/root",
          nickname: "root@peertube.example"
        )

      channel =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://peertube.example/video-channels/example",
          nickname: "example@peertube.example",
          actor_extensions: %{"attributedTo" => [owner.ap_id]}
        )

      parent =
        insert(:note,
          user: channel,
          data: %{
            "actor" => channel.ap_id,
            "attributedTo" => channel.ap_id,
            "id" => "https://peertube.example/videos/watch/example",
            "type" => "Video"
          }
        )

      author = insert(:user)

      reply =
        insert(:note,
          user: author,
          data: %{
            "actor" => author.ap_id,
            "attributedTo" => author.ap_id,
            "id" => "#{author.ap_id}/statuses/approved-reply",
            "inReplyTo" => parent.data["id"]
          }
        )

      approval = %{
        "actor" => owner.ap_id,
        "id" => "#{parent.data["id"]}/comments/1/approve-reply",
        "inReplyTo" => parent.data["id"],
        "object" => reply.data["id"],
        "type" => "ApproveReply"
      }

      assert {:ok, :ignored} = Transmogrifier.handle_incoming(approval)
      assert {:ok, :ignored} = Transmogrifier.handle_incoming(approval)

      assert Object.get_by_ap_id(reply.data["id"]).data["replyAuthorization"] ==
               approval["id"]
    end

    test "it rejects a reply approval from an unrelated actor" do
      channel =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://peertube.example/video-channels/example",
          nickname: "example@peertube.example"
        )

      unrelated =
        insert(:user,
          local: false,
          ap_id: "https://other.example/users/moderator",
          nickname: "moderator@other.example"
        )

      parent =
        insert(:note,
          user: channel,
          data: %{
            "actor" => channel.ap_id,
            "id" => "https://peertube.example/videos/watch/example",
            "type" => "Video"
          }
        )

      author = insert(:user)

      reply =
        insert(:note,
          user: author,
          data: %{
            "actor" => author.ap_id,
            "id" => "#{author.ap_id}/statuses/unapproved-reply",
            "inReplyTo" => parent.data["id"]
          }
        )

      approval = %{
        "actor" => unrelated.ap_id,
        "id" => "https://other.example/activities/approve-reply",
        "inReplyTo" => parent.data["id"],
        "object" => reply.data["id"],
        "type" => "ApproveReply"
      }

      assert {:reject, "Invalid reply approval"} =
               Transmogrifier.handle_incoming(approval)

      refute Object.get_by_ap_id(reply.data["id"]).data["replyAuthorization"]
    end

    test "it accepts Move activities" do
      old_user = insert(:user)
      new_user = insert(:user, also_known_as: nil)

      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type" => "Move",
        "actor" => old_user.ap_id,
        "object" => old_user.ap_id,
        "target" => new_user.ap_id
      }

      assert :error = Transmogrifier.handle_incoming(message)

      {:ok, _new_user} = User.update_and_set_cache(new_user, %{also_known_as: [old_user.ap_id]})

      assert {:ok, %Activity{} = activity} = Transmogrifier.handle_incoming(message)
      assert activity.actor == old_user.ap_id
      assert activity.data["actor"] == old_user.ap_id
      assert activity.data["object"] == old_user.ap_id
      assert activity.data["target"] == new_user.ap_id
      assert activity.data["type"] == "Move"
    end

    test "an inbound Move refreshes a cached target that lacks the source alias" do
      origin = insert(:user, local: false)
      target = insert(:user, local: false, also_known_as: [])
      refreshed_target = %{target | also_known_as: [origin.ap_id]}

      message = %{
        "type" => "Move",
        "actor" => origin.ap_id,
        "object" => origin.ap_id,
        "target" => target.ap_id
      }

      with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:ok, refreshed_target} end do
        assert {:ok, %Activity{local: false}} = Transmogrifier.handle_incoming(message)
        assert called(User.fetch_by_ap_id(target.ap_id))
      end
    end

    test "an inbound remote Move transfers only opted-in local followers to a local target" do
      origin = insert(:user, local: false)
      target = insert(:user)
      following_user = insert(:user, allow_following_move: true)
      opted_out_user = insert(:user, allow_following_move: false)

      assert {:ok, _, _} = User.follow(following_user, origin)
      assert {:ok, _, _} = User.follow(opted_out_user, origin)
      assert {:ok, _target} = User.update_and_set_cache(target, %{also_known_as: [origin.ap_id]})

      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type" => "Move",
        "actor" => origin.ap_id,
        "object" => origin.ap_id,
        "target" => target.ap_id
      }

      assert {:ok, %Activity{local: false}} = Transmogrifier.handle_incoming(message)

      move_args = %{
        "op" => "move_following",
        "origin_id" => origin.id,
        "target_id" => target.id
      }

      assert_enqueued(worker: Pleroma.Workers.BackgroundWorker, args: move_args)
      assert :ok = Pleroma.Workers.BackgroundWorker.perform(%Oban.Job{args: move_args})

      refute User.following?(following_user, origin)
      assert User.following?(following_user, target)
      assert User.following?(opted_out_user, origin)
      refute User.following?(opted_out_user, target)
    end

    test "it rejects a Move to the same actor" do
      user = insert(:user)
      assert {:ok, _user} = Pleroma.User.add_alias(user, user)

      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type" => "Move",
        "actor" => user.ap_id,
        "object" => user.ap_id,
        "target" => user.ap_id
      }

      assert :error = Transmogrifier.handle_incoming(message)
    end

    test "it fixes both the Create and object contexts in a reply" do
      insert(:user, ap_id: "https://mk.absturztau.be/users/8ozbzjs3o8")
      insert(:user, ap_id: "https://p.helene.moe/users/helene")

      create_activity =
        "test/fixtures/create-pleroma-reply-to-misskey-thread.json"
        |> File.read!()
        |> Jason.decode!()

      assert {:ok, %Activity{} = activity} = Transmogrifier.handle_incoming(create_activity)

      object = Object.normalize(activity, fetch: false)

      assert activity.data["context"] == object.data["context"]
    end

    test "it keeps link tags" do
      insert(:user, ap_id: "https://example.org/users/alice")

      message = File.read!("test/fixtures/fep-e232.json") |> Jason.decode!()

      assert {:ok, activity} = Transmogrifier.handle_incoming(message)

      object = Object.normalize(activity)
      assert [%{"type" => "Mention"}, %{"type" => "Link"}] = object.data["tag"]
    end

    test "it accepts quote posts" do
      insert(:user, ap_id: "https://misskey.io/users/7rkrarq81i")

      object = File.read!("test/fixtures/quote_post/misskey_quote_post.json") |> Jason.decode!()

      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type" => "Create",
        "actor" => "https://misskey.io/users/7rkrarq81i",
        "object" => object
      }

      assert {:ok, activity} = Transmogrifier.handle_incoming(message)

      # Object was created in the database
      object = Object.normalize(activity)
      assert object.data["quoteUrl"] == "https://misskey.io/notes/8vs6wxufd0"

      # Quote targets remain lazy so one incoming post cannot force another
      # synchronous remote fetch in the receiver path.
      refute Object.get_by_ap_id("https://misskey.io/notes/8vs6wxufd0")
    end
  end

  describe "prepare outgoing" do
    test "it embeds post Tombstones without changing actor Deletes" do
      user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "gone after federation"})
      object_id = activity.data["object"]

      {:ok, delete} = CommonAPI.delete(activity.id, user)
      {:ok, prepared_delete} = Transmogrifier.prepare_outgoing(delete.data)

      assert %{
               "id" => ^object_id,
               "type" => "Tombstone",
               "formerType" => "Note"
             } = prepared_delete["object"]

      refute Map.has_key?(prepared_delete, "deleted_activity_id")

      actor_delete = %{
        "id" => "#{user.ap_id}/delete",
        "type" => "Delete",
        "actor" => user.ap_id,
        "object" => user.ap_id,
        "to" => [user.follower_address]
      }

      assert {:ok, %{"object" => actor_id}} = Transmogrifier.prepare_outgoing(actor_delete)
      assert actor_id == user.ap_id
    end

    test "it inlines private announced objects" do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "hey", visibility: "private"})

      {:ok, announce_activity} = CommonAPI.repeat(activity.id, user)

      {:ok, modified} = Transmogrifier.prepare_outgoing(announce_activity.data)

      assert modified["object"]["content"] == "hey"
      assert modified["object"]["actor"] == modified["object"]["attributedTo"]
    end

    test "it turns mentions into tags" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{status: "hey, @#{other_user.nickname}, how are ya? #2hu"})

      with_mock Pleroma.Notification,
        get_notified_from_activity: fn _, _ -> [] end do
        {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

        object = modified["object"]

        expected_mention = %{
          "href" => other_user.ap_id,
          "name" => "@#{other_user.nickname}",
          "type" => "Mention"
        }

        expected_tag = %{
          "href" => Pleroma.Web.Endpoint.url() <> "/tags/2hu",
          "type" => "Hashtag",
          "name" => "#2hu"
        }

        refute called(Pleroma.Notification.get_notified_from_activity(:_, :_))
        assert Enum.member?(object["tag"], expected_tag)
        assert Enum.member?(object["tag"], expected_mention)
      end
    end

    test "it tolerates malformed outgoing tags and recipient shapes when generating mention tags" do
      mentioned = insert(:user)

      object = %{
        "id" => "https://local.test/objects/malformed-outgoing-tags",
        "type" => "Note",
        "actor" => "https://local.test/users/alice",
        "to" => %{"id" => mentioned.ap_id},
        "cc" => %{"unexpected" => "shape"},
        "tag" => %{"type" => "Hashtag", "name" => "#kept"}
      }

      object = Transmogrifier.add_mention_tags(object)

      assert %{"type" => "Hashtag", "name" => "#kept"} in object["tag"]

      assert %{"type" => "Mention", "href" => href} =
               Enum.find(object["tag"], &(&1["href"] == mentioned.ap_id))

      assert href == mentioned.ap_id
    end

    test "it does not turn cc-only delivery recipients into generated mention tags" do
      mentioned = insert(:user)

      object =
        Transmogrifier.add_mention_tags(%{
          "id" => "https://local.test/objects/cc-only-recipient",
          "type" => "Note",
          "actor" => "https://local.test/users/alice",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => [mentioned.ap_id],
          "tag" => []
        })

      mention_hrefs =
        object["tag"]
        |> Enum.filter(&(is_map(&1) and &1["type"] == "Mention"))
        |> Enum.map(& &1["href"])

      refute mentioned.ap_id in mention_hrefs
    end

    test "it tolerates scalar and object tag shapes when expanding hashtags" do
      assert %{
               "tag" => [
                 %{
                   "href" => href,
                   "name" => "#woodworking",
                   "type" => "Hashtag"
                 }
               ]
             } = Transmogrifier.add_hashtags(%{"tag" => "woodworking"})

      assert href == Pleroma.Web.Endpoint.url() <> "/tags/woodworking"

      assert %{"tag" => [%{"type" => "Hashtag", "name" => "#kept"}]} =
               Transmogrifier.add_hashtags(%{"tag" => %{"type" => "Hashtag", "name" => "#kept"}})
    end

    test "it tolerates malformed emoji metadata while preserving existing tags" do
      assert %{"tag" => [%{"type" => "Hashtag", "name" => "#kept"}]} =
               Transmogrifier.add_emoji_tags(%{
                 "emoji" => nil,
                 "tag" => %{"type" => "Hashtag", "name" => "#kept"}
               })
    end

    test "it does not turn group audience addresses into generated mention tags" do
      user = insert(:user)
      parent_author = insert(:user, local: false, nickname: "alice@lemmy.example")

      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          nickname: "main@lemmy.example",
          ap_id: "https://lemmy.example/c/main"
        )

      parent = insert(:note_activity, user: parent_author)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "replying without synthetic tags",
          in_reply_to_id: parent.id,
          group_id: group.ap_id
        })

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)
      object = modified["object"]

      mention_hrefs =
        object["tag"]
        |> Enum.filter(&(is_map(&1) and &1["type"] == "Mention"))
        |> Enum.map(& &1["href"])

      assert object["audience"] == group.ap_id
      refute Map.has_key?(object, "pleroma_internal")
      refute group.ap_id in mention_hrefs
      refute parent_author.ap_id in mention_hrefs
    end

    test "it adds the json-ld context and the conversation property" do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "hey"})
      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert modified["@context"] == Utils.make_json_ld_header()["@context"]

      assert modified["object"]["conversation"] == modified["context"]
    end

    test "it sets the 'attributedTo' property to the actor of the object if it doesn't have one" do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "hey"})
      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert modified["object"]["actor"] == modified["object"]["attributedTo"]
    end

    test "it strips internal hashtag data" do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "#2hu"})

      expected_tag = %{
        "href" => Pleroma.Web.Endpoint.url() <> "/tags/2hu",
        "type" => "Hashtag",
        "name" => "#2hu"
      }

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert modified["object"]["tag"] == [expected_tag]
    end

    test "it strips internal fields" do
      user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "#2hu :firefox:",
          generator: %{type: "Application", name: "TestClient", url: "https://pleroma.social"}
        })

      # Ensure injected application data made it into the activity
      # as we don't have a Token to derive it from, otherwise it will
      # be nil and the test will pass
      assert %{
               type: "Application",
               name: "TestClient",
               url: "https://pleroma.social"
             } == activity.object.data["generator"]

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert length(modified["object"]["tag"]) == 2

      assert is_nil(modified["object"]["emoji"])
      assert is_nil(modified["object"]["like_count"])
      assert is_nil(modified["object"]["announcements"])
      assert is_nil(modified["object"]["announcement_count"])
      assert is_nil(modified["object"]["generator"])
    end

    test "it strips internal fields of article" do
      activity = insert(:article_activity)

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert length(modified["object"]["tag"]) == 2

      assert is_nil(modified["object"]["emoji"])
      assert is_nil(modified["object"]["like_count"])
      assert is_nil(modified["object"]["announcements"])
      assert is_nil(modified["object"]["announcement_count"])
      assert is_nil(modified["object"]["likes"])
    end

    test "the directMessage flag is present" do
      user = insert(:user)
      other_user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "2hu :moominmamma:"})

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert modified["directMessage"] == false

      {:ok, activity} = CommonAPI.post(user, %{status: "@#{other_user.nickname} :moominmamma:"})

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert modified["directMessage"] == false

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "@#{other_user.nickname} :moominmamma:",
          visibility: "direct"
        })

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert modified["directMessage"] == true
    end

    test "it strips BCC field" do
      user = insert(:user)
      {:ok, list} = Pleroma.List.create("foo", user)

      {:ok, activity} = CommonAPI.post(user, %{status: "foobar", visibility: "list:#{list.id}"})

      {:ok, modified} = Transmogrifier.prepare_outgoing(activity.data)

      assert is_nil(modified["bcc"])
    end

    test "it can handle Listen activities" do
      listen_activity = insert(:listen)

      {:ok, modified} = Transmogrifier.prepare_outgoing(listen_activity.data)

      assert modified["type"] == "Listen"

      user = insert(:user)

      {:ok, activity} = CommonAPI.listen(user, %{"title" => "lain radio episode 1"})

      {:ok, _modified} = Transmogrifier.prepare_outgoing(activity.data)
    end

    test "custom emoji urls are URI encoded" do
      # :dinosaur: filename has a space -> dino walking.gif
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "everybody do the dinosaur :dinosaur:"})

      {:ok, prepared} = Transmogrifier.prepare_outgoing(activity.data)

      assert length(prepared["object"]["tag"]) == 1

      url = prepared["object"]["tag"] |> List.first() |> Map.get("icon") |> Map.get("url")

      assert url == "http://localhost:4001/emoji/dino%20walking.gif"
    end

    test "it adds contentMap if language is specified" do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "тест", language: "uk"})

      {:ok, prepared} = Transmogrifier.prepare_outgoing(activity.data)

      assert prepared["object"]["contentMap"] == %{
               "uk" => "тест"
             }
    end

    test "it keeps scalar content when language is unspecified" do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "compatibility content"})

      {:ok, prepared} = Transmogrifier.prepare_outgoing(activity.data)

      assert prepared["object"]["content"] == "compatibility content"
      refute Map.has_key?(prepared["object"], "contentMap")

      assert hd(prepared["@context"]) == "https://www.w3.org/ns/activitystreams"
      assert "https://w3id.org/security/v1" in prepared["@context"]
      assert Enum.any?(prepared["@context"], &is_map/1)
    end

    test "it retargets a Manyfold compatibility Note Like to its native model actor" do
      resource_url = "https://manyfold.example/models/model-1"
      model_actor = "https://manyfold.example/federation/actors/model-1"
      creator_actor = "https://manyfold.example/federation/actors/creator-1"
      note_id = "https://manyfold.example/federation/published/comments/model-1"

      insert(:user,
        local: false,
        ap_id: model_actor,
        uri: resource_url,
        actor_type: "Service",
        actor_extensions: %{"f3di:concreteType" => "3DModel"}
      )

      insert(:note,
        user: insert(:user, local: false, ap_id: creator_actor),
        data: %{
          "id" => note_id,
          "actor" => creator_actor,
          "attributedTo" => creator_actor,
          "context" => resource_url,
          "url" => resource_url
        }
      )

      like = %{
        "id" => "https://local.example/activities/like-model-1",
        "type" => "Like",
        "actor" => "https://local.example/users/alice",
        "object" => note_id,
        "to" => [creator_actor],
        "cc" => []
      }

      assert {:ok, %{"object" => ^model_actor, "to" => [^model_actor]}} =
               Transmogrifier.prepare_outgoing(like)

      undo = %{
        "id" => "https://local.example/activities/undo-like-model-1",
        "type" => "Undo",
        "actor" => like["actor"],
        "object" => like,
        "to" => like["to"],
        "cc" => []
      }

      assert {:ok,
              %{
                "object" => %{"object" => ^model_actor, "to" => [^model_actor]},
                "to" => [^model_actor]
              }} =
               Transmogrifier.prepare_outgoing(undo)
    end

    test "it does not retarget a native-looking Note across origins" do
      resource_url = "https://manyfold.example/models/model-1"
      note_id = "https://other.example/notes/model-1"

      insert(:user,
        local: false,
        ap_id: "https://manyfold.example/federation/actors/model-1",
        uri: resource_url,
        actor_type: "Service",
        actor_extensions: %{"f3di:concreteType" => "3DModel"}
      )

      insert(:note,
        user: insert(:user, local: false, ap_id: "https://other.example/users/alice"),
        data: %{
          "id" => note_id,
          "actor" => "https://other.example/users/alice",
          "attributedTo" => "https://other.example/users/alice",
          "context" => resource_url,
          "url" => resource_url
        }
      )

      like = %{
        "id" => "https://local.example/activities/like-other-1",
        "type" => "Like",
        "actor" => "https://local.example/users/alice",
        "object" => note_id,
        "to" => [],
        "cc" => []
      }

      assert {:ok, %{"object" => ^note_id}} = Transmogrifier.prepare_outgoing(like)
    end

    test "it prepares a quote post" do
      user = insert(:user)

      {:ok, quoted_post} = CommonAPI.post(user, %{status: "hey"})
      {:ok, quote_post} = CommonAPI.post(user, %{status: "hey", quote_id: quoted_post.id})

      {:ok, modified} = Transmogrifier.prepare_outgoing(quote_post.data)

      %{data: %{"id" => quote_id}} = Object.normalize(quoted_post)

      assert modified["object"]["quoteUrl"] == quote_id
      assert modified["object"]["quoteUri"] == quote_id
      assert modified["object"]["_misskey_quote"] == quote_id
      assert modified["object"]["content"] =~ ~s(class="quote-inline")
      assert modified["object"]["content"] =~ quote_id
    end

    test "adds one visible quote fallback to an empty serialized body" do
      user = insert(:user)
      quote_id = "https://remote.example/objects/quoted"

      modified =
        Transmogrifier.set_quote_url(%{
          "actor" => user.ap_id,
          "content" => "",
          "quoteUrl" => quote_id
        })

      assert modified["content"] =~ ~s(class="quote-inline")
      assert modified["content"] =~ quote_id

      assert modified
             |> Transmogrifier.set_quote_url()
             |> Map.fetch!("content") == modified["content"]
    end

    test "does not add a fallback while forwarding a remote quote object" do
      remote = insert(:user, local: false)

      modified =
        Transmogrifier.set_quote_url(%{
          "actor" => remote.ap_id,
          "content" => "Remote content",
          "quoteUrl" => "https://remote.example/objects/quoted"
        })

      assert modified["content"] == "Remote content"
    end
  end

  describe "actor rewriting" do
    test "it fixes the actor URL property to be a proper URI" do
      data = %{
        "url" => %{"href" => "http://example.com"}
      }

      rewritten = Transmogrifier.maybe_fix_user_object(data)
      assert rewritten["url"] == "http://example.com"
    end
  end

  describe "fix_addressing_list/2" do
    test "normalizes compact public collection aliases and wrapped recipients" do
      object = %{
        "to" => ["Public", "as:Public", %{"id" => "https://example.com/users/alice"}],
        "cc" => %{"href" => "https://example.com/users/alice/followers"},
        "bto" => [nil, 42, %{}]
      }

      object =
        object
        |> Transmogrifier.fix_addressing_list("to")
        |> Transmogrifier.fix_addressing_list("cc")
        |> Transmogrifier.fix_addressing_list("bto")

      assert object["to"] == [
               Pleroma.Constants.as_public(),
               Pleroma.Constants.as_public(),
               "https://example.com/users/alice"
             ]

      assert object["cc"] == ["https://example.com/users/alice/followers"]
      assert object["bto"] == []
    end
  end

  describe "actor origin containment" do
    test "it rejects activities which reference objects with bogus origins" do
      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => "http://mastodon.example.org/users/admin/activities/1234",
        "actor" => "http://mastodon.example.org/users/admin",
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "object" => "https://info.pleroma.site/activity.json",
        "type" => "Announce"
      }

      assert {:error, _} = Transmogrifier.handle_incoming(data)
    end

    test "it rejects activities which reference objects that have an incorrect attribution (variant 1)" do
      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => "http://mastodon.example.org/users/admin/activities/1234",
        "actor" => "http://mastodon.example.org/users/admin",
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "object" => "https://info.pleroma.site/activity2.json",
        "type" => "Announce"
      }

      assert {:error, _} = Transmogrifier.handle_incoming(data)
    end

    test "it rejects activities which reference objects that have an incorrect attribution (variant 2)" do
      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => "http://mastodon.example.org/users/admin/activities/1234",
        "actor" => "http://mastodon.example.org/users/admin",
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "object" => "https://info.pleroma.site/activity3.json",
        "type" => "Announce"
      }

      assert {:error, _} = Transmogrifier.handle_incoming(data)
    end
  end

  describe "fix_explicit_addressing" do
    setup do
      user = insert(:user)
      [user: user]
    end

    test "moves non-explicitly mentioned actors to cc", %{user: user} do
      explicitly_mentioned_actors = [
        "https://pleroma.gold/users/user1",
        "https://pleroma.gold/user2"
      ]

      object = %{
        "actor" => user.ap_id,
        "to" => explicitly_mentioned_actors ++ ["https://social.beepboop.ga/users/dirb"],
        "cc" => [],
        "tag" =>
          Enum.map(explicitly_mentioned_actors, fn href ->
            %{"type" => "Mention", "href" => href}
          end)
      }

      fixed_object = Transmogrifier.fix_explicit_addressing(object, user.follower_address)
      assert Enum.all?(explicitly_mentioned_actors, &(&1 in fixed_object["to"]))
      refute "https://social.beepboop.ga/users/dirb" in fixed_object["to"]
      assert "https://social.beepboop.ga/users/dirb" in fixed_object["cc"]
    end

    test "does not move actor's follower collection to cc", %{user: user} do
      object = %{
        "actor" => user.ap_id,
        "to" => [user.follower_address],
        "cc" => []
      }

      fixed_object = Transmogrifier.fix_explicit_addressing(object, user.follower_address)
      assert user.follower_address in fixed_object["to"]
      refute user.follower_address in fixed_object["cc"]
    end

    test "removes recipient's follower collection from cc", %{user: user} do
      recipient = insert(:user)

      object = %{
        "actor" => user.ap_id,
        "to" => [recipient.ap_id, "https://www.w3.org/ns/activitystreams#Public"],
        "cc" => [user.follower_address, recipient.follower_address]
      }

      fixed_object = Transmogrifier.fix_explicit_addressing(object, user.follower_address)

      assert user.follower_address in fixed_object["cc"]
      refute recipient.follower_address in fixed_object["cc"]
      refute recipient.follower_address in fixed_object["to"]
    end
  end

  describe "fix_summary/1" do
    test "returns fixed object" do
      assert Transmogrifier.fix_summary(%{"summary" => nil}) == %{"summary" => ""}
      assert Transmogrifier.fix_summary(%{"summary" => "ok"}) == %{"summary" => "ok"}
      assert Transmogrifier.fix_summary(%{}) == %{"summary" => ""}
    end
  end

  describe "fix_placeholder_title/1" do
    test "drops PieFed's internal untitled-post sentinel" do
      assert Transmogrifier.fix_placeholder_title(%{
               "name" => "(content in post body)",
               "content" => "The actual post"
             }) == %{"content" => "The actual post"}
    end

    test "preserves genuine titles" do
      assert Transmogrifier.fix_placeholder_title(%{"name" => "A real title"}) == %{
               "name" => "A real title"
             }
    end
  end

  describe "fix_url/1" do
    test "fixes data for object when url is map" do
      object = %{
        "url" => %{
          "type" => "Link",
          "mimeType" => "video/mp4",
          "href" => "https://peede8d-46fb-ad81-2d4c2d1630e3-480.mp4"
        }
      }

      assert Transmogrifier.fix_url(object) == %{
               "url" => "https://peede8d-46fb-ad81-2d4c2d1630e3-480.mp4"
             }
    end

    test "returns non-modified object" do
      assert Transmogrifier.fix_url(%{"type" => "Text"}) == %{"type" => "Text"}
    end
  end

  describe "get_obj_helper/2" do
    test "returns nil when cannot normalize object" do
      assert capture_log(fn ->
               refute Transmogrifier.get_obj_helper("test-obj-id")
             end) =~ "Unsupported URI scheme"
    end

    @tag capture_log: true
    test "returns {:ok, %Object{}} for success case" do
      assert {:ok, %Object{}} =
               Transmogrifier.get_obj_helper(
                 "https://mstdn.io/users/mayuutann/statuses/99568293732299394"
               )
    end
  end

  describe "fix_attachments/1" do
    test "normalizes a singleton attachment map" do
      object = %{
        "attachment" => %{
          "type" => "Document",
          "name" => "Map preview",
          "url" => "https://media.example.tld/map.jpg",
          "mediaType" => "image/jpeg"
        }
      }

      assert [
               %{
                 "type" => "Document",
                 "url" => [%{"href" => "https://media.example.tld/map.jpg"}]
               }
             ] =
               object
               |> Transmogrifier.fix_attachments()
               |> Map.fetch!("attachment")
    end

    test "preserves ordered PieFed gallery documents and alt text" do
      first_url = "https://media.example.tld/gallery/first.jpg"
      second_url = "https://media.example.tld/gallery/second.jpg"

      object = %{
        "attachment" => [
          %{
            "type" => "Document",
            "url" => first_url,
            "name" => "First gallery image",
            "width" => 1200,
            "height" => 800
          },
          %{
            "type" => "Document",
            "url" => second_url,
            "name" => "Second gallery image",
            "width" => 800,
            "height" => 1200
          }
        ]
      }

      normalized = Transmogrifier.fix_attachments(object)

      assert Enum.map(normalized["attachment"], fn attachment ->
               {List.first(attachment["url"])["href"], attachment["name"]}
             end) ==
               [
                 {first_url, "First gallery image"},
                 {second_url, "Second gallery image"}
               ]
    end

    test "normalizes language-tagged attachment descriptions" do
      object = %{
        "attachment" => [
          %{
            "type" => "Document",
            "name" => %{"@language" => "en", "@value" => "A described image"},
            "url" => "https://media.example.tld/described.jpg",
            "mediaType" => "image/jpeg"
          },
          %{
            "type" => "Document",
            "summaryMap" => %{
              "en" => "English audio description",
              "fr" => "French audio description"
            },
            "url" => "https://media.example.tld/described.ogg",
            "mediaType" => "audio/ogg"
          }
        ]
      }

      assert [
               %{"name" => "A described image"},
               %{"name" => "English audio description"}
             ] =
               object
               |> Transmogrifier.fix_attachments()
               |> Map.fetch!("attachment")
               |> Enum.map(&Map.take(&1, ["name"]))
    end

    test "puts dimensions into attachment url field" do
      object = %{
        "attachment" => [
          %{
            "type" => "Document",
            "name" => "Hello world",
            "url" => "https://media.example.tld/1.jpg",
            "width" => 880,
            "height" => 960,
            "mediaType" => "image/jpeg",
            "blurhash" => "eTKL26+HDjcEIBVl;ds+K6t301W.t7nit7y1E,R:v}ai4nXSt7V@of"
          }
        ]
      }

      expected = %{
        "attachment" => [
          %{
            "type" => "Document",
            "name" => "Hello world",
            "url" => [
              %{
                "type" => "Link",
                "mediaType" => "image/jpeg",
                "href" => "https://media.example.tld/1.jpg",
                "width" => 880,
                "height" => 960
              }
            ],
            "mediaType" => "image/jpeg",
            "blurhash" => "eTKL26+HDjcEIBVl;ds+K6t301W.t7nit7y1E,R:v}ai4nXSt7V@of"
          }
        ]
      }

      assert Transmogrifier.fix_attachments(object) == expected
    end

    test "ignores malformed attachment media types" do
      object = %{
        "attachment" => [
          %{
            "type" => "Document",
            "name" => "Odd remote upload",
            "url" => %{
              "type" => "Link",
              "href" => "https://media.example.tld/odd.bin"
            },
            "mediaType" => <<1::1>>,
            "mimeType" => nil
          }
        ]
      }

      assert Transmogrifier.fix_attachments(object) == %{
               "attachment" => [
                 %{
                   "type" => "Document",
                   "name" => "Odd remote upload",
                   "url" => [
                     %{
                       "type" => "Link",
                       "href" => "https://media.example.tld/odd.bin"
                     }
                   ]
                 }
               ]
             }
    end
  end

  test "fix_attachments/1 skips malformed attachment entries instead of raising" do
    assert Transmogrifier.fix_attachments(%{
             "attachment" => [
               "not an attachment",
               %{
                 "type" => "Document",
                 "url" => "https://media.example.tld/valid.jpg",
                 "mediaType" => "image/jpeg"
               }
             ]
           }) == %{
             "attachment" => [
               %{
                 "type" => "Document",
                 "mediaType" => "image/jpeg",
                 "url" => [
                   %{
                     "type" => "Link",
                     "mediaType" => "image/jpeg",
                     "href" => "https://media.example.tld/valid.jpg"
                   }
                 ]
               }
             ]
           }
  end

  describe "prepare_attachments/1" do
    test "skips malformed outgoing attachments instead of raising" do
      object = %{
        "attachment" => [
          %{
            "type" => "Document",
            "name" => "Good",
            "url" => [
              %{
                "type" => "Link",
                "mediaType" => "image/jpeg",
                "href" => "https://media.example/good.jpg"
              }
            ]
          },
          %{"type" => "Document", "url" => []},
          "not an attachment"
        ]
      }

      assert Transmogrifier.prepare_attachments(object) == %{
               "attachment" => [
                 %{
                   "mediaType" => "image/jpeg",
                   "name" => "Good",
                   "type" => "Document",
                   "url" => "https://media.example/good.jpg"
                 }
               ]
             }
    end
  end

  describe "prepare_object/1" do
    test "it adds the object id as a missing canonical URL for local objects" do
      id = Pleroma.Web.Endpoint.url() <> "/objects/local-video"

      assert %{"url" => ^id} =
               Transmogrifier.prepare_object(%{
                 "id" => id,
                 "type" => "Note",
                 "content" => "A local video"
               })
    end

    test "it preserves existing URLs and does not add URLs to remote objects" do
      local_id = Pleroma.Web.Endpoint.url() <> "/objects/local-video"

      assert %{"url" => "https://example.test/watch/local-video"} =
               Transmogrifier.prepare_object(%{
                 "id" => local_id,
                 "url" => "https://example.test/watch/local-video",
                 "type" => "Note"
               })

      remote =
        Transmogrifier.prepare_object(%{
          "id" => "https://remote.example/objects/video",
          "type" => "Note"
        })

      refute Map.has_key?(remote, "url")
    end

    test "it keeps actor and attributedTo synchronized for refetched objects" do
      original = %{
        "id" => "https://example.test/objects/announced",
        "type" => "Note",
        "attributedTo" => "https://example.test/users/alice",
        "content" => "Threadiverse receivers expect actor on refetched objects."
      }

      processed = Transmogrifier.prepare_object(original)

      assert processed["actor"] == "https://example.test/users/alice"
      assert processed["attributedTo"] == "https://example.test/users/alice"
    end

    test "it processes history" do
      original = %{
        "interactionPolicy" => %{
          "canQuote" => %{"automaticApproval" => [Pleroma.Constants.as_public()]}
        },
        "formerRepresentations" => %{
          "orderedItems" => [
            %{
              "generator" => %{},
              "emoji" => %{"blobcat" => "http://localhost:4001/emoji/blobcat.png"},
              "interactionPolicy" => %{
                "canQuote" => %{"automaticApproval" => [Pleroma.Constants.as_public()]}
              }
            }
          ]
        }
      }

      processed = Transmogrifier.prepare_object(original)

      history_item = Enum.at(processed["formerRepresentations"]["orderedItems"], 0)

      refute Map.has_key?(history_item, "generator")
      refute Map.has_key?(history_item, "interactionPolicy")

      assert [%{"name" => ":blobcat:"}] = history_item["tag"]
      assert processed["interactionPolicy"] == original["interactionPolicy"]
    end

    test "it works when there is no or bad history" do
      original = %{
        "formerRepresentations" => %{
          "items" => [
            %{
              "generator" => %{},
              "emoji" => %{"blobcat" => "http://localhost:4001/emoji/blobcat.png"}
            }
          ]
        }
      }

      processed = Transmogrifier.prepare_object(original)
      assert processed["formerRepresentations"] == original["formerRepresentations"]
    end
  end
end

# end of transmogrifier_test.exs
