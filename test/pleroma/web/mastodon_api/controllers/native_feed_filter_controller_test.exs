# SPDX-License-Identifier: AGPL-3.0-only
# Project: Unfathomably native discovery API
# File: native_feed_filter_controller_test.exs
# Purpose: Verify bounded native facets and their cursor contract over HTTP.
# Responsibilities: Query integration, validation, visibility and pagination.
# This file does not post production content or federate test fixtures to peers.

defmodule Pleroma.Web.MastodonAPI.NativeFeedFilterControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.InstanceView

  defp post_media(user, status, type, visibility \\ "public") do
    {:ok, activity} = CommonAPI.post(user, %{status: status, visibility: visibility})
    object = Object.normalize(activity, false)
    data = Map.merge(object.data, %{"type" => type, "url" => "https://media.example/native"})
    Repo.update!(Ecto.Changeset.change(object, data: data))
    activity
  end

  @tag :original_native_filter_gap
  test "media inclusion is applied before rendering", %{conn: conn} do
    %{user: user, conn: conn} = oauth_access(["read:statuses"], conn: conn)
    image = post_media(user, "Photo", "Image")
    post_media(user, "Audio", "Audio")

    result =
      get(conn, "/api/v1/timelines/public", %{only_native: true, native_media_types: ["image"]})

    assert [
             %{
               "id" => id,
               "pleroma" => %{"native" => %{"fields" => %{"media_types" => ["image"]}}}
             }
           ] =
             json_response_and_validate_schema(result, 200)

    assert id == image.id
  end

  @tag :original_native_filter_gap
  test "native tag include and exclude facets compose with media", %{conn: conn} do
    %{user: user, conn: conn} = oauth_access(["read:statuses"], conn: conn)
    image = post_media(user, "Photo #books", "Image")
    post_media(user, "Hidden #books #nsfw", "Image")
    post_media(user, "Unrelated #cats", "Image")

    result =
      get(conn, "/api/v1/timelines/public", %{
        only_native: true,
        native_media_types: ["image"],
        native_tags: ["BOOKS"],
        native_exclude_tags: ["nsfw"]
      })

    assert Enum.map(json_response_and_validate_schema(result, 200), & &1["id"]) == [image.id]
  end

  test "array-valued media types remain discoverable through the native API", %{conn: conn} do
    %{user: user, conn: conn} = oauth_access(["read:statuses"], conn: conn)

    types = [
      ["Document", "Audio"],
      ["Audio"],
      "https://www.w3.org/ns/activitystreams#Audio",
      "as:Audio"
    ]

    audio = Enum.map(types, &post_media(user, "Typed audio", &1))

    result =
      get(conn, "/api/v1/timelines/public", %{only_native: true, native_media_types: ["audio"]})

    statuses = json_response_and_validate_schema(result, 200)
    assert Enum.sort(Enum.map(statuses, & &1["id"])) == Enum.sort(Enum.map(audio, & &1.id))

    assert Enum.all?(
             statuses,
             &(get_in(&1, ["pleroma", "native", "fields", "media_types"]) == ["audio"])
           )
  end

  @tag :original_native_filter_gap
  test "facet arrays cannot exceed their bounded API sizes", %{conn: conn} do
    %{conn: conn} = oauth_access(["read:statuses"], conn: conn)

    result =
      get(conn, "/api/v1/timelines/public", %{
        only_native: true,
        native_tags: List.duplicate("tag", 11)
      })

    assert json_response(result, 400)
  end

  test "media exclusions veto objects and do not bypass privacy", %{conn: conn} do
    %{user: user, conn: conn} = oauth_access(["read:statuses"], conn: conn)
    image = post_media(user, "Photo", "Image")
    post_media(user, "Audio", "Audio")
    private = post_media(user, "Private", "Image", "private")
    other_user = Pleroma.Factory.insert(:user)
    other_private = post_media(other_user, "Not addressed to the viewer", "Image", "private")

    # Worlds includes records addressed to its viewer, unlike an ordinary
    # public timeline. Filtering must preserve that authorization boundary.
    assert user.ap_id in private.recipients
    refute user.ap_id in other_private.recipients
    refute Pleroma.Constants.as_public() in private.recipients
    refute Pleroma.Constants.as_public() in other_private.recipients

    result =
      get(conn, "/api/v1/timelines/public", %{
        only_native: true,
        native_exclude_media_types: ["audio"]
      })

    assert Enum.map(json_response_and_validate_schema(result, 200), & &1["id"]) == [
             private.id,
             image.id
           ]

    %{conn: unrelated_conn} = oauth_access(["read:statuses"], conn: build_conn())

    unrelated_result =
      get(unrelated_conn, "/api/v1/timelines/public", %{
        only_native: true,
        native_exclude_media_types: ["audio"]
      })

    assert Enum.map(json_response_and_validate_schema(unrelated_result, 200), & &1["id"]) == [
             image.id
           ]
  end

  test "cursor links preserve all facets and do not mix in an unfiltered page", %{conn: conn} do
    %{user: user, conn: conn} = oauth_access(["read:statuses"], conn: conn)
    first = post_media(user, "First #books", "Image")
    post_media(user, "Unrelated", "Audio")
    second = post_media(user, "Second #books", "Image")

    params = %{
      only_native: true,
      native_media_types: ["image"],
      native_exclude_media_types: ["audio"],
      native_tags: ["books"],
      native_exclude_tags: ["nsfw"],
      limit: 1
    }

    result = get(conn, "/api/v1/timelines/public", params)
    assert [%{"id" => id}] = json_response_and_validate_schema(result, 200)
    assert id == second.id
    [link] = get_resp_header(result, "link")
    [_, next] = Regex.run(~r/<([^>]+)>; rel="next"/, link)
    query = next |> URI.parse() |> Map.fetch!(:query) |> Plug.Conn.Query.decode()
    assert query["native_media_types"] == ["image"]
    assert query["native_exclude_media_types"] == ["audio"]
    assert query["native_tags"] == ["books"]
    assert query["native_exclude_tags"] == ["nsfw"]
    result = get(conn, "/api/v1/timelines/public", query)
    assert [%{"id" => id}] = json_response_and_validate_schema(result, 200)
    assert id == first.id
  end

  test "invalid media kinds and tag lengths are client errors", %{conn: conn} do
    %{conn: conn} = oauth_access(["read:statuses"], conn: conn)

    for params <- [
          %{native_media_types: ["hostname"]},
          %{native_media_types: ["audio\n"]},
          %{native_tags: [String.duplicate("x", 65)]},
          %{native_tags: ["two words"]}
        ] do
      result = get(conn, "/api/v1/timelines/public", Map.put(params, :only_native, true))
      assert json_response(result, 400)
    end
  end

  test "native facets must not silently widen ordinary public queries", %{conn: conn} do
    %{conn: conn} = oauth_access(["read:statuses"], conn: conn)
    result = get(conn, "/api/v1/timelines/public", %{native_media_types: ["image"]})
    assert json_response(result, 400)
  end

  test "instance features advertise this query contract explicitly" do
    assert "native_feed_filters" in InstanceView.features()
  end

  test "profile family pages preserve visibility and cursor through the indexed filter", %{
    conn: conn
  } do
    %{user: author, conn: author_conn} = oauth_access(["read:statuses"], conn: conn)
    first = post_media(author, "First track", "Audio")
    post_media(author, "Photo", "Image")
    second = post_media(author, "Second track", "Audio")
    private = post_media(author, "Private track", "Audio", "private")
    path = "/api/v1/accounts/#{author.id}/statuses"
    params = %{native_family: "audio", limit: 1}

    assert [%{"id" => id}] = author_conn |> get(path, params) |> json_response(200)
    assert id == private.id

    %{conn: reader_conn} = oauth_access(["read:statuses"], conn: build_conn())
    result = get(reader_conn, path, params)
    assert [%{"id" => id}] = json_response(result, 200)
    assert id == second.id

    [link] = get_resp_header(result, "link")
    [_, next] = Regex.run(~r/<([^>]+)>; rel="next"/, link)
    query = next |> URI.parse() |> Map.fetch!(:query) |> Plug.Conn.Query.decode()
    assert query["native_family"] == "audio"
    assert [%{"id" => id}] = reader_conn |> get(path, query) |> json_response(200)
    assert id == first.id
  end

  test "profile family lookup follows object changes and includes another author's boost", %{
    conn: conn
  } do
    %{user: booster, conn: conn} = oauth_access(["read:statuses"], conn: conn)
    author = insert(:user)
    activity = post_media(author, "A track to boost", "Audio")
    object = Object.normalize(activity, false)
    assert {:ok, boost} = CommonAPI.repeat(activity.id, booster)

    path = "/api/v1/accounts/#{booster.id}/statuses"
    audio = %{native_family: "audio"}

    assert [%{"id" => boost_id, "reblog" => %{"id" => source_id}}] =
             conn |> get(path, audio) |> json_response(200)

    assert boost_id == boost.id
    assert source_id == activity.id

    changed = Map.put(object.data, "type", "Image")
    object = Repo.update!(Ecto.Changeset.change(object, data: changed))

    assert [] == conn |> recycle() |> get(path, audio) |> json_response(200)

    assert [%{"id" => ^boost_id}] =
             conn |> recycle() |> get(path, %{native_family: "photo"}) |> json_response(200)

    # Removing the object must remove its native entry in the same transaction.
    Repo.delete!(object)
    assert [] == conn |> recycle() |> get(path, %{native_family: "photo"}) |> json_response(200)

    assert %{rows: [[false]]} =
             Repo.query!(
               "SELECT EXISTS(SELECT 1 FROM native_feed_object_ids WHERE object_id = $1)",
               [
                 object.id
               ]
             )
  end
end

# end of native_feed_filter_controller_test.exs
