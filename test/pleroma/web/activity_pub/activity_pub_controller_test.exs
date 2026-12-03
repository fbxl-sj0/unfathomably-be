# Project: Unfathomably backend tests
# File: activity_pub_controller_test.exs
# Purpose: Exercise ActivityPub routes with synthetic peers and local fixtures.
# Responsibilities: Cover authenticated client posts, inbox/outbox, and read responses.
# This file intentionally does not contact live peers or alter production data.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ActivityPubControllerTest do
  use Pleroma.Web.ConnCase
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.Activity
  alias Pleroma.Delivery
  alias Pleroma.FeatureAuthorization
  alias Pleroma.GroupMembership
  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Tests.ObanHelpers
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Marketplace
  alias Pleroma.Web.ActivityPub.ObjectView
  alias Pleroma.Web.ActivityPub.Relay
  alias Pleroma.Web.ActivityPub.UserView
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Endpoint
  alias Pleroma.Workers.ReceiverWorker

  import Pleroma.Factory
  import Mock

  require Pleroma.Constants

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  setup_all do
    Tesla.Mock.mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)
    :ok
  end

  setup do: clear_config([:instance, :federating], true)

  defp assert_problem_details(conn, status) do
    assert %{"status" => ^status, "type" => "about:blank"} = json_response(conn, status)
  end

  defp assign_valid_signature(conn) do
    conn
    |> assign(:valid_signature, true)
    |> assign(:valid_host_header, true)
  end

  describe "/relay" do
    setup do: clear_config([:instance, :allow_relay])

    test "with the relay active, it returns the relay user", %{conn: conn} do
      res =
        conn
        |> get(activity_pub_path(conn, :relay))
        |> json_response(200)

      assert res["id"] =~ "/relay"
    end

    test "with the relay disabled, it returns 404", %{conn: conn} do
      clear_config([:instance, :allow_relay], false)

      conn
      |> get(activity_pub_path(conn, :relay))
      |> json_response(404)
    end

    test "on non-federating instance, it returns 404", %{conn: conn} do
      clear_config([:instance, :federating], false)
      user = insert(:user)

      conn
      |> assign(:user, user)
      |> get(activity_pub_path(conn, :relay))
      |> json_response(404)
    end
  end

  describe "/internal/fetch" do
    test "it returns the internal fetch user", %{conn: conn} do
      res =
        conn
        |> get(activity_pub_path(conn, :internal_fetch))
        |> json_response(200)

      assert res["id"] =~ "/fetch"
    end

    test "it uses an HTTPS fetch actor origin matching the request host", %{conn: conn} do
      clear_config([:activitypub, :fetch_actor_origin], "https://fetch.example/internal-base")

      res =
        %{conn | host: "fetch.example"}
        |> get(activity_pub_path(conn, :internal_fetch))
        |> json_response(200)

      assert res["id"] == "https://fetch.example/internal-base/internal/fetch"
    end

    test "it ignores an HTTP fetch actor origin unless explicitly allowed", %{conn: conn} do
      clear_config([:activitypub, :fetch_actor_origin], "http://fetch.example:4000")
      clear_config([:activitypub, :allow_http_fetch_actor_origin], false)

      res =
        %{conn | host: "fetch.example"}
        |> get(activity_pub_path(conn, :internal_fetch))
        |> json_response(200)

      refute String.starts_with?(res["id"], "http://fetch.example:4000/")
    end

    test "it allows HTTP fetch actor origins for explicit smoke configurations", %{conn: conn} do
      clear_config([:activitypub, :fetch_actor_origin], "http://fetch.example:4000")
      clear_config([:activitypub, :allow_http_fetch_actor_origin], true)

      res =
        %{conn | host: "fetch.example"}
        |> get(activity_pub_path(conn, :internal_fetch))
        |> json_response(200)

      assert res["id"] == "http://fetch.example:4000/internal/fetch"
    end

    test "it ignores HTTP fetch actor origins in production", %{conn: conn} do
      clear_config(:env, :prod)
      clear_config([:activitypub, :fetch_actor_origin], "http://fetch.example:4000")
      clear_config([:activitypub, :allow_http_fetch_actor_origin], true)

      res =
        %{conn | host: "fetch.example"}
        |> get(activity_pub_path(conn, :internal_fetch))
        |> json_response(200)

      refute String.starts_with?(res["id"], "http://fetch.example:4000/")
    end

    test "on non-federating instance, it returns 404", %{conn: conn} do
      clear_config([:instance, :federating], false)
      user = insert(:user)

      conn
      |> assign(:user, user)
      |> get(activity_pub_path(conn, :internal_fetch))
      |> json_response(404)
    end
  end

  describe "/users/:nickname" do
    test "renders the marketplace service actor as an Application", %{conn: conn} do
      {:ok, service_actor} = Marketplace.service_actor()

      response =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/instance")
        |> json_response(200)

      assert response["id"] == service_actor.ap_id
      assert response["type"] == "Application"
      assert response["preferredUsername"] == Marketplace.service_actor_webfinger_nickname()

      assert response["webfinger"] ==
               "acct:#{Marketplace.service_actor_webfinger_nickname()}@#{Pleroma.Web.WebFinger.domain()}"
    end

    test "does not expose the marketplace service actor internal nickname", %{conn: conn} do
      {:ok, _service_actor} = Marketplace.service_actor()

      conn
      |> put_req_header("accept", "application/activity+json")
      |> get("/users/#{Marketplace.service_actor_nickname()}")
      |> json_response(404)
    end

    test "it returns a json representation of the user with accept application/json", %{
      conn: conn
    } do
      user = insert(:user)

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/users/#{user.nickname}")

      user = User.get_cached_by_id(user.id)

      assert json_response(conn, 200) == UserView.render("user.json", %{user: user})
    end

    test "it returns a json representation of the user with accept application/activity+json", %{
      conn: conn
    } do
      user = insert(:user)

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}")

      assert get_resp_header(conn, "content-type") == ["application/activity+json"]

      user = User.get_cached_by_id(user.id)

      assert json_response(conn, 200) == UserView.render("user.json", %{user: user})
    end

    test "it preserves a dotted local actor nickname during ActivityPub negotiation", %{
      conn: conn
    } do
      user = insert(:user, nickname: "library.alice.3798965b151b")

      assert %User{id: user_id} = User.get_cached_by_nickname(user.nickname)
      assert user_id == user.id

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}")

      assert conn.path_params["nickname"] == user.nickname

      response = json_response(conn, 200)

      assert response["id"] == user.ap_id
      assert response["preferredUsername"] == user.nickname
    end

    test "it returns a json representation of the user with accept application/ld+json", %{
      conn: conn
    } do
      user = insert(:user)

      conn =
        conn
        |> put_req_header(
          "accept",
          "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\""
        )
        |> get("/users/#{user.nickname}")

      assert get_resp_header(conn, "content-type") == ["application/activity+json"]

      user = User.get_cached_by_id(user.id)

      assert json_response(conn, 200) == UserView.render("user.json", %{user: user})
    end

    test "it redirects remote users to their canonical actor", %{
      conn: conn
    } do
      user = insert(:user, local: false, nickname: "remoteuser@example.com")

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/users/#{user.nickname}.json")

      assert redirected_to(conn, 302) == user.ap_id
    end

    test "it returns error when user is not found", %{conn: conn} do
      response =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/users/jimm")
        |> json_response(404)

      assert %{"status" => 404, "type" => "about:blank"} = response
    end
  end

  describe "mastodon compatibility routes" do
    test "it returns a json representation of the object with accept application/json", %{
      conn: conn
    } do
      {:ok, object} =
        %{
          "type" => "Note",
          "content" => "hey",
          "id" => Endpoint.url() <> "/users/raymoo/statuses/999999999",
          "actor" => Endpoint.url() <> "/users/raymoo",
          "to" => [Pleroma.Constants.as_public()]
        }
        |> Object.create()

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/users/raymoo/statuses/999999999")

      assert json_response(conn, 200) == ObjectView.render("object.json", %{object: object})
    end

    test "it returns a json representation of the activity with accept application/json", %{
      conn: conn
    } do
      {:ok, object} =
        %{
          "type" => "Note",
          "content" => "hey",
          "id" => Endpoint.url() <> "/users/raymoo/statuses/999999999",
          "actor" => Endpoint.url() <> "/users/raymoo",
          "to" => [Pleroma.Constants.as_public()]
        }
        |> Object.create()

      {:ok, activity, _} =
        %{
          "id" => object.data["id"] <> "/activity",
          "type" => "Create",
          "object" => object.data["id"],
          "actor" => object.data["actor"],
          "to" => object.data["to"]
        }
        |> ActivityPub.persist(local: true)

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/users/raymoo/statuses/999999999/activity")

      assert json_response(conn, 200) == ObjectView.render("object.json", %{object: activity})
    end
  end

  describe "/objects/:uuid" do
    test "it doesn't return a local-only object", %{conn: conn} do
      user = insert(:user)
      {:ok, post} = CommonAPI.post(user, %{status: "test", visibility: "local"})

      assert Pleroma.Web.ActivityPub.Visibility.is_local_public?(post)

      object = Object.normalize(post, fetch: false)
      uuid = String.split(object.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/objects/#{uuid}")

      assert json_response(conn, 404)
    end

    test "returns local-only objects when authenticated", %{conn: conn} do
      user = insert(:user)
      {:ok, post} = CommonAPI.post(user, %{status: "test", visibility: "local"})

      assert Pleroma.Web.ActivityPub.Visibility.is_local_public?(post)

      object = Object.normalize(post, fetch: false)
      uuid = String.split(object.data["id"], "/") |> List.last()

      assert response =
               conn
               |> assign(:user, user)
               |> put_req_header("accept", "application/activity+json")
               |> get("/objects/#{uuid}")

      assert json_response(response, 200) == ObjectView.render("object.json", %{object: object})
    end

    test "does not return local-only objects for remote users", %{conn: conn} do
      user = insert(:user)
      reader = insert(:user, local: false)

      {:ok, post} =
        CommonAPI.post(user, %{status: "test @#{reader.nickname}", visibility: "local"})

      assert Pleroma.Web.ActivityPub.Visibility.is_local_public?(post)

      object = Object.normalize(post, fetch: false)
      uuid = String.split(object.data["id"], "/") |> List.last()

      assert response =
               conn
               |> assign(:user, reader)
               |> put_req_header("accept", "application/activity+json")
               |> get("/objects/#{uuid}")

      json_response(response, 404)
    end

    test "does not expose direct messages to non-recipients through object URLs", %{conn: conn} do
      author = insert(:user)
      recipient = insert(:user)
      stranger = insert(:user)

      {:ok, status} =
        CommonAPI.post(author, %{
          status: "@#{recipient.nickname} private object",
          visibility: "direct"
        })

      object = Object.normalize(status, fetch: false)
      uuid = String.split(object.data["id"], "/") |> List.last()

      anonymous_response =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(anonymous_response, 404)

      recipient_response =
        conn
        |> assign(:user, recipient)
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(recipient_response, 200)["id"] == object.data["id"]

      stranger_response =
        conn
        |> assign(:user, stranger)
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(stranger_response, 404)
    end

    test "it returns a json representation of the object with accept application/json", %{
      conn: conn
    } do
      note = insert(:note)
      uuid = String.split(note.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/objects/#{uuid}")

      assert json_response(conn, 200) == ObjectView.render("object.json", %{object: note})
    end

    test "it returns a json representation of the object with accept application/activity+json",
         %{conn: conn} do
      note = insert(:note)
      uuid = String.split(note.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(conn, 200) == ObjectView.render("object.json", %{object: note})
    end

    test "renders a local Page as Article when a signed Ghost actor verifies it", %{conn: conn} do
      author = insert(:user)

      ghost =
        insert(:user,
          local: false,
          nickname: "index@ghost.example",
          ap_id: "https://ghost.example/.ghost/activitypub/users/index"
        )

      insert(:instance,
        host: "ghost.example",
        metadata: %Instance.Pleroma.Instances.Metadata{
          software_name: "ghost",
          software_version: "1.2.8"
        },
        metadata_updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
      )

      object_id = Endpoint.url() <> "/objects/ghost-group-page"

      {:ok, page} =
        Object.create(%{
          "actor" => author.ap_id,
          "attributedTo" => author.ap_id,
          "content" => "A group entry",
          "id" => object_id,
          "to" => [Pleroma.Constants.as_public()],
          "type" => "Page"
        })

      response =
        conn
        |> assign(:user, ghost)
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/ghost-group-page")
        |> json_response(200)

      assert response["id"] == object_id
      assert response["type"] == "Article"
      assert page.data["type"] == "Page"
    end

    test "returns independently dereferenceable Funkwhale music entities", %{conn: conn} do
      author = insert(:user)
      object_id = Endpoint.url() <> "/objects/native-audio-graph"

      artist = %{
        "id" => object_id <> "/music/artist",
        "name" => "Library Artist",
        "type" => "Artist"
      }

      artist_credit = %{
        "artist" => artist,
        "id" => object_id <> "/music/artist-credit",
        "type" => "ArtistCredit"
      }

      album = %{
        "artist_credit" => [artist_credit],
        "id" => object_id <> "/music/album",
        "name" => "Library Album",
        "type" => "Album"
      }

      track = %{
        "album" => album,
        "artist_credit" => [artist_credit],
        "id" => object_id <> "/music/track",
        "name" => "Library Track",
        "type" => "Track"
      }

      assert {:ok, _audio} =
               Object.create(%{
                 "actor" => author.ap_id,
                 "attributedTo" => author.ap_id,
                 "id" => object_id,
                 "to" => [Pleroma.Constants.as_public()],
                 "track" => track,
                 "type" => "Audio"
               })

      entities = [
        {"track", track},
        {"album", album},
        {"artist-credit", artist_credit},
        {"artist", artist}
      ]

      Enum.each(entities, fn {path, expected} ->
        response =
          conn
          |> put_req_header("accept", "application/activity+json")
          |> get("/objects/native-audio-graph/music/#{path}")
          |> json_response(200)

        assert response["id"] == expected["id"]
        assert response["type"] == expected["type"]
        assert "https://funkwhale.audio/ns" in response["@context"]
      end)

      conn
      |> put_req_header("accept", "application/activity+json")
      |> get("/objects/native-audio-graph/music/unknown")
      |> json_response(404)
    end

    test "it returns a json representation of the object with accept application/ld+json", %{
      conn: conn
    } do
      note = insert(:note)
      uuid = String.split(note.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header(
          "accept",
          "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\""
        )
        |> get("/objects/#{uuid}")

      assert json_response(conn, 200) == ObjectView.render("object.json", %{object: note})
    end

    test "does not cache authenticated response", %{conn: conn} do
      user = insert(:user)
      reader = insert(:user)

      {:ok, post} =
        CommonAPI.post(user, %{status: "test @#{reader.nickname}", visibility: "local"})

      object = Object.normalize(post, fetch: false)
      uuid = String.split(object.data["id"], "/") |> List.last()

      assert response =
               conn
               |> assign(:user, reader)
               |> put_req_header("accept", "application/activity+json")
               |> get("/objects/#{uuid}")

      json_response(response, 200)

      conn
      |> put_req_header("accept", "application/activity+json")
      |> get("/objects/#{uuid}")
      |> json_response(404)
    end

    test "it returns 404 for non-public messages", %{conn: conn} do
      note = insert(:direct_note)
      uuid = String.split(note.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(conn, 404)
    end

    test "returns visible non-public messages when authenticated", %{conn: conn} do
      note = insert(:direct_note)
      uuid = String.split(note.data["id"], "/") |> List.last()
      user = User.get_by_ap_id(note.data["actor"])
      marisa = insert(:user)

      assert conn
             |> assign(:user, marisa)
             |> put_req_header("accept", "application/activity+json")
             |> get("/objects/#{uuid}")
             |> json_response(404)

      assert response =
               conn
               |> assign(:user, user)
               |> put_req_header("accept", "application/activity+json")
               |> get("/objects/#{uuid}")
               |> json_response(200)

      assert response == ObjectView.render("object.json", %{object: note})
    end

    test "it returns 410 for tombstone objects", %{conn: conn} do
      note = insert(:note)
      assert {:ok, tombstone, _} = Object.delete(note)
      uuid = String.split(tombstone.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert %{"id" => tombstone_id, "type" => "Tombstone"} = json_response(conn, 410)
      assert tombstone_id == tombstone.data["id"]
    end

    test "it caches a response", %{conn: conn} do
      note = insert(:note)
      uuid = String.split(note.data["id"], "/") |> List.last()

      conn1 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(conn1, :ok)
      assert Enum.any?(conn1.resp_headers, &(&1 == {"x-cache", "MISS from Pleroma"}))

      conn2 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(conn1, :ok) == json_response(conn2, :ok)
      assert Enum.any?(conn2.resp_headers, &(&1 == {"x-cache", "HIT from Pleroma"}))
    end

    test "cached purged after object deletion", %{conn: conn} do
      note = insert(:note)
      uuid = String.split(note.data["id"], "/") |> List.last()

      conn1 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert json_response(conn1, :ok)
      assert Enum.any?(conn1.resp_headers, &(&1 == {"x-cache", "MISS from Pleroma"}))

      Object.delete(note)

      conn2 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/objects/#{uuid}")

      assert %{"id" => tombstone_id, "type" => "Tombstone"} = json_response(conn2, :gone)
      assert tombstone_id == note.data["id"]
    end
  end

  describe "/activities/:uuid" do
    test "it doesn't return a local-only activity", %{conn: conn} do
      user = insert(:user)
      {:ok, post} = CommonAPI.post(user, %{status: "test", visibility: "local"})

      assert Pleroma.Web.ActivityPub.Visibility.is_local_public?(post)

      uuid = String.split(post.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> get("/activities/#{uuid}")

      assert json_response(conn, 404)
    end

    test "returns local-only activities when authenticated", %{conn: conn} do
      user = insert(:user)
      {:ok, post} = CommonAPI.post(user, %{status: "test", visibility: "local"})

      assert Pleroma.Web.ActivityPub.Visibility.is_local_public?(post)

      uuid = String.split(post.data["id"], "/") |> List.last()

      assert response =
               conn
               |> assign(:user, user)
               |> put_req_header("accept", "application/activity+json")
               |> get("/activities/#{uuid}")

      assert json_response(response, 200) == ObjectView.render("object.json", %{object: post})
    end

    test "it returns a json representation of the activity", %{conn: conn} do
      activity = insert(:note_activity)
      uuid = String.split(activity.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/#{uuid}")

      assert json_response(conn, 200) == ObjectView.render("object.json", %{object: activity})
    end

    test "returns a public Delete with the canonical actor and Tombstone", %{conn: conn} do
      author = insert(:user)
      {:ok, post} = CommonAPI.post(author, %{status: "Deleted public reply"})
      {:ok, delete} = CommonAPI.delete(post.id, author)
      path = URI.parse(delete.data["id"]).path

      response =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get(path)
        |> json_response(200)

      assert response["id"] == delete.data["id"]
      assert response["type"] == "Delete"
      assert response["actor"] == author.ap_id
      assert %{"id" => object_id, "type" => "Tombstone"} = response["object"]
      assert object_id == post.object.data["id"]
      refute Map.has_key?(response["object"], "content")
      refute Map.has_key?(response["object"], "to")
    end

    test "keeps a private Delete private", %{conn: conn} do
      author = insert(:user)

      {:ok, post} =
        CommonAPI.post(author, %{status: "Deleted private post", visibility: "private"})

      {:ok, delete} = CommonAPI.delete(post.id, author)
      path = URI.parse(delete.data["id"]).path

      conn
      |> put_req_header("accept", "application/activity+json")
      |> get(path)
      |> assert_problem_details(404)
    end

    test "keeps a local-only Delete local", %{conn: conn} do
      author = insert(:user)
      {:ok, post} = CommonAPI.post(author, %{status: "Deleted local post", visibility: "local"})
      {:ok, delete} = CommonAPI.delete(post.id, author)
      path = URI.parse(delete.data["id"]).path

      conn
      |> put_req_header("accept", "application/activity+json")
      |> get(path)
      |> assert_problem_details(404)
    end

    test "requires authentication for public Deletes when public fetching is restricted", %{
      conn: conn
    } do
      clear_config([:restrict_unauthenticated, :activities, :local], true)
      author = insert(:user)
      remote_reader = insert(:user, local: false)
      {:ok, post} = CommonAPI.post(author, %{status: "Deleted restricted public post"})
      {:ok, delete} = CommonAPI.delete(post.id, author)
      path = URI.parse(delete.data["id"]).path

      conn = put_req_header(conn, "accept", "application/activity+json")
      conn |> get(path) |> assert_problem_details(404)

      response =
        conn
        |> assign(:user, remote_reader)
        |> assign_valid_signature()
        |> get(path)
        |> json_response(200)

      assert response["id"] == delete.data["id"]
    end

    test "renders an embedded local Page as Article when Ghost verifies its Create", %{conn: conn} do
      author = insert(:user)

      ghost =
        insert(:user,
          local: false,
          nickname: "index@ghost.example",
          ap_id: "https://ghost.example/.ghost/activitypub/users/index"
        )

      insert(:instance,
        host: "ghost.example",
        metadata: %Instance.Pleroma.Instances.Metadata{
          software_name: "ghost",
          software_version: "1.2.8"
        },
        metadata_updated_at: DateTime.utc_now() |> DateTime.truncate(:second)
      )

      object_id = Endpoint.url() <> "/objects/ghost-group-create-page"

      {:ok, page} =
        Object.create(%{
          "actor" => author.ap_id,
          "attributedTo" => author.ap_id,
          "content" => "A group entry",
          "id" => object_id,
          "to" => [Pleroma.Constants.as_public()],
          "type" => "Page"
        })

      {:ok, activity, _object} =
        ActivityPub.persist(
          %{
            "actor" => author.ap_id,
            "id" => Endpoint.url() <> "/activities/ghost-group-create",
            "object" => object_id,
            "to" => [Pleroma.Constants.as_public()],
            "type" => "Create"
          },
          local: true
        )

      response =
        conn
        |> assign(:user, ghost)
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/ghost-group-create")
        |> json_response(200)

      assert response["id"] == activity.data["id"]
      assert response["object"]["id"] == object_id
      assert response["object"]["type"] == "Article"
      assert page.data["type"] == "Page"
    end

    test "it returns 404 for non-public activities", %{conn: conn} do
      activity = insert(:direct_note_activity)
      uuid = String.split(activity.data["id"], "/") |> List.last()

      conn =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/#{uuid}")

      assert json_response(conn, 404)
    end

    test "returns visible non-public messages when authenticated", %{conn: conn} do
      note = insert(:direct_note_activity)
      uuid = String.split(note.data["id"], "/") |> List.last()
      user = User.get_by_ap_id(note.data["actor"])
      marisa = insert(:user)

      assert conn
             |> assign(:user, marisa)
             |> put_req_header("accept", "application/activity+json")
             |> get("/activities/#{uuid}")
             |> json_response(404)

      assert response =
               conn
               |> assign(:user, user)
               |> put_req_header("accept", "application/activity+json")
               |> get("/activities/#{uuid}")
               |> json_response(200)

      assert response == ObjectView.render("object.json", %{object: note})
    end

    test "it caches a response", %{conn: conn} do
      activity = insert(:note_activity)
      uuid = String.split(activity.data["id"], "/") |> List.last()

      conn1 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/#{uuid}")

      assert json_response(conn1, :ok)
      assert Enum.any?(conn1.resp_headers, &(&1 == {"x-cache", "MISS from Pleroma"}))

      conn2 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/#{uuid}")

      assert json_response(conn1, :ok) == json_response(conn2, :ok)
      assert Enum.any?(conn2.resp_headers, &(&1 == {"x-cache", "HIT from Pleroma"}))
    end

    test "cached purged after activity deletion", %{conn: conn} do
      user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "cofe"})

      uuid = String.split(activity.data["id"], "/") |> List.last()

      conn1 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/#{uuid}")

      assert json_response(conn1, :ok)
      assert Enum.any?(conn1.resp_headers, &(&1 == {"x-cache", "MISS from Pleroma"}))

      Activity.delete_all_by_object_ap_id(activity.object.data["id"])

      conn2 =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/activities/#{uuid}")

      assert_problem_details(conn2, 404)
    end
  end

  describe "/inbox" do
    test "returns 400 for a NUL in signed remote JSON before queuing it", %{conn: conn} do
      data =
        File.read!("test/fixtures/mastodon-post-activity.json")
        |> Jason.decode!()
        |> put_in(["object", "content"], "before" <> <<0>> <> "after")

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/inbox", data)

      assert_problem_details(conn, 400)
      refute_enqueued(worker: ReceiverWorker)
    end

    test "it inserts an incoming activity into the database", %{conn: conn} do
      data = File.read!("test/fixtures/mastodon-post-activity.json") |> Jason.decode!()

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/inbox", data)

      assert "ok" == json_response(conn, 200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
    end

    test "accepts an actorless FeatureRequest signed by the collection owner", %{conn: conn} do
      requester = insert(:user, local: false)
      featured = insert(:user, is_discoverable: true)
      collection_uri = requester.ap_id <> "/collections/starter-pack"
      request_id = requester.ap_id <> "/feature-requests/" <> Ecto.UUID.generate()

      data = %{
        "id" => request_id,
        "instrument" => collection_uri,
        "object" => featured.ap_id,
        "to" => [featured.ap_id],
        "type" => "FeatureRequest"
      }

      with_mock Pleroma.Object.Fetcher,
        fetch_object_from_id: fn _uri ->
          {:ok, %Object{data: %{"id" => collection_uri, "attributedTo" => requester.ap_id}}}
        end do
        response =
          conn
          |> assign_valid_signature()
          |> assign(:actor_id, requester.ap_id)
          |> put_req_header("content-type", "application/activity+json")
          |> post("/inbox", data)

        assert "ok" == json_response(response, 200)
        ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      end

      assert %Activity{data: %{"actor" => actor}} = Activity.get_by_ap_id(request_id)
      assert actor == requester.ap_id

      assert Repo.get_by(FeatureAuthorization,
               user_id: featured.id,
               collection_uri: collection_uri
             )
    end

    test "rejects an actorless FeatureRequest whose ID origin differs from its signer", %{
      conn: conn
    } do
      requester = insert(:user, local: false)
      featured = insert(:user, is_discoverable: true)
      collection_uri = requester.ap_id <> "/collections/starter-pack"
      request_id = "https://different-origin.example/feature-requests/" <> Ecto.UUID.generate()

      data = %{
        "id" => request_id,
        "instrument" => collection_uri,
        "object" => featured.ap_id,
        "to" => [featured.ap_id],
        "type" => "FeatureRequest"
      }

      with_mock Pleroma.Object.Fetcher,
        fetch_object_from_id: fn _uri ->
          {:ok, %Object{data: %{"id" => collection_uri, "attributedTo" => requester.ap_id}}}
        end do
        response =
          conn
          |> assign_valid_signature()
          |> Plug.Conn.assign(:actor_id, requester.ap_id)
          |> post("/inbox", data)

        assert response.status == 400
      end

      refute Activity.get_by_ap_id(request_id)

      refute Repo.get_by(FeatureAuthorization,
               user_id: featured.id,
               collection_uri: collection_uri
             )
    end

    test "rejects an actorless FeatureRequest when its signer does not own the collection", %{
      conn: conn
    } do
      requester = insert(:user, local: false)
      other_owner = insert(:user, local: false)
      featured = insert(:user, is_discoverable: true)
      collection_uri = requester.ap_id <> "/collections/starter-pack"
      request_id = requester.ap_id <> "/feature-requests/" <> Ecto.UUID.generate()

      data = %{
        "id" => request_id,
        "instrument" => collection_uri,
        "object" => featured.ap_id,
        "to" => [featured.ap_id],
        "type" => "FeatureRequest"
      }

      with_mock Pleroma.Object.Fetcher,
        fetch_object_from_id: fn _uri ->
          {:ok, %Object{data: %{"id" => collection_uri, "attributedTo" => other_owner.ap_id}}}
        end do
        response =
          conn
          |> assign_valid_signature()
          |> assign(:actor_id, requester.ap_id)
          |> put_req_header("content-type", "application/activity+json")
          |> post("/inbox", data)

        assert "ok" == json_response(response, 200)
        ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      end

      refute Repo.get_by(FeatureAuthorization,
               user_id: featured.id,
               collection_uri: collection_uri
             )

      assert Enum.any?(Repo.all(Activity), fn activity ->
               activity.data["type"] == "Reject" and activity.data["object"] == request_id
             end)
    end

    @tag capture_log: true
    test "it inserts an incoming activity into the database" <>
           "even if we can't fetch the user but have it in our db",
         %{conn: conn} do
      user =
        insert(:user,
          ap_id: "http://mastodon.example.org/users/raymoo",
          local: false,
          last_refreshed_at: nil
        )

      data =
        File.read!("test/fixtures/mastodon-post-activity.json")
        |> Jason.decode!()
        |> Map.put("actor", user.ap_id)
        |> put_in(["object", "attributedTo"], user.ap_id)

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/inbox", data)

      assert "ok" == json_response(conn, 200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
    end

    test "unsigned internal-fetch inbox requests cannot mark their claimed actor reachable", %{
      conn: conn
    } do
      sender_url = "https://remote.example/users/alice"
      Instances.set_consistently_unreachable(sender_url)
      refute Instances.reachable?(sender_url)

      conn
      |> put_req_header("content-type", "application/activity+json")
      |> post("/internal/fetch/inbox", %{
        "actor" => sender_url,
        "id" => "https://remote.example/activities/like",
        "object" => "https://remote.example/objects/post",
        "type" => "Like"
      })

      refute Instances.reachable?(sender_url)
    end

    test "it clears `unreachable` federation status of the sender", %{conn: conn} do
      data = File.read!("test/fixtures/mastodon-post-activity.json") |> Jason.decode!()

      sender_url = data["actor"]
      Instances.set_consistently_unreachable(sender_url)
      refute Instances.reachable?(sender_url)

      conn =
        conn
        |> assign_valid_signature()
        |> assign(:actor_id, sender_url)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/inbox", data)

      assert "ok" == json_response(conn, 200)
      assert Instances.reachable?(sender_url)
    end

    test "accept follow activity", %{conn: conn} do
      clear_config([:instance, :federating], true)
      relay = Relay.get_actor()

      assert {:ok, %Activity{} = activity} = Relay.follow("https://relay.mastodon.host/actor")

      followed_relay = Pleroma.User.get_by_ap_id("https://relay.mastodon.host/actor")
      relay = refresh_record(relay)

      accept =
        File.read!("test/fixtures/relay/accept-follow.json")
        |> String.replace("{{ap_id}}", relay.ap_id)
        |> String.replace("{{activity_id}}", activity.data["id"])

      assert "ok" ==
               conn
               |> assign_valid_signature()
               |> put_req_header("content-type", "application/activity+json")
               |> post("/inbox", accept)
               |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))

      assert Pleroma.FollowingRelationship.following?(
               relay,
               followed_relay
             )

      Mix.shell(Mix.Shell.Process)

      on_exit(fn ->
        Mix.shell(Mix.Shell.IO)
      end)

      :ok = Mix.Tasks.Pleroma.Relay.run(["list"])
      assert_receive {:mix_shell, :info, ["https://relay.mastodon.host/actor"]}
    end

    @tag capture_log: true
    test "without valid signature, " <>
           "it only accepts Create activities and requires enabled federation",
         %{conn: conn} do
      data = File.read!("test/fixtures/mastodon-post-activity.json") |> Jason.decode!()
      non_create_data = File.read!("test/fixtures/mastodon-announce.json") |> Jason.decode!()

      object_id = data["object"]["id"]

      # An unsigned Create is a fetch hint, not evidence that the object exists.
      # Supply its authoritative response explicitly instead of relying on an
      # unmapped fixture URL being acknowledged despite a failed fetch.
      Tesla.Mock.mock(fn
        %{method: :get, url: ^object_id} ->
          %Tesla.Env{
            status: 200,
            body: Jason.encode!(data["object"]),
            headers: HttpRequestMock.activitypub_object_headers()
          }

        env ->
          HttpRequestMock.request(env)
      end)

      conn = put_req_header(conn, "content-type", "application/activity+json")

      clear_config([:instance, :federating], false)

      conn
      |> post("/inbox", data)
      |> json_response(403)

      conn
      |> post("/inbox", non_create_data)
      |> json_response(403)

      clear_config([:instance, :federating], true)

      ret_conn = post(conn, "/inbox", data)
      assert "ok" == json_response(ret_conn, 200)
      assert %Object{} = Object.get_by_ap_id(object_id)

      conn
      |> post("/inbox", non_create_data)
      |> json_response(400)
    end

    test "does not acknowledge an unsigned Create when the origin fetch fails", %{conn: conn} do
      data = File.read!("test/fixtures/mastodon-post-activity.json") |> Jason.decode!()
      object_id = data["object"]["id"]

      Tesla.Mock.mock(fn
        %{method: :get, url: ^object_id} ->
          %Tesla.Env{status: 503, body: "temporarily unavailable"}

        env ->
          HttpRequestMock.request(env)
      end)

      conn
      |> put_req_header("content-type", "application/activity+json")
      |> post("/inbox", data)
      |> assert_problem_details(503)

      assert Object.get_by_ap_id(object_id) == nil
      refute_enqueued(worker: ReceiverWorker)
    end

    test "rejects malformed unsigned relayed Create objects without raising", %{conn: conn} do
      clear_config([:instance, :federating], true)
      conn = put_req_header(conn, "content-type", "application/activity+json")

      for object <- [nil, "not-an-object", %{}, %{"id" => "http://127.0.0.1/private"}] do
        conn
        |> post("/inbox", %{"type" => "Create", "object" => object})
        |> json_response(400)
      end
    end

    test "accepts Add/Remove activities", %{conn: conn} do
      object_id = "c61d6733-e256-4fe1-ab13-1e369789423f"

      status =
        File.read!("test/fixtures/statuses/note.json")
        |> String.replace("{{nickname}}", "lain")
        |> String.replace("{{object_id}}", object_id)

      object_url = "https://example.com/objects/#{object_id}"

      user =
        File.read!("test/fixtures/users_mock/user.json")
        |> String.replace("{{nickname}}", "lain")

      actor = "https://example.com/users/lain"

      Tesla.Mock.mock(fn
        %{
          method: :get,
          url: ^object_url
        } ->
          %Tesla.Env{
            status: 200,
            body: status,
            headers: [{"content-type", "application/activity+json"}]
          }

        %{
          method: :get,
          url: ^actor
        } ->
          %Tesla.Env{
            status: 200,
            body: user,
            headers: [{"content-type", "application/activity+json"}]
          }

        %{method: :get, url: "https://example.com/users/lain/collections/featured"} ->
          %Tesla.Env{
            status: 200,
            body:
              "test/fixtures/users_mock/masto_featured.json"
              |> File.read!()
              |> String.replace("{{domain}}", "example.com")
              |> String.replace("{{nickname}}", "lain"),
            headers: [{"content-type", "application/activity+json"}]
          }
      end)

      data = %{
        "id" => "https://example.com/objects/d61d6733-e256-4fe1-ab13-1e369789423f",
        "actor" => actor,
        "object" => object_url,
        "target" => "https://example.com/users/lain/collections/featured",
        "type" => "Add",
        "to" => [Pleroma.Constants.as_public()]
      }

      assert "ok" ==
               conn
               |> assign_valid_signature()
               |> put_req_header("content-type", "application/activity+json")
               |> post("/inbox", data)
               |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
      user = User.get_cached_by_ap_id(data["actor"])
      assert user.pinned_objects[data["object"]]

      data = %{
        "id" => "https://example.com/objects/d61d6733-e256-4fe1-ab13-1e369789423d",
        "actor" => actor,
        "object" => object_url,
        "target" => "https://example.com/users/lain/collections/featured",
        "type" => "Remove",
        "to" => [Pleroma.Constants.as_public()]
      }

      assert "ok" ==
               conn
               |> assign_valid_signature()
               |> put_req_header("content-type", "application/activity+json")
               |> post("/inbox", data)
               |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      user = refresh_record(user)
      refute user.pinned_objects[data["object"]]
    end

    test "mastodon pin/unpin", %{conn: conn} do
      status_id = "105786274556060421"

      status =
        File.read!("test/fixtures/statuses/masto-note.json")
        |> String.replace("{{nickname}}", "lain")
        |> String.replace("{{status_id}}", status_id)

      status_url = "https://example.com/users/lain/statuses/#{status_id}"

      user =
        File.read!("test/fixtures/users_mock/user.json")
        |> String.replace("{{nickname}}", "lain")

      actor = "https://example.com/users/lain"

      Tesla.Mock.mock(fn
        %{
          method: :get,
          url: ^status_url
        } ->
          %Tesla.Env{
            status: 200,
            body: status,
            headers: [{"content-type", "application/activity+json"}]
          }

        %{
          method: :get,
          url: ^actor
        } ->
          %Tesla.Env{
            status: 200,
            body: user,
            headers: [{"content-type", "application/activity+json"}]
          }

        %{method: :get, url: "https://example.com/users/lain/collections/featured"} ->
          %Tesla.Env{
            status: 200,
            body:
              "test/fixtures/users_mock/masto_featured.json"
              |> File.read!()
              |> String.replace("{{domain}}", "example.com")
              |> String.replace("{{nickname}}", "lain"),
            headers: [{"content-type", "application/activity+json"}]
          }
      end)

      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => actor,
        "object" => status_url,
        "target" => "https://example.com/users/lain/collections/featured",
        "type" => "Add"
      }

      assert "ok" ==
               conn
               |> assign_valid_signature()
               |> put_req_header("content-type", "application/activity+json")
               |> post("/inbox", data)
               |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_object_ap_id_with_object(data["object"])
      user = User.get_cached_by_ap_id(data["actor"])
      assert user.pinned_objects[data["object"]]

      data = %{
        "actor" => actor,
        "object" => status_url,
        "target" => "https://example.com/users/lain/collections/featured",
        "type" => "Remove"
      }

      assert "ok" ==
               conn
               |> assign_valid_signature()
               |> put_req_header("content-type", "application/activity+json")
               |> post("/inbox", data)
               |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_object_ap_id_with_object(data["object"])
      user = refresh_record(user)
      refute user.pinned_objects[data["object"]]
    end
  end

  describe "/users/:nickname/inbox" do
    setup do
      data =
        File.read!("test/fixtures/mastodon-post-activity.json")
        |> Jason.decode!()

      [data: data]
    end

    test "it inserts an incoming activity into the database", %{conn: conn, data: data} do
      user = insert(:user)

      data =
        data
        |> Map.put("bto", ["https://hidden.example/users/quiet"])
        |> Map.put("bcc", [user.ap_id])
        |> Kernel.put_in(["object", "bto"], ["https://hidden.example/users/quiet"])
        |> Kernel.put_in(["object", "bcc"], [user.ap_id])

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])

      page =
        build_conn()
        |> assign(:user, user)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/inbox?page=true")
        |> json_response(200)

      assert %{"orderedItems" => items} = page
      assert Enum.any?(items, &(&1["id"] == data["id"]))

      encoded_items = Jason.encode!(items)
      refute encoded_items =~ ~s("bto")
      refute encoded_items =~ ~s("bcc")
    end

    test "it accepts incoming activities whose actor is embedded as an object", %{
      conn: conn,
      data: data
    } do
      recipient = insert(:user)
      actor_ap_id = data["actor"]

      actor =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: actor_ap_id,
          nickname: "admin@mastodon.example.org",
          inbox: actor_ap_id <> "/inbox",
          outbox_address: actor_ap_id <> "/outbox"
        )

      actor_object = %{
        "id" => actor.ap_id,
        "type" => "Group",
        "preferredUsername" => actor.nickname,
        "inbox" => actor.inbox,
        "outbox" => actor.outbox_address
      }

      data =
        data
        |> Map.put("actor", actor_object)
        |> Map.put("to", [recipient.ap_id])
        |> Map.put("cc", [])
        |> Kernel.put_in(["object", "attributedTo"], actor.ap_id)
        |> Kernel.put_in(["object", "to"], [recipient.ap_id])
        |> Kernel.put_in(["object", "cc"], [])

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{recipient.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
    end

    test "it accepts Discourse-style follow accepts addressed to the followed group", %{
      conn: conn
    } do
      recipient = insert(:user)
      group = insert(:user, local: false, actor_type: "Group")

      {:ok, follow_data, _} = Pleroma.Web.ActivityPub.Builder.follow(recipient, group)

      {:ok, follow_activity, _} =
        Pleroma.Web.ActivityPub.Pipeline.common_pipeline(follow_data, local: true)

      recipient_actor = %{
        "id" => recipient.ap_id,
        "type" => "Person",
        "preferredUsername" => recipient.nickname,
        "inbox" => recipient.ap_id <> "/inbox"
      }

      group_actor = %{
        "id" => group.ap_id,
        "type" => "Group",
        "preferredUsername" => group.nickname,
        "inbox" => group.inbox,
        "outbox" => group.outbox_address
      }

      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => group.ap_id <> "/accepts/" <> Ecto.UUID.generate(),
        "type" => "Accept",
        "actor" => group_actor,
        "to" => [group.ap_id],
        "object" => %{
          "id" => follow_activity.data["id"],
          "type" => "Follow",
          "actor" => recipient_actor,
          "object" => group_actor
        }
      }

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{recipient.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))

      assert User.following?(recipient, group)
    end

    test "it accepts messages with to as string instead of array", %{conn: conn, data: data} do
      user = insert(:user)

      data =
        data
        |> Map.put("to", user.ap_id)
        |> Map.put("cc", [])
        |> Kernel.put_in(["object", "to"], user.ap_id)
        |> Kernel.put_in(["object", "cc"], [])

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
    end

    test "it accepts messages with cc as string instead of array", %{conn: conn, data: data} do
      user = insert(:user)

      data =
        data
        |> Map.put("to", [])
        |> Map.put("cc", user.ap_id)
        |> Kernel.put_in(["object", "to"], [])
        |> Kernel.put_in(["object", "cc"], user.ap_id)

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      %Activity{} = activity = Activity.get_by_ap_id(data["id"])
      assert user.ap_id in activity.recipients
    end

    test "it accepts messages with bcc as string instead of array", %{conn: conn, data: data} do
      user = insert(:user)

      data =
        data
        |> Map.put("to", [])
        |> Map.put("cc", [])
        |> Map.put("bcc", user.ap_id)
        |> Kernel.put_in(["object", "to"], [])
        |> Kernel.put_in(["object", "cc"], [])
        |> Kernel.put_in(["object", "bcc"], user.ap_id)

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
    end

    test "it accepts announces with to as string instead of array", %{conn: conn} do
      user = insert(:user)

      {:ok, post} = CommonAPI.post(user, %{status: "hey"})
      announcer = insert(:user, local: false)

      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => announcer.ap_id,
        "id" => "#{announcer.ap_id}/statuses/19512778738411822/activity",
        "object" => post.data["object"],
        "to" => "https://www.w3.org/ns/activitystreams#Public",
        "cc" => [user.ap_id],
        "type" => "Announce"
      }

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      %Activity{} = activity = Activity.get_by_ap_id(data["id"])
      assert "https://www.w3.org/ns/activitystreams#Public" in activity.recipients
    end

    test "it accepts messages from actors that are followed by the user", %{
      conn: conn,
      data: data
    } do
      recipient = insert(:user)
      actor = insert(:user, local: false, ap_id: "http://mastodon.example.org/users/actor")

      {:ok, recipient, actor} = User.follow(recipient, actor)

      object =
        data["object"]
        |> Map.put("attributedTo", actor.ap_id)

      data =
        data
        |> Map.put("actor", actor.ap_id)
        |> Map.put("object", object)

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{recipient.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))
      assert Activity.get_by_ap_id(data["id"])
    end

    test "it rejects messages that do not address the inbox user", %{conn: conn, data: data} do
      user = insert(:user)
      other_user = insert(:user)

      data =
        data
        |> Map.put("to", [other_user.ap_id])
        |> Map.put("cc", [])
        |> Map.put("bcc", [])
        |> Kernel.put_in(["object", "to"], [other_user.ap_id])
        |> Kernel.put_in(["object", "cc"], [])
        |> Kernel.put_in(["object", "bcc"], [])

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert_problem_details(conn, 400)
      refute Activity.get_by_ap_id(data["id"])
    end

    test "it rejects signed delivery to missing or deactivated inbox users", %{
      conn: conn,
      data: data
    } do
      user = insert(:user, is_active: false)
      actor = insert(:user, local: false, ap_id: data["actor"])

      data =
        data
        |> Map.put("bcc", [user.ap_id])
        |> Kernel.put_in(["object", "bcc"], [user.ap_id])

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert_problem_details(conn, 400)
      refute Activity.get_by_ap_id(data["id"])

      data = Map.put(data, "actor", actor.ap_id <> "/missing")

      conn =
        build_conn()
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/not-real/inbox", data)

      assert_problem_details(conn, 404)
    end

    test "it rejects signed delivery from a deactivated sender", %{
      conn: conn,
      data: data
    } do
      user = insert(:user)

      actor =
        insert(:user,
          local: false,
          is_active: false,
          ap_id: "https://sender.example/users/inactive",
          inbox: "https://sender.example/users/inactive/inbox"
        )

      data =
        data
        |> Map.put("actor", actor.ap_id)
        |> Map.put("id", actor.ap_id <> "/statuses/99512778738411822/activity")
        |> Map.put("bcc", [user.ap_id])
        |> Kernel.put_in(["object", "attributedTo"], actor.ap_id)
        |> Kernel.put_in(["object", "id"], actor.ap_id <> "/statuses/99512778738411822")
        |> Kernel.put_in(["object", "bcc"], [user.ap_id])

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert_problem_details(conn, 400)
      refute Activity.get_by_ap_id(data["id"])
    end

    test "it rejects reads from other users", %{conn: conn} do
      user = insert(:user)
      other_user = insert(:user)

      conn =
        conn
        |> assign(:user, other_user)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/inbox")

      assert json_response(conn, 403)
    end

    test "it returns a note activity in a collection", %{conn: conn} do
      note_activity = insert(:direct_note_activity)
      note_object = Object.normalize(note_activity, fetch: false)
      user = User.get_cached_by_ap_id(hd(note_activity.data["to"]))

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/inbox?page=true")

      assert response(conn, 200) =~ note_object.data["content"]
    end

    test "it ignores unknown inbox pagination parameters", %{conn: conn} do
      user = insert(:user)

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/inbox?page=true&unrecognized_inbox_parameter=1")

      assert %{"type" => "OrderedCollectionPage"} = json_response(conn, 200)
    end

    test "it clears `unreachable` federation status of the sender", %{conn: conn, data: data} do
      user = insert(:user)
      data = Map.put(data, "bcc", [user.ap_id])

      sender_host = URI.parse(data["actor"]).host
      Instances.set_consistently_unreachable(sender_host)
      refute Instances.reachable?(sender_host)

      conn =
        conn
        |> assign_valid_signature()
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/inbox", data)

      assert "ok" == json_response(conn, 200)
      assert Instances.reachable?(sender_host)
    end

    @tag capture_log: true
    test "it removes all follower collections but actor's", %{conn: conn} do
      actor = insert(:user, local: false)
      recipient = insert(:user)

      to = [
        recipient.ap_id,
        recipient.follower_address,
        "https://www.w3.org/ns/activitystreams#Public"
      ]

      cc = [recipient.follower_address, actor.follower_address]

      data = %{
        "@context" => ["https://www.w3.org/ns/activitystreams"],
        "type" => "Create",
        "id" => actor.ap_id <> "/activities/1",
        "to" => to,
        "cc" => cc,
        "actor" => actor.ap_id,
        "object" => %{
          "type" => "Note",
          "to" => to,
          "cc" => cc,
          "content" => "It's a note",
          "attributedTo" => actor.ap_id,
          "id" => actor.ap_id <> "/statuses/1"
        }
      }

      conn
      |> assign_valid_signature()
      |> put_req_header("content-type", "application/activity+json")
      |> post("/users/#{recipient.nickname}/inbox", data)
      |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))

      assert activity = Activity.get_by_ap_id(data["id"])

      assert activity.id
      assert actor.follower_address in activity.recipients
      assert actor.follower_address in activity.data["cc"]

      refute recipient.follower_address in activity.recipients
      refute recipient.follower_address in activity.data["cc"]
      refute recipient.follower_address in activity.data["to"]
    end

    test "it requires authentication", %{conn: conn} do
      user = insert(:user)
      conn = put_req_header(conn, "accept", "application/activity+json")

      ret_conn = get(conn, "/users/#{user.nickname}/inbox")
      assert_problem_details(ret_conn, 401)

      ret_conn =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/inbox")

      assert json_response(ret_conn, 200)
    end

    @tag capture_log: true
    test "forwarded report", %{conn: conn} do
      admin = insert(:user, is_admin: true)
      actor = insert(:user, local: false)
      remote_domain = URI.parse(actor.ap_id).host
      reported_user = insert(:user)

      note = insert(:note_activity, user: reported_user)

      data = %{
        "@context" => [
          "https://www.w3.org/ns/activitystreams",
          "https://#{remote_domain}/schemas/litepub-0.1.jsonld",
          %{
            "@language" => "und"
          }
        ],
        "actor" => actor.ap_id,
        "cc" => [
          reported_user.ap_id
        ],
        "content" => "test",
        "context" => "context",
        "id" => "https://#{remote_domain}/activities/02be56cf-35e3-46b4-b2c6-47ae08dfee9e",
        "nickname" => reported_user.nickname,
        "object" => [
          reported_user.ap_id,
          %{
            "actor" => %{
              "actor_type" => "Person",
              "approval_pending" => false,
              "avatar" => "",
              "confirmation_pending" => false,
              "deactivated" => false,
              "display_name" => "test user",
              "id" => reported_user.id,
              "local" => false,
              "nickname" => reported_user.nickname,
              "registration_reason" => nil,
              "roles" => %{
                "admin" => false,
                "moderator" => false
              },
              "tags" => [],
              "url" => reported_user.ap_id
            },
            "content" => "",
            "id" => note.data["id"],
            "published" => note.data["published"],
            "type" => "Note"
          }
        ],
        "published" => note.data["published"],
        "state" => "open",
        "to" => [],
        "type" => "Flag"
      }

      conn
      |> assign_valid_signature()
      |> put_req_header("content-type", "application/activity+json")
      |> post("/users/#{reported_user.nickname}/inbox", data)
      |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))

      assert Pleroma.Repo.aggregate(Activity, :count, :id) == 2

      ObanHelpers.perform_all()

      Swoosh.TestAssertions.assert_email_sent(
        to: {admin.name, admin.email},
        html_body: ~r/Reported Account:/i
      )
    end

    @tag capture_log: true
    test "forwarded report from mastodon", %{conn: conn} do
      admin = insert(:user, is_admin: true)
      actor = insert(:user, local: false)
      remote_domain = URI.parse(actor.ap_id).host
      remote_actor = "https://#{remote_domain}/actor"
      [reported_user, another] = insert_list(2, :user)

      note = insert(:note_activity, user: reported_user)

      Pleroma.Web.CommonAPI.favorite(another, note.id)

      mock_json_body =
        "test/fixtures/mastodon/application_actor.json"
        |> File.read!()
        |> String.replace("{{DOMAIN}}", remote_domain)

      Tesla.Mock.mock(fn %{url: ^remote_actor} ->
        %Tesla.Env{
          status: 200,
          body: mock_json_body,
          headers: [{"content-type", "application/activity+json"}]
        }
      end)

      data = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "actor" => remote_actor,
        "content" => "test report",
        "id" => "https://#{remote_domain}/e3b12fd1-948c-446e-b93b-a5e67edbe1d8",
        "object" => [
          reported_user.ap_id,
          note.data["object"]
        ],
        "type" => "Flag"
      }

      conn
      |> assign_valid_signature()
      |> put_req_header("content-type", "application/activity+json")
      |> post("/users/#{reported_user.nickname}/inbox", data)
      |> json_response(200)

      ObanHelpers.perform(all_enqueued(worker: ReceiverWorker))

      flag_activity = "Flag" |> Pleroma.Activity.Queries.by_type() |> Pleroma.Repo.one()
      reported_user_ap_id = reported_user.ap_id

      [^reported_user_ap_id, flag_data] = flag_activity.data["object"]

      Enum.each(~w(actor content id published type), &Map.has_key?(flag_data, &1))
      ObanHelpers.perform_all()

      Swoosh.TestAssertions.assert_email_sent(
        to: {admin.name, admin.email},
        html_body: ~r/#{note.data["object"]}/i
      )
    end
  end

  describe "GET /users/:nickname/outbox" do
    test "rejects invalid cursor text before querying the outbox", %{conn: conn} do
      user = insert(:user)
      outbox = user.ap_id <> "/outbox"
      malformed = "nostr_" <> String.duplicate("a", 24)

      for cursor <- [
            {"max_id", malformed},
            {"min_id", "short"},
            {"since_id", String.duplicate("z", 22)},
            {"max_id[]", "123"}
          ] do
        result =
          conn
          |> put_req_header("accept", "application/activity+json")
          |> get(outbox <> "?" <> URI.encode_query([{"page", "true"}, cursor]))
          |> json_response(400)

        assert result["detail"] == "Invalid outbox pagination cursor"
      end

      conn
      |> put_req_header("accept", "application/activity+json")
      |> get(outbox <> "?page=true&since_id=1")
      |> json_response(200)
    end

    test "it paginates correctly", %{conn: conn} do
      user = insert(:user)
      conn = assign(conn, :user, user)
      outbox_endpoint = user.ap_id <> "/outbox"

      posts =
        for i <- 0..25 do
          {:ok, activity} = CommonAPI.post(user, %{status: "post #{i}"})
          activity
        end

      result =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get(outbox_endpoint <> "?page=true&unrelated=should-not-propagate")
        |> json_response(200)

      result_ids = Enum.map(result["orderedItems"], fn x -> x["id"] end)
      assert length(result["orderedItems"]) == 20
      assert length(result_ids) == 20
      assert result["next"]
      assert URI.decode_query(URI.parse(result["next"]).query)["max_id"] == Enum.at(posts, 6).id
      assert String.starts_with?(result["next"], outbox_endpoint)

      refute Enum.any?(~w[id next prev], fn key ->
               String.contains?(result[key], "unrelated")
             end)

      result_next =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get(result["next"])
        |> json_response(200)

      result_next_ids = Enum.map(result_next["orderedItems"], fn x -> x["id"] end)
      assert length(result_next["orderedItems"]) == 6
      assert length(result_next_ids) == 6
      refute Enum.find(result_next_ids, fn x -> x in result_ids end)
      refute Enum.find(result_ids, fn x -> x in result_next_ids end)
      assert String.starts_with?(result["id"], outbox_endpoint)

      result_next_again =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get(result_next["id"])
        |> json_response(200)

      assert result_next == result_next_again
    end

    test "it returns 200 even if there're no activities", %{conn: conn} do
      user = insert(:user)
      outbox_endpoint = user.ap_id <> "/outbox"

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("accept", "application/activity+json")
        |> get(outbox_endpoint)

      result = json_response(conn, 200)
      assert outbox_endpoint == result["id"]
    end

    test "it briefly caches the visibility-aware collection root total", %{conn: conn} do
      user = insert(:user)
      {:ok, _activity} = CommonAPI.post(user, %{status: "cached outbox total"})

      result =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get(user.ap_id <> "/outbox")
        |> json_response(200)

      assert result["totalItems"] == 1

      assert {:ok, 1} =
               Cachex.get(:web_resp_cache, {:activity_pub_outbox_total, user.id, nil})
    end

    test "it returns a local note activity when authenticated as local user", %{conn: conn} do
      user = insert(:user)
      reader = insert(:user)
      {:ok, note_activity} = CommonAPI.post(user, %{status: "mew mew", visibility: "local"})
      ap_id = note_activity.data["id"]

      resp =
        conn
        |> assign(:user, reader)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/outbox?page=true")
        |> json_response(200)

      assert %{"orderedItems" => [%{"id" => ^ap_id}]} = resp
    end

    test "it does not return a local note activity when unauthenticated", %{conn: conn} do
      user = insert(:user)
      {:ok, _note_activity} = CommonAPI.post(user, %{status: "mew mew", visibility: "local"})

      resp =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/outbox?page=true")
        |> json_response(200)

      assert %{"orderedItems" => []} = resp
    end

    test "it returns a note activity in a collection", %{conn: conn} do
      note_activity = insert(:note_activity)
      note_object = Object.normalize(note_activity, fetch: false)
      user = User.get_cached_by_ap_id(note_activity.data["actor"])

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/outbox?page=true")

      assert response(conn, 200) =~ note_object.data["content"]
    end

    test "it returns an announce activity in a collection", %{conn: conn} do
      announce_activity = insert(:announce_activity)
      user = User.get_cached_by_ap_id(announce_activity.data["actor"])

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("accept", "application/activity+json")
        |> get("/users/#{user.nickname}/outbox?page=true")

      assert response(conn, 200) =~ announce_activity.data["object"]
    end

    test "one unrenderable activity does not fail the complete collection" do
      valid_activity = insert(:note_activity)

      malformed_activity = %Activity{
        id: Ecto.UUID.generate(),
        data: nil
      }

      result =
        UserView.render("activity_collection_page.json", %{
          activities: [malformed_activity, valid_activity],
          iri: "https://example.com/users/alice/outbox",
          pagination: %{}
        })

      assert [%{"id" => valid_id}] = result["orderedItems"]
      assert valid_id == valid_activity.data["id"]
    end

    test "It returns poll Answers when authenticated", %{conn: conn} do
      poller = insert(:user)
      voter = insert(:user)

      {:ok, activity} =
        CommonAPI.post(poller, %{
          status: "suya...",
          poll: %{options: ["suya", "suya.", "suya.."], expires_in: 10}
        })

      assert question = Object.normalize(activity, fetch: false)

      {:ok, [activity], _object} = CommonAPI.vote(voter, question, [1])

      assert outbox_get =
               conn
               |> assign(:user, voter)
               |> put_req_header("accept", "application/activity+json")
               |> get(voter.ap_id <> "/outbox?page=true")
               |> json_response(200)

      assert [answer_outbox] = outbox_get["orderedItems"]
      assert answer_outbox["id"] == activity.data["id"]
    end
  end

  describe "POST /users/:nickname/outbox (C2S)" do
    setup do: clear_config([:instance, :limit])

    setup do
      [
        activity: %{
          "@context" => "https://www.w3.org/ns/activitystreams",
          "type" => "Create",
          "object" => %{
            "type" => "Note",
            "content" => "AP C2S test",
            "to" => "https://www.w3.org/ns/activitystreams#Public",
            "cc" => []
          }
        }
      ]
    end

    test "it rejects posts from other users / unauthenticated users", %{
      conn: conn,
      activity: activity
    } do
      user = insert(:user)
      other_user = insert(:user)
      conn = put_req_header(conn, "content-type", "application/activity+json")

      conn
      |> post("/users/#{user.nickname}/outbox", activity)
      |> assert_problem_details(401)

      conn
      |> assign(:user, other_user)
      |> post("/users/#{user.nickname}/outbox", activity)
      |> assert_problem_details(403)
    end

    test "it inserts an incoming create activity into the database", %{
      conn: conn,
      activity: activity
    } do
      user = insert(:user)

      result =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(201)

      assert Activity.get_by_ap_id(result["id"])
      assert result["object"]
      assert %Object{data: object} = Object.normalize(result["object"], fetch: false)
      assert object["content"] == activity["object"]["content"]
    end

    test "it rejects anything beyond 'Note' creations", %{conn: conn, activity: activity} do
      user = insert(:user)

      activity =
        activity
        |> put_in(["object", "type"], "Benis")

      _result =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(400)
    end

    test "it inserts an incoming sensitive activity into the database", %{
      conn: conn,
      activity: activity
    } do
      user = insert(:user)
      conn = assign(conn, :user, user)
      object = Map.put(activity["object"], "sensitive", true)
      activity = Map.put(activity, "object", object)

      response =
        conn
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(201)

      assert Activity.get_by_ap_id(response["id"])
      assert response["object"]
      assert %Object{data: response_object} = Object.normalize(response["object"], fetch: false)
      assert response_object["sensitive"] == true
      assert response_object["content"] == activity["object"]["content"]

      representation =
        conn
        |> put_req_header("accept", "application/activity+json")
        |> get(response["id"])
        |> json_response(200)

      assert representation["object"]["sensitive"] == true
    end

    test "it rejects an incoming activity with bogus type", %{conn: conn, activity: activity} do
      user = insert(:user)
      activity = Map.put(activity, "type", "BadType")

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", activity)

      assert json_response(conn, 400)
    end

    test "it erects a tombstone when receiving a delete activity", %{conn: conn} do
      note_activity = insert(:note_activity)
      note_object = Object.normalize(note_activity, fetch: false)
      user = User.get_cached_by_ap_id(note_activity.data["actor"])

      data = %{
        "type" => "Delete",
        "object" => %{
          "id" => note_object.data["id"]
        }
      }

      result =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", data)
        |> json_response(201)

      assert Activity.get_by_ap_id(result["id"])

      assert object = Object.get_by_ap_id(note_object.data["id"])
      assert object.data["type"] == "Tombstone"
    end

    test "it rejects delete activity of object from other actor", %{conn: conn} do
      note_activity = insert(:note_activity)
      note_object = Object.normalize(note_activity, fetch: false)
      user = insert(:user)

      data = %{
        type: "Delete",
        object: %{
          id: note_object.data["id"]
        }
      }

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", data)

      assert json_response(conn, 403)
    end

    test "it rejects update activity of object from other actor", %{conn: conn} do
      note_activity = insert(:note_activity)
      note_object = Object.normalize(note_activity, fetch: false)
      user = insert(:user)

      data = %{
        type: "Update",
        object: %{
          id: note_object.data["id"]
        }
      }

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", data)

      assert json_response(conn, 400)
      assert note_object == Object.normalize(note_activity, fetch: false)
    end

    test "it rejects like activity to object invisible to actor", %{conn: conn} do
      user = insert(:user)
      stranger = insert(:user, local: true)
      {:ok, post} = CommonAPI.post(user, %{status: "cofe", visibility: "private"})

      assert Pleroma.Web.ActivityPub.Visibility.is_private?(post)

      post_object = Object.normalize(post, fetch: false)

      data = %{
        type: "Like",
        object: %{
          id: post_object.data["id"]
        }
      }

      conn =
        conn
        |> assign(:user, stranger)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{stranger.nickname}/outbox", data)

      assert json_response(conn, 403)
    end

    test "it rejects announce activity to object invisible to actor", %{conn: conn} do
      user = insert(:user)
      stranger = insert(:user, local: true)
      {:ok, post} = CommonAPI.post(user, %{status: "cofe", visibility: "private"})

      assert Pleroma.Web.ActivityPub.Visibility.is_private?(post)

      post_object = Object.normalize(post, fetch: false)

      data = %{
        type: "Announce",
        object: %{
          id: post_object.data["id"]
        }
      }

      conn =
        conn
        |> assign(:user, stranger)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{stranger.nickname}/outbox", data)

      assert json_response(conn, 403)
    end

    test "it rejects emojireact activity to object invisible to actor", %{conn: conn} do
      user = insert(:user)
      stranger = insert(:user, local: true)
      {:ok, post} = CommonAPI.post(user, %{status: "cofe", visibility: "private"})

      assert Pleroma.Web.ActivityPub.Visibility.is_private?(post)

      post_object = Object.normalize(post, fetch: false)

      data = %{
        type: "EmojiReact",
        object: %{
          id: post_object.data["id"]
        },
        content: "\u{1F600}"
      }

      conn =
        conn
        |> assign(:user, stranger)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{stranger.nickname}/outbox", data)

      assert json_response(conn, 403)
    end

    test "it rejects updating Actor's profile", %{conn: conn} do
      user = insert(:user, local: true)

      user_object = Pleroma.Web.ActivityPub.UserView.render("user.json", %{user: user})
      user_object_new = Map.put(user_object, "name", "lain")

      data = %{
        type: "Update",
        object: user_object_new
      }

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/json")
        |> post("/users/#{user.nickname}/outbox", data)

      updated_user_object = Pleroma.Web.ActivityPub.UserView.render("user.json", %{user: user})

      assert updated_user_object == user_object
      assert json_response(conn, 400)
    end

    test "it rejects updating Actor's publicKey", %{conn: conn} do
      user = insert(:user, local: true)

      {:ok, pem} = Pleroma.Keys.generate_rsa_pem()
      {:ok, _, public_key} = Pleroma.Keys.keys_from_pem(pem)
      public_key = :public_key.pem_entry_encode(:SubjectPublicKeyInfo, public_key)
      public_key = :public_key.pem_encode([public_key])

      user_object = Pleroma.Web.ActivityPub.UserView.render("user.json", %{user: user})
      user_object_public_key = Map.fetch!(user_object, "publicKey")
      user_object_public_key = Map.put(user_object_public_key, "publicKeyPem", public_key)
      user_object_new = Map.put(user_object, "publicKey", user_object_public_key)

      refute user_object == user_object_new

      data = %{
        type: "Update",
        object: user_object_new
      }

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/json")
        |> post("/users/#{user.nickname}/outbox", data)

      new_user_object = Pleroma.Web.ActivityPub.UserView.render("user.json", %{user: user})

      assert user_object == new_user_object
      assert json_response(conn, 400)
    end

    test "it increases like count when receiving a like action", %{conn: conn} do
      note_activity = insert(:note_activity)
      note_object = Object.normalize(note_activity, fetch: false)
      user = User.get_cached_by_ap_id(note_activity.data["actor"])

      data = %{
        type: "Like",
        object: %{
          id: note_object.data["id"]
        }
      }

      conn =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", data)

      result = json_response(conn, 201)
      assert Activity.get_by_ap_id(result["id"])

      assert object = Object.get_by_ap_id(note_object.data["id"])
      assert object.data["like_count"] == 1
    end

    test "it doesn't spreads faulty attributedTo or actor fields", %{
      conn: conn,
      activity: activity
    } do
      reimu = insert(:user, nickname: "reimu")
      cirno = insert(:user, nickname: "cirno")

      assert reimu.ap_id
      assert cirno.ap_id

      activity =
        activity
        |> put_in(["object", "actor"], reimu.ap_id)
        |> put_in(["object", "attributedTo"], reimu.ap_id)
        |> put_in(["actor"], reimu.ap_id)
        |> put_in(["attributedTo"], reimu.ap_id)

      _reimu_outbox =
        conn
        |> assign(:user, cirno)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{reimu.nickname}/outbox", activity)
        |> json_response(403)

      cirno_outbox =
        conn
        |> assign(:user, cirno)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{cirno.nickname}/outbox", activity)
        |> json_response(201)

      assert cirno_outbox["attributedTo"] == nil
      assert cirno_outbox["actor"] == cirno.ap_id

      assert cirno_object = Object.normalize(cirno_outbox["object"], fetch: false)
      assert cirno_object.data["actor"] == cirno.ap_id
      assert cirno_object.data["attributedTo"] == cirno.ap_id
    end

    test "Character limitation", %{conn: conn, activity: activity} do
      clear_config([:instance, :limit], 5)
      user = insert(:user)

      result =
        conn
        |> assign(:user, user)
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(400)

      assert %{"status" => 400, "type" => "about:blank"} = result
    end

    test "it is rate limited", %{conn: conn, activity: activity} do
      clear_config([:rate_limit, :statuses_actions], {60_000, 2})
      user = insert(:user)
      conn = put_req_header(conn, "content-type", "application/activity+json")

      for _ <- 1..2 do
        conn
        |> assign(:user, user)
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(201)
      end

      result =
        conn
        |> assign(:user, user)
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(429)

      assert %{"status" => 429, "detail" => "Throttled"} = result
    end

    test "it shares the rate limit with the Mastodon API", %{activity: activity} do
      clear_config([:rate_limit, :statuses_actions], {60_000, 2})
      %{user: user, conn: conn} = oauth_access(["write"])

      for _ <- 1..2 do
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/statuses", %{status: "cofe"})
        |> json_response(200)
      end

      result =
        conn
        |> put_req_header("content-type", "application/activity+json")
        |> post("/users/#{user.nickname}/outbox", activity)
        |> json_response(429)

      assert %{"status" => 429, "detail" => "Throttled"} = result
    end
  end

  describe "/relay/followers" do
    test "it returns relay followers", %{conn: conn} do
      relay_actor = Relay.get_actor()
      user = insert(:user)
      User.follow(user, relay_actor)

      result =
        conn
        |> get("/relay/followers")
        |> json_response(200)

      assert result["first"]["orderedItems"] == [user.ap_id]
    end

    test "on non-federating instance, it returns 404", %{conn: conn} do
      clear_config([:instance, :federating], false)
      user = insert(:user)

      conn
      |> assign(:user, user)
      |> get("/relay/followers")
      |> json_response(404)
    end
  end

  describe "/relay/following" do
    test "it returns relay following", %{conn: conn} do
      result =
        conn
        |> get("/relay/following")
        |> json_response(200)

      assert result["first"]["orderedItems"] == []
    end

    test "on non-federating instance, it returns 404", %{conn: conn} do
      clear_config([:instance, :federating], false)
      user = insert(:user)

      conn
      |> assign(:user, user)
      |> get("/relay/following")
      |> json_response(404)
    end
  end

  describe "/users/:nickname/followers" do
    test "it returns the followers in a collection", %{conn: conn} do
      user = insert(:user)
      user_two = insert(:user)
      User.follow(user, user_two)

      result =
        conn
        |> assign(:user, user_two)
        |> get("/users/#{user_two.nickname}/followers")
        |> json_response(200)

      assert result["first"]["orderedItems"] == [user.ap_id]
    end

    test "it returns a uri if the user has 'hide_followers' set", %{conn: conn} do
      user = insert(:user)
      user_two = insert(:user, hide_followers: true)
      User.follow(user, user_two)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user_two.nickname}/followers")
        |> json_response(200)

      assert is_binary(result["first"])
    end

    test "it returns a count-only page when followers are hidden from another user",
         %{conn: conn} do
      user = insert(:user)
      other_user = insert(:user, hide_followers: true)
      User.follow(user, other_user)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{other_user.nickname}/followers?page=1")
        |> json_response(200)

      assert result["totalItems"] == 1
      assert result["orderedItems"] == []
      assert result["results"] == []
      refute Map.has_key?(result, "prev")
      refute Map.has_key?(result, "next")
    end

    test "it renders the page, if the user has 'hide_followers' set and the request is authenticated with the same user",
         %{conn: conn} do
      user = insert(:user, hide_followers: true)
      other_user = insert(:user)
      {:ok, _other_user, user, _activity} = CommonAPI.follow(other_user, user)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/followers?page=1")
        |> json_response(200)

      assert result["totalItems"] == 1
      assert result["orderedItems"] == [other_user.ap_id]
    end

    test "it works for more than 10 users", %{conn: conn} do
      user = insert(:user)

      Enum.each(1..15, fn _ ->
        other_user = insert(:user)
        User.follow(other_user, user)
      end)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/followers")
        |> json_response(200)

      assert length(result["first"]["orderedItems"]) == 10
      assert result["first"]["totalItems"] == 15
      assert result["totalItems"] == 15

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/followers?page=2")
        |> json_response(200)

      assert length(result["orderedItems"]) == 5
      assert result["totalItems"] == 15
    end

    test "does not require authentication", %{conn: conn} do
      user = insert(:user)

      conn
      |> get("/users/#{user.nickname}/followers")
      |> json_response(200)
    end
  end

  describe "/users/:nickname/following" do
    test "it returns the following in a collection", %{conn: conn} do
      user = insert(:user)
      user_two = insert(:user)
      User.follow(user, user_two)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/following")
        |> json_response(200)

      assert result["first"]["orderedItems"] == [user_two.ap_id]
    end

    test "it returns a uri if the user has 'hide_follows' set", %{conn: conn} do
      user = insert(:user)
      user_two = insert(:user, hide_follows: true)
      User.follow(user, user_two)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user_two.nickname}/following")
        |> json_response(200)

      assert is_binary(result["first"])
    end

    test "it returns a 403 error on pages, if the user has 'hide_follows' set and the request is from another user",
         %{conn: conn} do
      user = insert(:user)
      user_two = insert(:user, hide_follows: true)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user_two.nickname}/following?page=1")

      assert result.status == 403
      assert_problem_details(result, 403)
    end

    test "it renders the page, if the user has 'hide_follows' set and the request is authenticated with the same user",
         %{conn: conn} do
      user = insert(:user, hide_follows: true)
      other_user = insert(:user)
      {:ok, user, _other_user, _activity} = CommonAPI.follow(user, other_user)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/following?page=1")
        |> json_response(200)

      assert result["totalItems"] == 1
      assert result["orderedItems"] == [other_user.ap_id]
    end

    test "it works for more than 10 users", %{conn: conn} do
      user = insert(:user)

      Enum.each(1..15, fn _ ->
        user = User.get_cached_by_id(user.id)
        other_user = insert(:user)
        User.follow(user, other_user)
      end)

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/following")
        |> json_response(200)

      assert length(result["first"]["orderedItems"]) == 10
      assert result["first"]["totalItems"] == 15
      assert result["totalItems"] == 15

      result =
        conn
        |> assign(:user, user)
        |> get("/users/#{user.nickname}/following?page=2")
        |> json_response(200)

      assert length(result["orderedItems"]) == 5
      assert result["totalItems"] == 15
    end

    test "does not require authentication", %{conn: conn} do
      user = insert(:user)

      conn
      |> get("/users/#{user.nickname}/following")
      |> json_response(200)
    end
  end

  describe "delivery tracking" do
    test "it tracks a signed object fetch", %{conn: conn} do
      user = insert(:user, local: false)
      activity = insert(:note_activity)
      object = Object.normalize(activity, fetch: false)

      object_path = String.trim_leading(object.data["id"], Pleroma.Web.Endpoint.url())

      conn
      |> put_req_header("accept", "application/activity+json")
      |> assign(:user, user)
      |> get(object_path)
      |> json_response(200)

      assert Delivery.get(object.id, user.id)
    end

    test "it tracks a signed activity fetch", %{conn: conn} do
      user = insert(:user, local: false)
      activity = insert(:note_activity)
      object = Object.normalize(activity, fetch: false)

      activity_path = String.trim_leading(activity.data["id"], Pleroma.Web.Endpoint.url())

      conn
      |> put_req_header("accept", "application/activity+json")
      |> assign(:user, user)
      |> get(activity_path)
      |> json_response(200)

      assert Delivery.get(object.id, user.id)
    end

    test "it tracks a signed object fetch when the json is cached", %{conn: conn} do
      user = insert(:user, local: false)
      other_user = insert(:user, local: false)
      activity = insert(:note_activity)
      object = Object.normalize(activity, fetch: false)

      object_path = String.trim_leading(object.data["id"], Pleroma.Web.Endpoint.url())

      conn
      |> put_req_header("accept", "application/activity+json")
      |> assign(:user, user)
      |> get(object_path)
      |> json_response(200)

      build_conn()
      |> put_req_header("accept", "application/activity+json")
      |> assign(:user, other_user)
      |> get(object_path)
      |> json_response(200)

      assert Delivery.get(object.id, user.id)
      assert Delivery.get(object.id, other_user.id)
    end

    test "it tracks a signed activity fetch when the json is cached", %{conn: conn} do
      user = insert(:user, local: false)
      other_user = insert(:user, local: false)
      activity = insert(:note_activity)
      object = Object.normalize(activity, fetch: false)

      activity_path = String.trim_leading(activity.data["id"], Pleroma.Web.Endpoint.url())

      conn
      |> put_req_header("accept", "application/activity+json")
      |> assign(:user, user)
      |> get(activity_path)
      |> json_response(200)

      build_conn()
      |> put_req_header("accept", "application/activity+json")
      |> assign(:user, other_user)
      |> get(activity_path)
      |> json_response(200)

      assert Delivery.get(object.id, user.id)
      assert Delivery.get(object.id, other_user.id)
    end
  end

  describe "Additional ActivityPub C2S endpoints" do
    test "GET /api/ap/whoami", %{conn: conn} do
      user = insert(:user)

      conn =
        conn
        |> assign(:user, user)
        |> get("/api/ap/whoami")

      user = User.get_cached_by_id(user.id)

      assert UserView.render("user.json", %{user: user}) == json_response(conn, 200)

      conn
      |> get("/api/ap/whoami")
      |> assert_problem_details(401)
    end

    setup do: clear_config([:media_proxy])
    setup do: clear_config([Pleroma.Upload])

    test "POST /api/ap/upload_media", %{conn: conn} do
      user = insert(:user)

      desc = "Description of the image"

      image = %Plug.Upload{
        content_type: "image/jpeg",
        path: Path.absname("test/fixtures/image.jpg"),
        filename: "an_image.jpg"
      }

      object =
        conn
        |> assign(:user, user)
        |> post("/api/ap/upload_media", %{"file" => image, "description" => desc})
        |> json_response(:created)

      assert object["name"] == desc
      assert object["type"] == "Document"
      assert object["actor"] == user.ap_id
      assert [%{"href" => object_href, "mediaType" => object_mediatype}] = object["url"]
      assert is_binary(object_href)
      assert object_mediatype == "image/jpeg"
      assert String.ends_with?(object_href, ".jpg")

      activity_request = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type" => "Create",
        "object" => %{
          "type" => "Note",
          "content" => "AP C2S test, attachment",
          "attachment" => [object],
          "to" => "https://www.w3.org/ns/activitystreams#Public",
          "cc" => []
        }
      }

      activity_response =
        conn
        |> assign(:user, user)
        |> post("/users/#{user.nickname}/outbox", activity_request)
        |> json_response(:created)

      assert activity_response["id"]
      assert activity_response["object"]
      assert activity_response["actor"] == user.ap_id

      assert %Object{data: %{"attachment" => [attachment]}} =
               Object.normalize(activity_response["object"], fetch: false)

      assert attachment["type"] == "Document"
      assert attachment["name"] == desc

      assert [
               %{
                 "href" => ^object_href,
                 "type" => "Link",
                 "mediaType" => ^object_mediatype
               }
             ] = attachment["url"]

      # Fails if unauthenticated
      conn
      |> post("/api/ap/upload_media", %{"file" => image, "description" => desc})
      |> assert_problem_details(401)
    end
  end

  test "pinned collection", %{conn: conn} do
    clear_config([:instance, :max_pinned_statuses], 2)
    user = insert(:user)
    objects = insert_list(2, :note, user: user)

    Enum.reduce(objects, user, fn %{data: %{"id" => object_id}}, user ->
      {:ok, updated} = User.add_pinned_object_id(user, object_id)
      updated
    end)

    %{nickname: nickname, featured_address: featured_address, pinned_objects: pinned_objects} =
      refresh_record(user)

    %{"id" => ^featured_address, "orderedItems" => items, "totalItems" => 2} =
      conn
      |> get("/users/#{nickname}/collections/featured")
      |> json_response(200)

    object_ids = Enum.map(items, & &1["id"])

    assert Enum.all?(pinned_objects, fn {obj_id, _} ->
             obj_id in object_ids
           end)
  end

  test "local object reaction collections expose PeerTube rate counts", %{conn: conn} do
    object = insert(:note)
    object_id = object.data["id"]
    uuid = object_id |> URI.parse() |> Map.fetch!(:path) |> Path.basename()
    likes_id = object_id <> "/likes"
    dislikes_id = object_id <> "/dislikes"

    object
    |> Ecto.Changeset.change(
      data:
        object.data
        |> Map.put("like_count", 2)
        |> Map.put("likes", [
          "https://remote.example/users/one",
          "https://remote.example/users/two"
        ])
        |> Map.put("reactions", [["👎", ["https://remote.example/users/three"], nil]])
    )
    |> Pleroma.Repo.update!()

    assert %{
             "id" => ^likes_id,
             "type" => "OrderedCollection",
             "totalItems" => 2
           } =
             conn
             |> get("/objects/#{uuid}/likes")
             |> json_response(200)

    assert %{
             "id" => ^dislikes_id,
             "type" => "OrderedCollection",
             "totalItems" => 1
           } =
             conn
             |> recycle()
             |> get("/objects/#{uuid}/dislikes")
             |> json_response(200)
  end

  test "local group moderators collection", %{conn: conn} do
    owner = insert(:user)
    moderator = insert(:user)

    {:ok, group} =
      Pleroma.Web.FederatedTarget.create_local_group(owner, %{
        "display_name" => "Federated Mods",
        "name" => "federated_mods"
      })

    {:ok, _memberships} = GroupMembership.promote(owner, group, [moderator], "moderator")

    %{"id" => collection_id, "orderedItems" => items, "totalItems" => 2} =
      conn
      |> get("/users/#{group.nickname}/collections/moderators")
      |> json_response(200)

    assert collection_id == "#{group.ap_id}/collections/moderators"
    assert owner.ap_id in items
    assert moderator.ap_id in items
  end
end

# end of activity_pub_controller_test.exs
