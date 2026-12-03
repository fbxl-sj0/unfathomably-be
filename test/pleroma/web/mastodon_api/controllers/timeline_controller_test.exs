# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably BE
# File: timeline_controller_test.exs
# Purpose: Exercise HTTP timeline selection, visibility and pagination.
# Database migrations and remote federation delivery have separate tests.

defmodule Pleroma.Web.MastodonAPI.TimelineControllerTest do
  use Pleroma.Web.ConnCase

  require Pleroma.Constants

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.Cron.RssSourceIngestWorker

  setup do
    mock(fn env -> apply(HttpRequestMock, :request, [env]) end)
    :ok
  end

  describe "home" do
    setup do: oauth_access(["read:statuses"])

    test "min_id returns adjacent newer pages instead of the newest limited page", %{
      user: user,
      conn: conn
    } do
      activities =
        Enum.map(1..6, fn number ->
          {:ok, activity} = CommonAPI.post(user, %{status: "Page #{number}"})
          activity
        end)

      ids = Enum.map(activities, &to_string(&1.id))
      [first_id, _, third_id | _] = ids

      first_page =
        conn
        |> get("/api/v1/timelines/home?min_id=#{first_id}&limit=2")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      second_page =
        conn
        |> get("/api/v1/timelines/home?min_id=#{third_id}&limit=2")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      assert first_page == ids |> Enum.slice(1, 2) |> Enum.reverse()
      assert second_page == ids |> Enum.slice(3, 2) |> Enum.reverse()
    end

    test "since_id returns the most recent bounded statuses after the cursor", %{
      user: user,
      conn: conn
    } do
      activities =
        Enum.map(1..6, fn number ->
          {:ok, activity} = CommonAPI.post(user, %{status: "Since page #{number}"})
          activity
        end)

      ids = Enum.map(activities, &to_string(&1.id))
      [cursor_id | _] = ids

      since_page =
        conn
        |> get("/api/v1/timelines/home?since_id=#{cursor_id}&limit=2")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      assert MapSet.new(since_page) == MapSet.new(Enum.slice(ids, 4, 2))
    end

    test "does NOT embed account/pleroma/relationship in statuses", %{
      user: user,
      conn: conn
    } do
      other_user = insert(:user)

      {:ok, _} = CommonAPI.post(other_user, %{status: "hi @#{user.nickname}"})

      response =
        conn
        |> assign(:user, user)
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)

      assert Enum.all?(response, fn n ->
               get_in(n, ["account", "pleroma", "relationship"]) == %{}
             end)
    end

    test "the home timeline when the direct messages are excluded", %{user: user, conn: conn} do
      {:ok, public_activity} = CommonAPI.post(user, %{status: ".", visibility: "public"})
      {:ok, direct_activity} = CommonAPI.post(user, %{status: ".", visibility: "direct"})

      {:ok, unlisted_activity} = CommonAPI.post(user, %{status: ".", visibility: "unlisted"})

      {:ok, private_activity} = CommonAPI.post(user, %{status: ".", visibility: "private"})

      conn = get(conn, "/api/v1/timelines/home?exclude_visibilities[]=direct")

      assert status_ids = json_response_and_validate_schema(conn, :ok) |> Enum.map(& &1["id"])
      assert public_activity.id in status_ids
      assert unlisted_activity.id in status_ids
      assert private_activity.id in status_ids
      refute direct_activity.id in status_ids
    end

    test "muted emotions", %{user: user, conn: conn} do
      other_user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "."})

      {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, "🎅")
      User.mute(user, other_user)

      result =
        conn
        |> assign(:user, user)
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => []
                 }
               }
             ] = result

      result =
        conn
        |> assign(:user, user)
        |> get("/api/v1/timelines/home?with_muted=true")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => [%{"count" => 1, "me" => false, "name" => "🎅"}]
                 }
               }
             ] = result
    end

    test "filtering", %{conn: conn, user: user} do
      local_user = insert(:user)
      {:ok, user, local_user} = User.follow(user, local_user)
      {:ok, local_activity} = CommonAPI.post(local_user, %{status: "Status"})
      with_media = create_with_media_activity(local_user)

      remote_user = insert(:user, local: false)
      {:ok, _user, remote_user} = User.follow(user, remote_user)
      remote_activity = create_remote_activity(remote_user)

      without_filter_ids =
        conn
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      assert local_activity.id in without_filter_ids
      assert remote_activity.id in without_filter_ids
      assert with_media.id in without_filter_ids

      only_local_ids =
        conn
        |> get("/api/v1/timelines/home?local=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      assert local_activity.id in only_local_ids
      refute remote_activity.id in only_local_ids
      assert with_media.id in only_local_ids

      only_local_media_ids =
        conn
        |> get("/api/v1/timelines/home?local=true&only_media=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      refute local_activity.id in only_local_media_ids
      refute remote_activity.id in only_local_media_ids
      assert with_media.id in only_local_media_ids

      remote_ids =
        conn
        |> get("/api/v1/timelines/home?remote=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      refute local_activity.id in remote_ids
      assert remote_activity.id in remote_ids
      refute with_media.id in remote_ids

      assert conn
             |> get("/api/v1/timelines/home?remote=true&only_media=true")
             |> json_response_and_validate_schema(200) == []

      assert conn
             |> get("/api/v1/timelines/home?remote=true&local=true")
             |> json_response_and_validate_schema(200) == []
    end

    test "the home timeline excludes posts from users in exclusive lists", %{
      user: user,
      conn: conn
    } do
      other_user1 = insert(:user)
      other_user2 = insert(:user)

      {:ok, user, other_user1} = User.follow(user, other_user1)
      {:ok, _user, other_user2} = User.follow(user, other_user2)

      {:ok, list} = Pleroma.List.create(%{title: "foo", exclusive: true}, user)
      {:ok, _list} = Pleroma.List.follow(list, other_user1)

      {:ok, _activity} = CommonAPI.post(other_user1, %{status: "hi"})
      {:ok, %{id: activity2_id}} = CommonAPI.post(other_user2, %{status: "hi too"})

      response =
        conn
        |> assign(:user, user)
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)

      assert [%{"id" => ^activity2_id}] = response
    end

    test "group membership stays in the groups timeline instead of leaking into home", %{
      user: user,
      conn: conn
    } do
      group =
        insert(:user,
          actor_type: "Group",
          local: false,
          nickname: "nostrord@groups.example",
          ap_id: "https://groups.example/groups/nostrord"
        )

      author = insert(:user, local: false)
      {:ok, _user, _group} = User.follow(user, group)

      note =
        insert(:note,
          user: author,
          data: %{
            "content" => "A group-only discussion root",
            "to" => [Pleroma.Constants.as_public(), group.ap_id]
          }
        )

      activity =
        insert(:note_activity,
          user: author,
          note: note,
          local: false,
          data_attrs: %{
            "to" => [Pleroma.Constants.as_public(), group.ap_id]
          }
        )

      home_ids =
        conn
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      group_ids =
        conn
        |> get("/api/v1/timelines/groups")
        |> json_response(200)
        |> Enum.map(& &1["id"])

      refute to_string(activity.id) in home_ids
      assert to_string(activity.id) in group_ids
    end

    test "home timeline includes public posts for followed hashtags", %{user: user, conn: conn} do
      other_user = insert(:user)
      hashtag = insert(:hashtag, name: "jubjub")
      {:ok, _user} = User.follow_hashtag(user, hashtag)

      {:ok, activity} =
        CommonAPI.post(other_user, %{
          status: "A public post for #jubjub",
          visibility: "public"
        })

      response =
        conn
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)

      assert Enum.any?(response, fn status -> status["id"] == to_string(activity.id) end)
    end

    test "home timeline includes ingested followed RSS source entries", %{
      user: user,
      conn: conn
    } do
      feed_url = "https://cms.example.org/fullrss2.xml"
      item_url = "https://cms.example.org/news/first-post"

      source =
        insert(:user,
          actor_type: "Service",
          local: false,
          nickname: "rss-1111222233334444@cms.example.org",
          ap_id: feed_url,
          name: "ZeroHedge News"
        )

      {:ok, _user, _source} = Pleroma.FollowingRelationship.follow(user, source, :follow_accept)

      Tesla.Mock.mock(fn
        %{method: :get, url: ^feed_url} ->
          %Tesla.Env{
            status: 200,
            body: rss_feed(feed_url, item_url)
          }
      end)

      assert {:ok, %{sources: 1, items: 1}} = RssSourceIngestWorker.perform(%Oban.Job{})

      response =
        conn
        |> get("/api/v1/timelines/home")
        |> json_response_and_validate_schema(200)

      assert status =
               Enum.find(response, fn status ->
                 status["content"] =~ "A feed entry." and
                   get_in(status, ["account", "acct"]) ==
                     "rss-1111222233334444@cms.example.org"
               end)

      assert length(Regex.scan(~r/First post/, status["content"])) == 1
    end
  end

  describe "public" do
    @tag capture_log: true
    test "the public timeline", %{conn: conn} do
      user = insert(:user)

      {:ok, activity} = CommonAPI.post(user, %{status: "test"})
      with_media = create_with_media_activity(user)

      remote = insert(:note_activity, local: false)

      assert conn
             |> get("/api/v1/timelines/public?local=False")
             |> json_response_and_validate_schema(:ok)
             |> length == 3

      local_ids =
        conn
        |> get("/api/v1/timelines/public?local=True")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert activity.id in local_ids
      assert with_media.id in local_ids
      refute remote.id in local_ids

      local_ids =
        conn
        |> get("/api/v1/timelines/public?local=True")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert activity.id in local_ids
      assert with_media.id in local_ids
      refute remote.id in local_ids

      local_ids =
        conn
        |> get("/api/v1/timelines/public?local=True&only_media=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      refute activity.id in local_ids
      assert with_media.id in local_ids
      refute remote.id in local_ids

      local_ids =
        conn
        |> get("/api/v1/timelines/public?local=1")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert activity.id in local_ids
      assert with_media.id in local_ids
      refute remote.id in local_ids

      remote_id = remote.id

      assert [%{"id" => ^remote_id}] =
               conn
               |> get("/api/v1/timelines/public?remote=true")
               |> json_response_and_validate_schema(:ok)

      with_media_id = with_media.id

      assert [%{"id" => ^with_media_id}] =
               conn
               |> get("/api/v1/timelines/public?only_media=true")
               |> json_response_and_validate_schema(:ok)

      assert conn
             |> get("/api/v1/timelines/public?remote=true&only_media=true")
             |> json_response_and_validate_schema(:ok) == []

      # does not contain repeats
      {:ok, _} = CommonAPI.repeat(activity.id, user)

      assert [_, _] =
               conn
               |> get("/api/v1/timelines/public?local=true")
               |> json_response_and_validate_schema(:ok)
    end

    test "only_native returns validated native objects without scanning ordinary posts", %{
      conn: conn
    } do
      user = insert(:user)
      {:ok, ordinary} = CommonAPI.post(user, %{status: "ordinary post"})
      clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])

      {:ok, native} =
        NativeObject.create(user, %{
          "content" => "A useful review",
          "fields" => %{"author" => "Octavia Butler", "rating" => "5"},
          "reference_url" => "https://books.example/book/parable-of-the-sower",
          "template" => "books",
          "title" => "Parable of the Sower",
          "visibility" => "public"
        })

      ids =
        conn
        |> get("/api/v1/timelines/public?only_native=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert native.id in ids
      refute ordinary.id in ids
    end

    test "the Audio Worlds refresh uses the family lookup and honors its activity cursor" do
      %{conn: conn, user: viewer} = oauth_access(["read:statuses"])
      author = insert(:user)
      public = Pleroma.Constants.as_public()

      older_audio =
        insert(:note,
          user: author,
          data: %{
            "type" => "Audio",
            "name" => "Earlier recording",
            "to" => [public],
            "cc" => [],
            "attachment" => [
              %{"mediaType" => "audio/ogg", "url" => "https://music.example/earlier.ogg"}
            ]
          }
        )

      insert(:note_activity, user: author, note: older_audio, recipients: [public])

      {:ok, old} = CommonAPI.post(author, %{status: "older ordinary status"})

      audio =
        insert(:note,
          user: author,
          data: %{
            "type" => "Audio",
            "name" => "Worlds recording",
            "to" => [public],
            "cc" => [],
            "attachment" => [
              %{"mediaType" => "audio/ogg", "url" => "https://music.example/worlds.ogg"}
            ]
          }
        )

      activity = insert(:note_activity, user: author, note: audio, recipients: [public])
      {:ok, _ordinary} = CommonAPI.post(author, %{status: "newer ordinary status"})

      query =
        ActivityPub.fetch_activities_query([public], %{
          only_native: true,
          native_family: "audio",
          blocking_user: viewer,
          muting_user: viewer
        })

      {sql, _params} = Ecto.Adapters.SQL.to_sql(:all, Pleroma.Repo, query)
      assert sql =~ ~s(INNER JOIN "native_feed_object_ids")
      refute sql =~ "recipients_contain_blocked_domains"
      refute sql =~ "domain_actor"
      assert sql =~ ~r/ORDER BY [a-z]\d+\."object_id" DESC/

      id = activity.id
      path = "/api/v1/timelines/public?only_native=true&native_family=audio&min_id=#{old.id}"

      reference = make_ref()
      event = (Pleroma.Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

      :ok =
        :telemetry.attach(
          reference,
          event,
          &__MODULE__.observe_native_refresh/4,
          {self(), reference}
        )

      try do
        assert [%{"id" => ^id}] =
                 conn
                 |> get(path)
                 |> json_response_and_validate_schema(:ok)

        assert_receive {^reference, refresh_sql}
        assert refresh_sql =~ "INNER JOIN LATERAL"
        assert refresh_sql =~ "OFFSET 0"
      after
        :telemetry.detach(reference)
      end
    end

    test "the Longform refresh keeps object order, cursor and viewer visibility" do
      %{conn: viewer_conn, user: viewer} = oauth_access(["read:statuses"])
      %{conn: outsider_conn} = oauth_access(["read:statuses"])
      author = insert(:user)
      public = Pleroma.Constants.as_public()
      _earlier = longform_activity(author, longform_article(author, [public], []))
      {:ok, cursor} = CommonAPI.post(author, %{status: "Timeline refresh cursor"})

      older_object = longform_article(author, [public], [])
      newer_object = longform_article(author, [public], [])
      newer = longform_activity(author, newer_object)
      older = longform_activity(author, older_object)

      addressed =
        longform_activity(author, longform_article(author, [viewer.ap_id], [public]))

      path =
        "/api/v1/timelines/public?only_native=true&native_family=longform&min_id=#{cursor.id}"

      reference = make_ref()
      event = (Pleroma.Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

      :ok =
        :telemetry.attach(
          reference,
          event,
          &__MODULE__.observe_native_refresh/4,
          {self(), reference}
        )

      try do
        viewer_ids =
          viewer_conn
          |> get(path)
          |> json_response_and_validate_schema(:ok)
          |> Enum.map(& &1["id"])

        # A minimum-ID refresh reverses the selected object-order page.
        assert viewer_ids == [older.id, newer.id, addressed.id]
        assert_receive {^reference, refresh_sql}
        assert refresh_sql =~ ~r/[a-z]\d+\."ap_id" = associated_object_id\(a0\."data"\)/

        outsider_ids =
          outsider_conn
          |> get(path)
          |> json_response_and_validate_schema(:ok)
          |> Enum.map(& &1["id"])

        assert outsider_ids == [older.id, newer.id]
      after
        :telemetry.detach(reference)
      end
    end

    test "only_native includes addressed unlisted objects only for their viewer" do
      %{user: viewer, conn: viewer_conn} = oauth_access(["read:statuses"])
      %{conn: outsider_conn} = oauth_access(["read:statuses"])
      author = insert(:user)
      book_uri = "https://bookwyrm.social/book/1"

      {:ok, _book} =
        Pleroma.Object.create(%{
          "id" => book_uri,
          "name" => "Viewer-aware native entry",
          "type" => "Book"
        })

      {:ok, native} =
        NativeObject.create(author, %{
          "content" => "Shared with @#{viewer.nickname}",
          "fields" => %{"author" => "Octavia Butler", "rating" => "5"},
          "reference_url" => book_uri,
          "template" => "books",
          "title" => "Viewer-aware native entry",
          "visibility" => "unlisted"
        })

      assert viewer.ap_id in native.recipients

      viewer_native_ids =
        viewer_conn
        |> get("/api/v1/timelines/public?only_native=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      viewer_public_ids =
        viewer_conn
        |> get("/api/v1/timelines/public")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      outsider_native_ids =
        outsider_conn
        |> get("/api/v1/timelines/public?only_native=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert native.id in viewer_native_ids
      refute native.id in viewer_public_ids
      refute native.id in outsider_native_ids
    end

    test "the public timeline includes only public statuses for an authenticated user" do
      %{user: user, conn: conn} = oauth_access(["read:statuses"])

      {:ok, _activity} = CommonAPI.post(user, %{status: "test"})
      {:ok, _activity} = CommonAPI.post(user, %{status: "test", visibility: "private"})
      {:ok, _activity} = CommonAPI.post(user, %{status: "test", visibility: "unlisted"})
      {:ok, _activity} = CommonAPI.post(user, %{status: "test", visibility: "direct"})

      res_conn = get(conn, "/api/v1/timelines/public")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1
    end

    test "doesn't return replies if follower is posting with blocked user" do
      %{conn: conn, user: blocker} = oauth_access(["read:statuses"])
      [blockee, friend] = insert_list(2, :user)
      {:ok, blocker, friend} = User.follow(blocker, friend)
      {:ok, _} = User.block(blocker, blockee)

      conn = assign(conn, :user, blocker)

      {:ok, %{id: activity_id} = activity} = CommonAPI.post(friend, %{status: "hey!"})

      {:ok, reply_from_blockee} =
        CommonAPI.post(blockee, %{status: "heya", in_reply_to_status_id: activity})

      {:ok, _reply_from_friend} =
        CommonAPI.post(friend, %{status: "status", in_reply_to_status_id: reply_from_blockee})

      # Still shows replies from yourself
      {:ok, %{id: reply_from_me}} =
        CommonAPI.post(blocker, %{status: "status", in_reply_to_status_id: reply_from_blockee})

      response =
        get(conn, "/api/v1/timelines/public")
        |> json_response_and_validate_schema(200)

      assert length(response) == 2
      [%{"id" => ^reply_from_me}, %{"id" => ^activity_id}] = response
    end

    test "doesn't return posts from users who blocked you when :blockers_visible is disabled" do
      clear_config([:activitypub, :blockers_visible], false)

      %{conn: conn, user: blockee} = oauth_access(["read:statuses"])
      blocker = insert(:user)
      {:ok, _} = User.block(blocker, blockee)

      conn = assign(conn, :user, blockee)

      {:ok, _} = CommonAPI.post(blocker, %{status: "hey!"})

      response =
        get(conn, "/api/v1/timelines/public")
        |> json_response_and_validate_schema(200)

      assert response == []
    end

    test "doesn't return replies if follow is posting with users from blocked domain" do
      %{conn: conn, user: blocker} = oauth_access(["read:statuses"])
      friend = insert(:user)
      blockee = insert(:user, ap_id: "https://example.com/users/blocked")
      {:ok, blocker, friend} = User.follow(blocker, friend)
      {:ok, blocker} = User.block_domain(blocker, "example.com")

      conn = assign(conn, :user, blocker)

      {:ok, %{id: activity_id} = activity} = CommonAPI.post(friend, %{status: "hey!"})

      {:ok, reply_from_blockee} =
        CommonAPI.post(blockee, %{status: "heya", in_reply_to_status_id: activity})

      {:ok, _reply_from_friend} =
        CommonAPI.post(friend, %{status: "status", in_reply_to_status_id: reply_from_blockee})

      res_conn = get(conn, "/api/v1/timelines/public")

      activities = json_response_and_validate_schema(res_conn, 200)
      [%{"id" => ^activity_id}] = activities
    end

    test "remote Create timelines use the fixed predicate for the host and cursor index" do
      public = Pleroma.Constants.as_public()
      options = %{instance: "lain.com", type: ["Create"]}

      {sql, params} =
        Ecto.Adapters.SQL.to_sql(
          :all,
          Pleroma.Repo,
          ActivityPub.fetch_activities_query([public], options)
        )

      assert sql =~ "->>'type' = 'Create'"
      assert "lain.com" in params
      refute ["Create"] in params

      {native_sql, native_params} =
        Ecto.Adapters.SQL.to_sql(
          :all,
          Pleroma.Repo,
          ActivityPub.fetch_activities_query([public], %{options | type: ["Create", "Listen"]})
        )

      assert native_sql =~ "->>'type' = ANY("
      assert ["Create", "Listen"] in native_params
    end

    test "can be filtered by instance", %{conn: conn} do
      user = insert(:user, ap_id: "https://lain.com/users/lain")
      insert(:note_activity, local: false)
      insert(:note_activity, local: false)

      {:ok, _} = CommonAPI.post(user, %{status: "test"})

      conn = get(conn, "/api/v1/timelines/public?instance=lain.com")

      assert length(json_response_and_validate_schema(conn, :ok)) == 1
    end

    test "muted emotions", %{conn: conn} do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: ["read:statuses"])

      conn =
        conn
        |> assign(:user, user)
        |> assign(:token, token)

      other_user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "."})

      {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, "🎅")
      User.mute(user, other_user)

      result =
        conn
        |> get("/api/v1/timelines/public")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => []
                 }
               }
             ] = result

      result =
        conn
        |> get("/api/v1/timelines/public?with_muted=true")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => [%{"count" => 1, "me" => false, "name" => "🎅"}]
                 }
               }
             ] = result
    end

    test "should return local-only posts for authenticated users" do
      user = insert(:user)
      %{user: _reader, conn: conn} = oauth_access(["read:statuses"])

      {:ok, %{id: id}} = CommonAPI.post(user, %{status: "#2hu #2HU", visibility: "local"})

      result =
        conn
        |> get("/api/v1/timelines/public")
        |> json_response_and_validate_schema(200)

      assert [%{"id" => ^id}] = result
    end

    test "should not return local-only posts for users without read:statuses" do
      user = insert(:user)
      %{user: _reader, conn: conn} = oauth_access([])

      {:ok, _activity} = CommonAPI.post(user, %{status: "#2hu #2HU", visibility: "local"})

      result =
        conn
        |> get("/api/v1/timelines/public")
        |> json_response_and_validate_schema(200)

      assert [] = result
    end

    test "should not return local-only posts for anonymous users" do
      user = insert(:user)

      {:ok, _activity} = CommonAPI.post(user, %{status: "#2hu #2HU", visibility: "local"})

      result =
        build_conn()
        |> get("/api/v1/timelines/public")
        |> json_response_and_validate_schema(200)

      assert [] = result
    end
  end

  defp local_and_remote_activities do
    insert(:note_activity)
    insert(:note_activity, local: false)
    :ok
  end

  describe "public with restrict unauthenticated timeline for local and federated timelines" do
    setup do: local_and_remote_activities()

    setup do: clear_config([:restrict_unauthenticated, :timelines, :local], true)

    setup do: clear_config([:restrict_unauthenticated, :timelines, :federated], true)

    test "if user is unauthenticated", %{conn: conn} do
      res_conn = get(conn, "/api/v1/timelines/public?local=true")

      assert json_response_and_validate_schema(res_conn, :unauthorized) == %{
               "error" => "authorization required for timeline view"
             }

      res_conn = get(conn, "/api/v1/timelines/public?local=false")

      assert json_response_and_validate_schema(res_conn, :unauthorized) == %{
               "error" => "authorization required for timeline view"
             }
    end

    test "if user is authenticated" do
      %{conn: conn} = oauth_access(["read:statuses"])

      res_conn = get(conn, "/api/v1/timelines/public?local=true")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1

      res_conn = get(conn, "/api/v1/timelines/public?local=false")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 2
    end
  end

  describe "public with restrict unauthenticated timeline for local" do
    setup do: local_and_remote_activities()

    setup do: clear_config([:restrict_unauthenticated, :timelines, :local], true)

    test "if user is unauthenticated", %{conn: conn} do
      res_conn = get(conn, "/api/v1/timelines/public?local=true")

      assert json_response_and_validate_schema(res_conn, :unauthorized) == %{
               "error" => "authorization required for timeline view"
             }

      res_conn = get(conn, "/api/v1/timelines/public?local=false")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 2
    end

    test "if user is authenticated", %{conn: _conn} do
      %{conn: conn} = oauth_access(["read:statuses"])

      res_conn = get(conn, "/api/v1/timelines/public?local=true")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1

      res_conn = get(conn, "/api/v1/timelines/public?local=false")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 2
    end
  end

  describe "public with restrict unauthenticated timeline for remote" do
    setup do: local_and_remote_activities()

    setup do: clear_config([:restrict_unauthenticated, :timelines, :federated], true)

    test "if user is unauthenticated", %{conn: conn} do
      res_conn = get(conn, "/api/v1/timelines/public?local=true")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1

      res_conn = get(conn, "/api/v1/timelines/public?local=false")

      assert json_response_and_validate_schema(res_conn, :unauthorized) == %{
               "error" => "authorization required for timeline view"
             }
    end

    test "if user is authenticated", %{conn: _conn} do
      %{conn: conn} = oauth_access(["read:statuses"])

      res_conn = get(conn, "/api/v1/timelines/public?local=true")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1

      res_conn = get(conn, "/api/v1/timelines/public?local=false")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 2
    end
  end

  describe "direct" do
    test "direct timeline", %{conn: conn} do
      user_one = insert(:user)
      user_two = insert(:user)

      {:ok, user_two, user_one} = User.follow(user_two, user_one)

      {:ok, direct} =
        CommonAPI.post(user_one, %{
          status: "Hi @#{user_two.nickname}!",
          visibility: "direct"
        })

      {:ok, _follower_only} =
        CommonAPI.post(user_one, %{
          status: "Hi @#{user_two.nickname}!",
          visibility: "private"
        })

      conn_user_two =
        conn
        |> assign(:user, user_two)
        |> assign(:token, insert(:oauth_token, user: user_two, scopes: ["read:statuses"]))

      # Only direct should be visible here
      res_conn = get(conn_user_two, "/api/v1/timelines/direct")

      assert [status] = json_response_and_validate_schema(res_conn, :ok)

      assert %{"visibility" => "direct"} = status
      assert status["url"] != direct.data["id"]

      # User should be able to see their own direct message
      res_conn =
        build_conn()
        |> assign(:user, user_one)
        |> assign(:token, insert(:oauth_token, user: user_one, scopes: ["read:statuses"]))
        |> get("/api/v1/timelines/direct")

      [status] = json_response_and_validate_schema(res_conn, :ok)

      assert %{"visibility" => "direct"} = status

      # Both should be visible here
      res_conn = get(conn_user_two, "/api/v1/timelines/home")

      [_s1, _s2] = json_response_and_validate_schema(res_conn, :ok)

      # Test pagination
      Enum.each(1..20, fn _ ->
        {:ok, _} =
          CommonAPI.post(user_one, %{
            status: "Hi @#{user_two.nickname}!",
            visibility: "direct"
          })
      end)

      res_conn = get(conn_user_two, "/api/v1/timelines/direct")

      statuses = json_response_and_validate_schema(res_conn, :ok)
      assert length(statuses) == 20

      max_id = List.last(statuses)["id"]

      res_conn = get(conn_user_two, "/api/v1/timelines/direct?max_id=#{max_id}")

      assert [status] = json_response_and_validate_schema(res_conn, :ok)

      assert status["url"] != direct.data["id"]
    end

    test "doesn't include DMs from blocked users" do
      %{user: blocker, conn: conn} = oauth_access(["read:statuses"])
      blocked = insert(:user)
      other_user = insert(:user)
      {:ok, _user_relationship} = User.block(blocker, blocked)

      {:ok, _blocked_direct} =
        CommonAPI.post(blocked, %{
          status: "Hi @#{blocker.nickname}!",
          visibility: "direct"
        })

      {:ok, direct} =
        CommonAPI.post(other_user, %{
          status: "Hi @#{blocker.nickname}!",
          visibility: "direct"
        })

      res_conn = get(conn, "/api/v1/timelines/direct")

      [status] = json_response_and_validate_schema(res_conn, :ok)
      assert status["id"] == direct.id
    end
  end

  describe "list" do
    setup do: oauth_access(["read:lists"])

    test "does not contain retoots", %{user: user, conn: conn} do
      other_user = insert(:user)
      {:ok, activity_one} = CommonAPI.post(user, %{status: "Marisa is cute."})
      {:ok, activity_two} = CommonAPI.post(other_user, %{status: "Marisa is stupid."})
      {:ok, _} = CommonAPI.repeat(activity_one.id, other_user)

      {:ok, list} = Pleroma.List.create("name", user)
      {:ok, list} = Pleroma.List.follow(list, other_user)

      conn = get(conn, "/api/v1/timelines/list/#{list.id}")

      assert [%{"id" => id}] = json_response_and_validate_schema(conn, :ok)

      assert id == to_string(activity_two.id)
    end

    test "works with pagination", %{user: user, conn: conn} do
      other_user = insert(:user)
      {:ok, list} = Pleroma.List.create("name", user)
      {:ok, list} = Pleroma.List.follow(list, other_user)

      Enum.each(1..30, fn i ->
        CommonAPI.post(other_user, %{status: "post number #{i}"})
      end)

      res =
        get(conn, "/api/v1/timelines/list/#{list.id}?limit=1")
        |> json_response_and_validate_schema(:ok)

      assert length(res) == 1

      [first] = res

      res =
        get(conn, "/api/v1/timelines/list/#{list.id}?max_id=#{first["id"]}&limit=30")
        |> json_response_and_validate_schema(:ok)

      assert length(res) == 29
    end

    test "list timeline", %{user: user, conn: conn} do
      other_user = insert(:user)
      {:ok, _activity_one} = CommonAPI.post(user, %{status: "Marisa is cute."})
      {:ok, activity_two} = CommonAPI.post(other_user, %{status: "Marisa is cute."})
      {:ok, list} = Pleroma.List.create("name", user)
      {:ok, list} = Pleroma.List.follow(list, other_user)

      conn = get(conn, "/api/v1/timelines/list/#{list.id}")

      assert [%{"id" => id}] = json_response_and_validate_schema(conn, :ok)

      assert id == to_string(activity_two.id)
    end

    test "list timeline returns not found for invalid list ids", %{conn: conn} do
      conn = get(conn, "/api/v1/timelines/list/undefined")

      assert %{"error" => "List not found"} = json_response_and_validate_schema(conn, :not_found)
    end

    test "list timeline does not leak non-public statuses for unfollowed users", %{
      user: user,
      conn: conn
    } do
      other_user = insert(:user)
      {:ok, activity_one} = CommonAPI.post(other_user, %{status: "Marisa is cute."})

      {:ok, _activity_two} =
        CommonAPI.post(other_user, %{
          status: "Marisa is cute.",
          visibility: "private"
        })

      {:ok, list} = Pleroma.List.create("name", user)
      {:ok, list} = Pleroma.List.follow(list, other_user)

      conn = get(conn, "/api/v1/timelines/list/#{list.id}")

      assert [%{"id" => id}] = json_response_and_validate_schema(conn, :ok)

      assert id == to_string(activity_one.id)
    end

    test "muted emotions", %{user: user, conn: conn} do
      user2 = insert(:user)
      user3 = insert(:user)
      {:ok, activity} = CommonAPI.post(user2, %{status: "."})

      {:ok, _} = CommonAPI.react_with_emoji(activity.id, user3, "🎅")
      User.mute(user, user3)

      {:ok, list} = Pleroma.List.create("name", user)
      {:ok, list} = Pleroma.List.follow(list, user2)

      result =
        conn
        |> get("/api/v1/timelines/list/#{list.id}")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => []
                 }
               }
             ] = result

      result =
        conn
        |> get("/api/v1/timelines/list/#{list.id}?with_muted=true")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => [%{"count" => 1, "me" => false, "name" => "🎅"}]
                 }
               }
             ] = result
    end

    test "filtering", %{user: user, conn: conn} do
      {:ok, list} = Pleroma.List.create("name", user)

      local_user = insert(:user)
      {:ok, local_activity} = CommonAPI.post(local_user, %{status: "Marisa is stupid."})
      with_media = create_with_media_activity(local_user)
      {:ok, list} = Pleroma.List.follow(list, local_user)

      remote_user = insert(:user, local: false)
      remote_activity = create_remote_activity(remote_user)
      {:ok, list} = Pleroma.List.follow(list, remote_user)

      all_ids =
        conn
        |> get("/api/v1/timelines/list/#{list.id}")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      assert local_activity.id in all_ids
      assert with_media.id in all_ids
      assert remote_activity.id in all_ids

      only_local_ids =
        conn
        |> get("/api/v1/timelines/list/#{list.id}?local=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      assert local_activity.id in only_local_ids
      assert with_media.id in only_local_ids
      refute remote_activity.id in only_local_ids

      only_local_media_ids =
        conn
        |> get("/api/v1/timelines/list/#{list.id}?local=true&only_media=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      refute local_activity.id in only_local_media_ids
      assert with_media.id in only_local_media_ids
      refute remote_activity.id in only_local_media_ids

      remote_ids =
        conn
        |> get("/api/v1/timelines/list/#{list.id}?remote=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      refute local_activity.id in remote_ids
      refute with_media.id in remote_ids
      assert remote_activity.id in remote_ids

      assert conn
             |> get("/api/v1/timelines/list/#{list.id}?remote=true&only_media=true")
             |> json_response_and_validate_schema(200) == []

      only_media_ids =
        conn
        |> get("/api/v1/timelines/list/#{list.id}?only_media=true")
        |> json_response_and_validate_schema(200)
        |> Enum.map(& &1["id"])

      refute local_activity.id in only_media_ids
      assert with_media.id in only_media_ids
      refute remote_activity.id in only_media_ids

      assert conn
             |> get("/api/v1/timelines/list/#{list.id}?only_media=true&local=true&remote=true")
             |> json_response_and_validate_schema(200) == []
    end
  end

  describe "hashtag" do
    setup do: oauth_access(["n/a"])

    @tag capture_log: true
    test "hashtag timeline", %{conn: conn} do
      following = insert(:user)

      {:ok, activity} = CommonAPI.post(following, %{status: "test #2hu"})
      with_media = create_with_media_activity(following)

      remote = insert(:user, local: false)
      remote_activity = create_remote_activity(remote)

      all_ids =
        conn
        |> get("/api/v1/timelines/tag/2hu")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert activity.id in all_ids
      assert with_media.id in all_ids
      assert remote_activity.id in all_ids

      # works for different capitalization too
      all_ids =
        conn
        |> get("/api/v1/timelines/tag/2HU")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert activity.id in all_ids
      assert with_media.id in all_ids
      assert remote_activity.id in all_ids

      local_ids =
        conn
        |> get("/api/v1/timelines/tag/2hu?local=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      assert activity.id in local_ids
      assert with_media.id in local_ids
      refute remote_activity.id in local_ids

      remote_ids =
        conn
        |> get("/api/v1/timelines/tag/2hu?remote=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      refute activity.id in remote_ids
      refute with_media.id in remote_ids
      assert remote_activity.id in remote_ids

      media_ids =
        conn
        |> get("/api/v1/timelines/tag/2hu?only_media=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      refute activity.id in media_ids
      assert with_media.id in media_ids
      refute remote_activity.id in media_ids

      media_local_ids =
        conn
        |> get("/api/v1/timelines/tag/2hu?only_media=true&local=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      refute activity.id in media_local_ids
      assert with_media.id in media_local_ids
      refute remote_activity.id in media_local_ids

      ids =
        conn
        |> get("/api/v1/timelines/tag/2hu?only_media=true&local=true&remote=true")
        |> json_response_and_validate_schema(:ok)
        |> Enum.map(& &1["id"])

      refute activity.id in ids
      refute with_media.id in ids
      refute remote_activity.id in ids

      assert conn
             |> get("/api/v1/timelines/tag/2hu?only_media=true&remote=true")
             |> json_response_and_validate_schema(:ok) == []
    end

    test "multi-hashtag timeline", %{conn: conn} do
      user = insert(:user)

      {:ok, activity_test} = CommonAPI.post(user, %{status: "#test"})
      {:ok, activity_test1} = CommonAPI.post(user, %{status: "#test #test1"})
      {:ok, activity_none} = CommonAPI.post(user, %{status: "#test #none"})

      any_test = get(conn, "/api/v1/timelines/tag/test?any[]=test1")

      [status_none, status_test1, status_test] = json_response_and_validate_schema(any_test, :ok)

      assert to_string(activity_test.id) == status_test["id"]
      assert to_string(activity_test1.id) == status_test1["id"]
      assert to_string(activity_none.id) == status_none["id"]

      restricted_test = get(conn, "/api/v1/timelines/tag/test?all[]=test1&none[]=none")

      assert [status_test1] == json_response_and_validate_schema(restricted_test, :ok)

      all_test = get(conn, "/api/v1/timelines/tag/test?all[]=none")

      assert [status_none] == json_response_and_validate_schema(all_test, :ok)
    end

    test "muted emotions", %{conn: conn} do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: ["read:statuses"])

      conn =
        conn
        |> assign(:user, user)
        |> assign(:token, token)

      other_user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "test #2hu"})

      {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, "🎅")
      User.mute(user, other_user)

      result =
        conn
        |> get("/api/v1/timelines/tag/2hu")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => []
                 }
               }
             ] = result

      result =
        conn
        |> get("/api/v1/timelines/tag/2hu?with_muted=true")
        |> json_response_and_validate_schema(200)

      assert [
               %{
                 "pleroma" => %{
                   "emoji_reactions" => [%{"count" => 1, "me" => false, "name" => "🎅"}]
                 }
               }
             ] = result
    end
  end

  describe "hashtag timeline handling of restrict_unauthenticated setting" do
    setup do
      user = insert(:user)
      {:ok, activity1} = CommonAPI.post(user, %{status: "test #tag1"})
      {:ok, _activity2} = CommonAPI.post(user, %{status: "test #tag1"})

      activity1
      |> Ecto.Changeset.change(%{local: false})
      |> Pleroma.Repo.update()

      base_uri = "/api/v1/timelines/tag/tag1"
      error_response = %{"error" => "authorization required for timeline view"}

      %{base_uri: base_uri, error_response: error_response}
    end

    defp ensure_authenticated_access(base_uri) do
      %{conn: auth_conn} = oauth_access(["read:statuses"])

      res_conn = get(auth_conn, "#{base_uri}?local=true")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1

      res_conn = get(auth_conn, "#{base_uri}?local=false")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 2
    end

    test "with default settings on private instances, returns 403 for unauthenticated users", %{
      conn: conn,
      base_uri: base_uri,
      error_response: error_response
    } do
      clear_config([:instance, :public], false)
      clear_config([:restrict_unauthenticated, :timelines])

      for local <- [true, false] do
        res_conn = get(conn, "#{base_uri}?local=#{local}")

        assert json_response_and_validate_schema(res_conn, :unauthorized) == error_response
      end

      ensure_authenticated_access(base_uri)
    end

    test "with `%{local: true, federated: true}`, returns 403 for unauthenticated users", %{
      conn: conn,
      base_uri: base_uri,
      error_response: error_response
    } do
      clear_config([:restrict_unauthenticated, :timelines, :local], true)
      clear_config([:restrict_unauthenticated, :timelines, :federated], true)

      for local <- [true, false] do
        res_conn = get(conn, "#{base_uri}?local=#{local}")

        assert json_response_and_validate_schema(res_conn, :unauthorized) == error_response
      end

      ensure_authenticated_access(base_uri)
    end

    test "with `%{local: false, federated: true}`, forbids unauthenticated access to federated timeline",
         %{conn: conn, base_uri: base_uri, error_response: error_response} do
      clear_config([:restrict_unauthenticated, :timelines, :local], false)
      clear_config([:restrict_unauthenticated, :timelines, :federated], true)

      res_conn = get(conn, "#{base_uri}?local=true")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 1

      res_conn = get(conn, "#{base_uri}?local=false")
      assert json_response_and_validate_schema(res_conn, :unauthorized) == error_response

      ensure_authenticated_access(base_uri)
    end

    test "with `%{local: true, federated: false}`, forbids unauthenticated access to public timeline" <>
           "(but not to local public activities which are delivered as part of federated timeline)",
         %{conn: conn, base_uri: base_uri, error_response: error_response} do
      clear_config([:restrict_unauthenticated, :timelines, :local], true)
      clear_config([:restrict_unauthenticated, :timelines, :federated], false)

      res_conn = get(conn, "#{base_uri}?local=true")
      assert json_response_and_validate_schema(res_conn, :unauthorized) == error_response

      # Note: local activities get delivered as part of federated timeline
      res_conn = get(conn, "#{base_uri}?local=false")
      assert length(json_response_and_validate_schema(res_conn, 200)) == 2

      ensure_authenticated_access(base_uri)
    end
  end

  defp create_remote_activity(user) do
    obj =
      insert(:note, %{
        data: %{
          "to" => [
            "https://www.w3.org/ns/activitystreams#Public",
            User.ap_followers(user)
          ]
        },
        user: user
      })

    insert(:note_activity, %{
      note: obj,
      recipients: [
        "https://www.w3.org/ns/activitystreams#Public",
        User.ap_followers(user)
      ],
      user: user,
      local: false
    })
  end

  defp create_with_media_activity(user) do
    obj = insert(:attachment_note, user: user)

    insert(:note_activity, %{
      note: obj,
      recipients: ["https://www.w3.org/ns/activitystreams#Public", User.ap_followers(user)],
      user: user
    })
  end

  defp rss_feed(feed_url, item_url) do
    """
    <?xml version="1.0" encoding="utf-8"?>
    <rss version="2.0">
      <channel>
        <title>ZeroHedge News</title>
        <description>News and market commentary.</description>
        <link>https://cms.example.org/</link>
        <item>
          <title>First post</title>
          <link>#{item_url}</link>
          <guid>#{feed_url}#item-1</guid>
          <description>&lt;span&gt;First post&lt;/span&gt;&lt;p&gt;A feed entry.&lt;/p&gt;</description>
          <pubDate>Wed, 24 Jun 2026 12:00:00 GMT</pubDate>
        </item>
      </channel>
    </rss>
    """
  end

  defp longform_article(author, to, cc) do
    insert(:note,
      user: author,
      data: %{
        "type" => "Article",
        "name" => "Longform refresh",
        "content" => "<p>An article for the native timeline.</p>",
        "to" => to,
        "cc" => cc
      }
    )
  end

  defp longform_activity(author, note) do
    to = note.data["to"]
    cc = note.data["cc"]

    insert(:note_activity,
      user: author,
      note: note,
      recipients: to ++ cc,
      data_attrs: %{"to" => to, "cc" => cc}
    )
  end

  @doc false
  def observe_native_refresh(_event, _measurements, %{query: sql}, {owner, reference}) do
    if owner == self() and is_binary(sql) and String.contains?(sql, "native_feed_object_ids") do
      send(owner, {reference, sql})
    end
  end
end

# end of timeline_controller_test.exs
