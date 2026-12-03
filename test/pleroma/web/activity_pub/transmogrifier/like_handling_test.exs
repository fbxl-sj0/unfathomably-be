# Pleroma: A lightweight social networking server
# Copyright Ãƒâ€šÃ‚Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably incoming ActivityPub qualification
# File: like_handling_test.exs
# Purpose: Verify ordinary and group-wrapped reactions with origin verification.
# Does not weaken object-fetch authorization or contact production peers.
defmodule Pleroma.Web.ActivityPub.Transmogrifier.LikeHandlingTest do
  use Pleroma.DataCase, async: false

  require Pleroma.Constants

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup_all do: clear_config([:instance, :federating], true)

  test "it works for incoming likes" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "hello"})

    data =
      File.read!("test/fixtures/mastodon-like.json")
      |> Jason.decode!()
      |> Map.put("object", activity.data["object"])

    _actor = insert(:user, ap_id: data["actor"], local: false)

    {:ok, %Activity{data: data, local: false} = activity} = Transmogrifier.handle_incoming(data)

    refute Enum.empty?(activity.recipients)

    assert data["actor"] == "http://mastodon.example.org/users/admin"
    assert data["type"] == "Like"
    assert data["id"] == "http://mastodon.example.org/users/admin#likes/2"
    assert data["object"] == activity.data["object"]
  end

  @tag capture_log: true
  test "it rejects malformed incoming likes without raising" do
    actor =
      insert(:user,
        local: false,
        ap_id: "https://malformed-like.example/users/alice",
        follower_address: "https://malformed-like.example/users/alice/followers"
      )

    data = %{
      "id" => "https://malformed-like.example/activities/like/1",
      "actor" => actor.ap_id,
      "object" => %{"type" => "Note", "content" => "missing id"},
      "published" => "2026-06-29T00:00:00Z",
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [],
      "type" => "Like"
    }

    assert {:error, _} = Transmogrifier.handle_incoming(data)
  end

  test "it derives context for a Like unwrapped from a group Announce" do
    user = insert(:user)
    liker = insert(:user, local: false, ap_id: "https://lemmy.example/u/liker")

    group =
      insert(:user,
        actor_type: "Group",
        local: false,
        ap_id: "https://lemmy.example/c/community",
        follower_address: "https://lemmy.example/c/community/followers"
      )

    {:ok, activity} = CommonAPI.post(user, %{status: "hello"})
    object = Object.normalize(activity)

    object =
      object
      |> Ecto.Changeset.change(data: Map.delete(object.data, "context"))
      |> Pleroma.Repo.update!()

    like = %{
      "id" => "https://lemmy.example/activities/like/1",
      "actor" => liker.ap_id,
      "object" => object.data["id"],
      "audience" => group.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.ap_id],
      "type" => "Like"
    }

    # A group forwards another actor's reaction. The origin still needs to
    # corroborate that activity before the group envelope can be trusted.
    like_id = like["id"]

    Tesla.Mock.mock(fn %{method: :get, url: ^like_id} ->
      %Tesla.Env{
        status: 200,
        url: like_id,
        headers: HttpRequestMock.activitypub_object_headers(),
        body: Jason.encode!(like)
      }
    end)

    announce = %{
      "id" => "https://lemmy.example/activities/announce/like/1",
      "actor" => group.ap_id,
      "object" => like,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.follower_address],
      "type" => "Announce"
    }

    assert {:ok, %Activity{data: data}} = Transmogrifier.handle_incoming(announce)
    assert data["context"] == object.data["id"]
    assert data["audience"] == [group.ap_id]
  end

  test "it resolves an alternate frontend canonical before applying a group reaction" do
    clear_config([:instance, :federating], true)

    alias_url = "https://scribe.example/comment/12373026"
    canonical_url = "https://midwest.example/comment/50705317"
    like_id = "https://lemmy.example/activities/like/1"

    author =
      insert(:user,
        local: false,
        ap_id: "https://midwest.example/u/author",
        follower_address: "https://midwest.example/u/author/followers"
      )

    liker =
      insert(:user,
        local: false,
        ap_id: "https://lemmy.example/u/liker",
        follower_address: "https://lemmy.example/u/liker/followers"
      )

    group =
      insert(:user,
        actor_type: "Group",
        local: false,
        ap_id: "https://ani.example/c/animemes",
        follower_address: "https://ani.example/c/animemes/followers"
      )

    canonical_object = %{
      "id" => canonical_url,
      "type" => "Note",
      "actor" => author.ap_id,
      "attributedTo" => author.ap_id,
      "audience" => group.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.ap_id],
      "context" => canonical_url,
      "content" => "<p>Canonical discussion comment.</p>",
      "published" => "2026-08-12T00:00:00Z"
    }

    like = %{
      "id" => like_id,
      "type" => "Like",
      "actor" => liker.ap_id,
      "object" => alias_url,
      "audience" => group.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.ap_id]
    }

    Tesla.Mock.mock(fn
      %{method: :get, url: ^like_id} ->
        %Tesla.Env{
          status: 200,
          url: like_id,
          headers: HttpRequestMock.activitypub_object_headers(),
          body: Jason.encode!(like)
        }

      %{method: :get, url: ^alias_url} ->
        %Tesla.Env{
          status: 200,
          url: alias_url,
          headers: [{"content-type", "text/html; charset=utf-8"}],
          body:
            ~s(<html><head><link data-owner="frontend" rel="canonical" href="#{canonical_url}"></head></html>)
        }

      %{method: :get, url: ^canonical_url} ->
        %Tesla.Env{
          status: 200,
          url: canonical_url,
          headers: HttpRequestMock.activitypub_object_headers(),
          body: Jason.encode!(canonical_object)
        }
    end)

    announce = %{
      "id" => "https://ani.example/activities/announce/like/1",
      "type" => "Announce",
      "actor" => group.ap_id,
      "object" => like,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.follower_address]
    }

    assert {:ok, %Activity{data: %{"type" => "Like"} = data}} =
             Transmogrifier.handle_incoming(announce)

    assert data["object"] == canonical_url
    assert %Object{data: %{"like_count" => 1}} = Object.get_by_ap_id(canonical_url)
    refute Object.get_by_ap_id(alias_url)
  end

  test "it hydrates an unknown reply thread before applying a late remote like" do
    author =
      insert(:user,
        local: false,
        ap_id: "https://mbin.example/u/author",
        follower_address: "https://mbin.example/u/author/followers"
      )

    liker =
      insert(:user,
        local: false,
        ap_id: "https://mbin.example/u/liker",
        follower_address: "https://mbin.example/u/liker/followers"
      )

    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://mbin.example/m/main",
        follower_address: "https://mbin.example/m/main/followers"
      )

    root_url = "https://mbin.example/m/main/p/1"
    reply_url = "https://mbin.example/m/main/p/1/comment/2"

    root = %{
      "id" => root_url,
      "type" => "Page",
      "actor" => author.ap_id,
      "attributedTo" => author.ap_id,
      "audience" => group.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.ap_id],
      "context" => root_url,
      "name" => "Mbin root thread",
      "content" => "<p>Mbin root thread</p>",
      "published" => "2026-06-24T00:00:00Z"
    }

    reply = %{
      "id" => reply_url,
      "type" => "Note",
      "actor" => author.ap_id,
      "attributedTo" => author.ap_id,
      "audience" => group.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.ap_id],
      "context" => root_url,
      "content" => "<p>Mbin reply</p>",
      "inReplyTo" => root_url,
      "published" => "2026-06-24T00:01:00Z"
    }

    Tesla.Mock.mock(fn
      %{method: :get, url: ^root_url} ->
        %Tesla.Env{
          status: 200,
          body: Jason.encode!(root),
          headers: HttpRequestMock.activitypub_object_headers()
        }

      %{method: :get, url: ^reply_url} ->
        %Tesla.Env{
          status: 200,
          body: Jason.encode!(reply),
          headers: HttpRequestMock.activitypub_object_headers()
        }
    end)

    like = %{
      "id" => "https://mbin.example/activities/like/1",
      "actor" => liker.ap_id,
      "object" => reply_url,
      "published" => "2026-06-24T00:02:00Z",
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [group.follower_address],
      "type" => "Like"
    }

    assert {:ok, %Activity{data: %{"type" => "Like"} = data, recipients: recipients}} =
             Transmogrifier.handle_incoming(like)

    assert data["object"] == reply_url
    assert data["audience"] == [group.ap_id]
    assert group.ap_id in recipients

    assert %Object{} = Object.get_by_ap_id(root_url)

    assert %Object{data: %{"inReplyTo" => ^root_url, "like_count" => 1}} =
             Object.get_by_ap_id(reply_url)

    assert %Activity{} = Activity.get_create_by_object_ap_id(root_url)
    assert %Activity{} = Activity.get_create_by_object_ap_id(reply_url)
  end

  test "it works for incoming misskey likes, turning them into EmojiReacts" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "hello"})

    data =
      File.read!("test/fixtures/misskey-like.json")
      |> Jason.decode!()
      |> Map.put("object", activity.data["object"])

    _actor = insert(:user, ap_id: data["actor"], local: false)

    {:ok, %Activity{data: activity_data, local: false}} = Transmogrifier.handle_incoming(data)

    assert activity_data["actor"] == data["actor"]
    assert activity_data["type"] == "EmojiReact"
    assert activity_data["id"] == data["id"]
    assert activity_data["object"] == activity.data["object"]
    assert activity_data["content"] == List.to_string([0x1F36E])
  end

  test "it works for incoming misskey likes that contain unicode emojis, turning them into EmojiReacts" do
    user = insert(:user)
    star = [0x2B50] |> List.to_string()

    {:ok, activity} = CommonAPI.post(user, %{status: "hello"})

    data =
      File.read!("test/fixtures/misskey-like.json")
      |> Jason.decode!()
      |> Map.put("object", activity.data["object"])
      |> Map.put("_misskey_reaction", star)

    _actor = insert(:user, ap_id: data["actor"], local: false)

    {:ok, %Activity{data: activity_data, local: false}} = Transmogrifier.handle_incoming(data)

    assert activity_data["actor"] == data["actor"]
    assert activity_data["type"] == "EmojiReact"
    assert activity_data["id"] == data["id"]
    assert activity_data["object"] == activity.data["object"]
    assert activity_data["content"] == star
  end

  test "it accepts misskey-style Like reactions with emoji in content" do
    user = insert(:user)
    star = [0x2B50] |> List.to_string()

    {:ok, activity} = CommonAPI.post(user, %{status: "hello"})

    data =
      File.read!("test/fixtures/misskey-like.json")
      |> Jason.decode!()
      |> Map.put("object", activity.data["object"])
      |> Map.delete("_misskey_reaction")
      |> Map.put("content", star)

    _actor = insert(:user, ap_id: data["actor"], local: false)

    {:ok, %Activity{data: activity_data, local: false}} = Transmogrifier.handle_incoming(data)

    assert activity_data["actor"] == data["actor"]
    assert activity_data["type"] == "EmojiReact"
    assert activity_data["id"] == data["id"]
    assert activity_data["object"] == activity.data["object"]
    assert activity_data["content"] == star
  end
end

# end of like_handling_test.exs
