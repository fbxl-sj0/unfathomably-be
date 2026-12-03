# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.FederatedSourceTimelineControllerTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.User

  import Pleroma.Factory

  require Pleroma.Constants

  describe "GET /api/v1/timelines/feeds" do
    setup do: oauth_access(["read:statuses"])

    test "returns root posts authored by followed feeds", %{conn: conn, user: user} do
      source =
        insert(:user,
          actor_type: "Application",
          local: false,
          nickname: "library@audio.example",
          ap_id: "https://audio.example/federation/music/libraries/everyone",
          name: "Everyone's Music"
        )

      unfollowed_source =
        insert(:user,
          actor_type: "Application",
          local: false,
          nickname: "other@audio.example",
          ap_id: "https://audio.example/federation/music/libraries/other"
        )

      {:ok, _, _} = User.follow(user, source)

      context = "https://audio.example/tracks/1"

      root =
        insert(:note,
          user: source,
          data: %{
            "content" => "<p>A followed feed root.</p>",
            "context" => context,
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      followed_activity =
        insert(:note_activity,
          user: source,
          note: root,
          local: false,
          data_attrs: %{
            "context" => context,
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      reply =
        insert(:note,
          user: source,
          data: %{
            "content" => "<p>A followed feed reply.</p>",
            "context" => context,
            "inReplyTo" => root.data["id"],
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      insert(:note_activity,
        user: source,
        note: reply,
        local: false,
        data_attrs: %{
          "context" => context,
          "to" => [Pleroma.Constants.as_public()]
        }
      )

      other_root =
        insert(:note,
          user: unfollowed_source,
          data: %{
            "content" => "<p>An unfollowed feed root.</p>",
            "to" => [Pleroma.Constants.as_public()]
          }
        )

      insert(:note_activity,
        user: unfollowed_source,
        note: other_root,
        local: false,
        data_attrs: %{"to" => [Pleroma.Constants.as_public()]}
      )

      assert [%{"id" => followed_activity_id, "content" => content}] =
               conn
               |> get("/api/v1/timelines/feeds")
               |> json_response(200)

      assert followed_activity_id == to_string(followed_activity.id)
      assert content =~ "A followed feed root"
    end

    test "filters the feed timeline to followed RSS sources", %{conn: conn, user: user} do
      rss_source =
        insert(:user,
          actor_type: "Service",
          local: false,
          nickname: "rss-example@news.example",
          ap_id: "https://news.example/feed.xml",
          name: "Example RSS"
        )

      application_source =
        insert(:user,
          actor_type: "Application",
          local: false,
          nickname: "bot@example.org",
          ap_id: "https://example.org/users/bot",
          name: "Example Bot"
        )

      {:ok, _, _} = User.follow(user, rss_source)
      {:ok, _, _} = User.follow(user, application_source)

      rss_activity = insert(:note_activity, user: rss_source, local: false)
      insert(:note_activity, user: application_source, local: false)

      assert [%{"id" => activity_id}] =
               conn
               |> get("/api/v1/timelines/feeds?source_profile=rss_feed")
               |> json_response(200)

      assert activity_id == to_string(rss_activity.id)
    end

    test "pages eligible RSS results across sources", %{conn: conn, user: user} do
      first = insert_rss_source("first")
      second = insert_rss_source("second")
      {:ok, _, _} = User.follow(user, first)
      {:ok, _, _} = User.follow(user, second)

      oldest = insert(:note_activity, user: first, local: false)
      middle = insert(:note_activity, user: first, local: false)
      newest = insert(:note_activity, user: second, local: false)
      parent = Pleroma.Object.normalize(middle, fetch: false)

      for _ <- 1..2 do
        note =
          insert(:note,
            user: first,
            data: %{
              "inReplyTo" => parent.data["id"],
              "to" => [Pleroma.Constants.as_public()]
            }
          )

        insert(:note_activity, user: first, note: note, local: false)
      end

      path = "/api/v1/timelines/feeds?source_profile=rss_feed"
      reference = make_ref()
      query_event = (Pleroma.Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

      :ok =
        :telemetry.attach(
          reference,
          query_event,
          &__MODULE__.observe_source_page/4,
          {self(), reference}
        )

      try do
        assert feed_ids(conn, path <> "&limit=2") == Enum.map([newest, middle], & &1.id)
        assert_receive {^reference, sql}
        assert sql =~ "INNER JOIN LATERAL"

        assert feed_ids(conn, path <> "&limit=1&max_id=#{newest.id}") == [middle.id]
        assert feed_ids(conn, path <> "&limit=1&min_id=#{oldest.id}") == [middle.id]
        assert feed_ids(conn, path <> "&limit=2&since_id=#{oldest.id}") == [newest.id, middle.id]
      after
        :telemetry.detach(reference)
      end
    end
  end

  defp insert_rss_source(name) do
    insert(:user,
      actor_type: "Service",
      local: false,
      nickname: "#{name}@news.example",
      ap_id: "https://news.example/#{name}.xml"
    )
  end

  defp feed_ids(conn, path) do
    conn
    |> get(path)
    |> json_response(200)
    |> Enum.map(& &1["id"])
  end

  @doc false
  def observe_source_page(_event, _measure, %{query: sql}, {owner, reference}) do
    if owner == self() and is_binary(sql) and String.contains?(sql, "LIMIT") and
         String.contains?(sql, ~s(FROM "activities")) and String.contains?(sql, "thread_mutes") do
      send(owner, {reference, sql})
    end
  end
end
