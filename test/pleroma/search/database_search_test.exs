# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Search.DatabaseSearchTest do
  alias Pleroma.Search.DatabaseSearch, as: Search
  alias Pleroma.Web.CommonAPI
  import Pleroma.Factory

  use Pleroma.DataCase, async: true

  test "it finds something" do
    user = insert(:user)
    {:ok, post} = CommonAPI.post(user, %{status: "it's wednesday my dudes"})

    [result] = Search.search(nil, "wednesday")

    assert result.id == post.id
  end

  test "it ranks text matches before using recency to break ties" do
    user = insert(:user)

    {:ok, stronger_match} =
      CommonAPI.post(user, %{status: "violet comet violet comet violet comet"})

    {:ok, weaker_match} = CommonAPI.post(user, %{status: "violet comet"})

    results = Search.search(nil, "violet comet")

    assert Enum.map(results, & &1.id) == [stronger_match.id, weaker_match.id]
  end

  test "it finds content warnings" do
    user = insert(:user)
    {:ok, post} = CommonAPI.post(user, %{status: "ordinary body", spoiler_text: "hidden walrus"})

    [result] = Search.search(nil, "walrus")

    assert result.id == post.id
  end

  test "it scopes status search to content or content warnings" do
    user = insert(:user)
    content_marker = "scopebody#{System.unique_integer([:positive])}"
    warning_marker = "scopewarning#{System.unique_integer([:positive])}"

    {:ok, body_post} =
      CommonAPI.post(user, %{status: "#{content_marker} in the body", visibility: "public"})

    {:ok, warning_post} =
      CommonAPI.post(user, %{
        status: "ordinary body text",
        spoiler_text: "#{warning_marker} in the warning",
        visibility: "public"
      })

    assert [result] = Search.search(nil, "content:#{content_marker}")
    assert result.id == body_post.id

    assert [result] = Search.search(nil, "content_warning:#{warning_marker}")
    assert result.id == warning_post.id

    assert [] = Search.search(nil, "content:#{warning_marker}")
    assert [] = Search.search(nil, "content_warning:#{content_marker}")
    assert [] = Search.search(nil, "content:")

    assert [] =
             Search.search(
               nil,
               "content:#{content_marker} content_warning:#{warning_marker}"
             )
  end

  test "it filters replies and removes the operator from the text query" do
    user = insert(:user)

    {:ok, root} =
      CommonAPI.post(user, %{status: "violet comet search fixture", visibility: "public"})

    {:ok, reply} =
      CommonAPI.post(user, %{
        status: "violet comet search fixture reply",
        in_reply_to_status_id: root.id,
        visibility: "public"
      })

    assert [result] = Search.search(nil, "violet comet is:reply")
    assert result.id == reply.id
  end

  test "it applies status filters when the free-text query is empty" do
    user = insert(:user)
    {:ok, root} = CommonAPI.post(user, %{status: "empty query fixture", visibility: "public"})

    {:ok, reply} =
      CommonAPI.post(user, %{
        status: "reply to empty query fixture",
        in_reply_to_status_id: root.id,
        visibility: "public"
      })

    assert [result] = Search.search(nil, "is:reply")
    assert result.id == reply.id
  end

  test "it recognizes operators outside quotes and preserves quoted operator text" do
    assert {"violet \"is:reply\"", %{is_reply: [true]}} =
             Pleroma.Search.parse_status_query("violet is:reply \"is:reply\"")

    {query, filters} = Pleroma.Search.parse_status_query("is:reply is:notreply")

    assert query == ""
    assert Enum.sort(filters.is_reply) == [false, true]

    assert {"", %{has_audio: [true], has_image: [true], has_video: [true]}} =
             Pleroma.Search.parse_status_query("has:image has:video has:audio")

    assert {"", %{local: [true], is_reply: [true]}} =
             Pleroma.Search.parse_status_query("is:local is:reply")

    assert {"", %{local: [false]}} = Pleroma.Search.parse_status_query("is:remote")

    assert {"winter", %{from: ["alice@example.org"]}} =
             Pleroma.Search.parse_status_query("winter from:@alice@example.org")

    assert {"winter", %{relation: [:following]}} =
             Pleroma.Search.parse_status_query("winter relation:following")

    assert {"winter", %{relation: [:followers]}} =
             Pleroma.Search.parse_status_query("winter relation:followers")

    assert {"waterfall", %{search_field: [:content]}} =
             Pleroma.Search.parse_status_query("content:waterfall")

    assert {"warning", %{search_field: [:summary]}} =
             Pleroma.Search.parse_status_query("content_warning:warning")

    assert {"\"red fox\"", %{search_field: [:content]}} =
             Pleroma.Search.parse_status_query(~s(content: "red fox"))

    assert {"waterfall warning", %{search_field: fields}} =
             Pleroma.Search.parse_status_query("content:waterfall content_warning:warning")

    assert Enum.sort(fields) == [:content, :summary]
  end

  test "it scopes status search to the known author handle" do
    author = insert(:user)
    other_author = insert(:user)
    marker = "author-filter-#{System.unique_integer([:positive])}"

    {:ok, expected} = CommonAPI.post(author, %{status: marker, visibility: "public"})
    CommonAPI.post(other_author, %{status: marker, visibility: "public"})

    assert [result] = Search.search(nil, "#{marker} from:@#{author.nickname}")
    assert result.id == expected.id

    assert [] =
             Search.search(
               nil,
               "#{marker} from:@#{author.nickname} from:@#{other_author.nickname}"
             )

    assert [] = Search.search(nil, "#{marker} from:unknown@invalid.example")
  end

  test "it scopes status search to followed and follower actors" do
    reader = insert(:user)
    followed_user = insert(:user)
    follower = insert(:user)
    unrelated_user = insert(:user)
    marker = "relationship-filter-#{System.unique_integer([:positive])}"

    CommonAPI.follow(reader, followed_user)
    CommonAPI.follow(follower, reader)

    {:ok, followed_post} =
      CommonAPI.post(followed_user, %{status: "#{marker} following", visibility: "public"})

    {:ok, follower_post} =
      CommonAPI.post(follower, %{status: "#{marker} follower", visibility: "public"})

    {:ok, _unrelated_post} =
      CommonAPI.post(unrelated_user, %{status: "#{marker} unrelated", visibility: "public"})

    assert [result] = Search.search(reader, "#{marker} relation:following")
    assert result.id == followed_post.id

    assert [result] = Search.search(reader, "#{marker} relation:followers")
    assert result.id == follower_post.id

    assert [] = Search.search(nil, "#{marker} relation:following")
    assert [] = Search.search(nil, "#{marker} relation:followers")
  end

  test "it filters media search operators by ActivityPub attachment type" do
    user = insert(:user)

    fixtures = [
      {"image", "has:image", [%{"type" => "Document", "mediaType" => "image/jpeg"}]},
      {"video", "has:video", %{"type" => "Document", "mediaType" => "video/mp4"}},
      {"audio", "has:audio", [%{"type" => "Document", "mediaType" => "audio/mpeg"}]}
    ]

    Enum.each(fixtures, fn {label, operator, attachments} ->
      {:ok, activity} =
        CommonAPI.post(user, %{status: "media operator fixture #{label}", visibility: "public"})

      assert {:ok, _object} =
               Pleroma.Object.update_data(activity.object, %{"attachment" => attachments})

      assert [result] = Search.search(nil, operator)
      assert result.id == activity.id
    end)
  end

  test "it finds local-only posts for authenticated users" do
    user = insert(:user)
    reader = insert(:user)
    {:ok, post} = CommonAPI.post(user, %{status: "it's wednesday my dudes", visibility: "local"})

    [result] = Search.search(reader, "wednesday")

    assert result.id == post.id
  end

  test "it does not find local-only posts for anonymous users" do
    user = insert(:user)
    {:ok, _post} = CommonAPI.post(user, %{status: "it's wednesday my dudes", visibility: "local"})

    assert [] = Search.search(nil, "wednesday")
  end

  test "it filters local and remote statuses" do
    clear_config([:instance, :limit_to_local_content], false)
    user = insert(:user)

    {:ok, local_post} =
      CommonAPI.post(user, %{status: "origin filter local", visibility: "public"})

    {:ok, remote_post} =
      CommonAPI.post(user, %{status: "origin filter remote", visibility: "public"})

    Pleroma.Repo.update!(Ecto.Changeset.change(remote_post, local: false))

    local_results = Search.search(nil, "is:local")
    remote_results = Search.search(nil, "is:remote")

    assert Enum.any?(local_results, &(&1.id == local_post.id))
    refute Enum.any?(local_results, &(&1.id == remote_post.id))
    assert Enum.any?(remote_results, &(&1.id == remote_post.id))
    refute Enum.any?(remote_results, &(&1.id == local_post.id))
  end

  test "using plainto_tsquery on postgres < 11" do
    postgres_version_key = {Pleroma.Repo, :postgres_version}
    old_version = :persistent_term.get(postgres_version_key, nil)

    :persistent_term.put(postgres_version_key, 10.0)

    on_exit(fn ->
      if is_nil(old_version) do
        :persistent_term.erase(postgres_version_key)
      else
        :persistent_term.put(postgres_version_key, old_version)
      end
    end)

    user = insert(:user)
    {:ok, post} = CommonAPI.post(user, %{status: "it's wednesday my dudes"})
    {:ok, _post2} = CommonAPI.post(user, %{status: "it's wednesday my bros"})

    # plainto doesn't understand complex queries
    assert [result] = Search.search(nil, "wednesday -dudes")

    assert result.id == post.id
  end

  test "using websearch_to_tsquery" do
    user = insert(:user)
    {:ok, _post} = CommonAPI.post(user, %{status: "it's wednesday my dudes"})
    {:ok, other_post} = CommonAPI.post(user, %{status: "it's wednesday my bros"})

    assert [result] = Search.search(nil, "wednesday -dudes")

    assert result.id == other_post.id
  end
end
