# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Feed.TagControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory
  import SweetXml

  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Feed.FeedView

  setup do: clear_config([:feed])

  test "renders the frontend for an extensionless browser tag route", %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "text/html")
      |> get("/tags/pleromaart")

    assert get_resp_header(conn, "content-type") == ["text/html; charset=utf-8"]
    response(conn, 200)
  end

  test "gets a feed (ATOM)", %{conn: conn} do
    clear_config(
      [:feed, :post_title],
      %{max_length: 25, omission: "..."}
    )

    user = insert(:user)
    {:ok, activity1} = CommonAPI.post(user, %{status: "yeah #PleromaArt"})

    object = Object.normalize(activity1, fetch: false)

    object_data =
      Map.put(object.data, "attachment", [
        %{
          "url" => [
            %{
              "href" =>
                "https://peertube.moe/static/webseed/df5f464b-be8d-46fb-ad81-2d4c2d1630e3-480.mp4",
              "mediaType" => "video/mp4",
              "type" => "Link"
            }
          ]
        }
      ])

    object
    |> Ecto.Changeset.change(data: object_data)
    |> Pleroma.Repo.update()

    {:ok, activity2} = CommonAPI.post(user, %{status: "42 This is :moominmamma #PleromaArt"})

    {:ok, _activity3} = CommonAPI.post(user, %{status: "This is :moominmamma"})

    response =
      conn
      |> put_req_header("accept", "application/atom+xml")
      |> get(tag_feed_path(conn, :feed, "pleromaart.atom"))
      |> response(200)

    xml = parse(response)

    assert xpath(xml, ~x"//feed/title/text()") == ~c"#pleromaart"

    assert xpath(xml, ~x"//feed/entry/title/text()"l) == [
             ~c"42 This is :moominmamm...",
             ~c"yeah #PleromaArt"
           ]

    assert xpath(xml, ~x"//feed/entry/author/name/text()"ls) == [user.nickname, user.nickname]

    conn =
      conn
      |> put_req_header("accept", "application/atom+xml")
      |> get("/tags/pleromaart.atom", %{"max_id" => activity2.id})

    assert get_resp_header(conn, "content-type") == ["application/atom+xml; charset=utf-8"]
    resp = response(conn, 200)
    xml = parse(resp)

    assert xpath(xml, ~x"//feed/title/text()") == ~c"#pleromaart"

    assert xpath(xml, ~x"//feed/entry/title/text()"l) == [
             ~c"yeah #PleromaArt"
           ]
  end

  test "renders tagged objects without content", %{conn: conn} do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Tagged object #NoContent"})
    object = Object.normalize(activity, fetch: false)

    object
    |> Ecto.Changeset.change(
      data:
        object.data
        |> Map.delete("content")
        |> Map.put("name", "A titled federated object")
    )
    |> Pleroma.Repo.update!()

    response =
      conn
      |> put_req_header("accept", "application/atom+xml")
      |> get(tag_feed_path(conn, :feed, "nocontent.atom"))
      |> response(200)

    xml = parse(response)
    assert xpath(xml, ~x"//feed/entry/title/text()"s) == "A titled federated object"
  end

  test "renders only valid per-item languages in RSS", %{conn: conn} do
    user = insert(:user)

    for {status, language} <- [
          {"valid #rsslanguage", "en-GB"},
          {"missing #rsslanguage", :missing},
          {"invalid #rsslanguage", "en&<script>"}
        ] do
      {:ok, activity} = CommonAPI.post(user, %{status: status})
      object = Object.normalize(activity, fetch: false)

      data =
        case language do
          :missing -> Map.delete(object.data, "language")
          value -> Map.put(object.data, "language", value)
        end

      object
      |> Ecto.Changeset.change(data: data)
      |> Pleroma.Repo.update!()
    end

    resp =
      conn
      |> put_req_header("accept", "application/rss+xml")
      |> get(tag_feed_path(conn, :feed, "rsslanguage.rss"))
      |> response(200)

    xml = parse(resp)

    assert resp =~ ~s(xmlns:dc="http://purl.org/dc/elements/1.1/")
    assert xpath(xml, ~x"//channel/item/dc:language/text()"l) == [~c"en-GB"]
    refute resp =~ "en&<script>"
  end

  test "gets a feed (RSS)", %{conn: conn} do
    clear_config(
      [:feed, :post_title],
      %{max_length: 25, omission: "..."}
    )

    user = insert(:user)
    {:ok, activity1} = CommonAPI.post(user, %{status: "yeah #PleromaArt"})

    object = Object.normalize(activity1, fetch: false)

    object_data =
      Map.put(object.data, "attachment", [
        %{
          "url" => [
            %{
              "href" =>
                "https://peertube.moe/static/webseed/df5f464b-be8d-46fb-ad81-2d4c2d1630e3-480.mp4",
              "mediaType" => "video/mp4",
              "type" => "Link"
            }
          ]
        }
      ])

    object
    |> Ecto.Changeset.change(data: object_data)
    |> Pleroma.Repo.update()

    {:ok, activity2} = CommonAPI.post(user, %{status: "42 This is :moominmamma #PleromaArt"})

    {:ok, _activity3} = CommonAPI.post(user, %{status: "This is :moominmamma"})

    response =
      conn
      |> put_req_header("accept", "application/rss+xml")
      |> get(tag_feed_path(conn, :feed, "pleromaart.rss"))
      |> response(200)

    xml = parse(response)
    assert xpath(xml, ~x"//channel/title/text()") == ~c"#pleromaart"

    assert xpath(xml, ~x"//channel/description/text()"s) ==
             "These are public toots tagged with #pleromaart. You can interact with them if you have an account anywhere in the fediverse."

    assert xpath(xml, ~x"//channel/link/text()") ==
             ~c"#{Pleroma.Web.Endpoint.url()}/tag/pleromaart"

    assert xpath(xml, ~x"//channel/atom:link[@rel='self']/@href") ==
             ~c"#{Pleroma.Web.Endpoint.url()}/tags/pleromaart.rss"

    assert xpath(xml, ~x"//channel/webfeeds:logo/text()") ==
             ~c"#{Pleroma.Web.Endpoint.url()}/images/unfathomably-logo.svg"

    assert xpath(xml, ~x"//channel/item/title/text()"l) == [
             ~c"42 This is :moominmamm...",
             ~c"yeah #PleromaArt"
           ]

    assert xpath(xml, ~x"//channel/item/pubDate/text()"sl) == [
             FeedView.to_rfc2822(activity2.data["published"]),
             FeedView.to_rfc2822(activity1.data["published"])
           ]

    assert xpath(xml, ~x"//channel/item/enclosure/@url"sl) == [
             "https://peertube.moe/static/webseed/df5f464b-be8d-46fb-ad81-2d4c2d1630e3-480.mp4"
           ]

    obj1 = Object.normalize(activity1, fetch: false)
    obj2 = Object.normalize(activity2, fetch: false)

    assert xpath(xml, ~x"//channel/item/description/text()"sl) == [
             HtmlEntities.decode(FeedView.activity_content(obj2.data)),
             HtmlEntities.decode(FeedView.activity_content(obj1.data))
           ]

    response =
      conn
      |> put_req_header("accept", "application/rss+xml")
      |> get(tag_feed_path(conn, :feed, "pleromaart.rss"))
      |> response(200)

    xml = parse(response)
    assert xpath(xml, ~x"//channel/title/text()") == ~c"#pleromaart"

    assert xpath(xml, ~x"//channel/description/text()"s) ==
             "These are public toots tagged with #pleromaart. You can interact with them if you have an account anywhere in the fediverse."

    conn =
      conn
      |> put_req_header("accept", "application/rss+xml")
      |> get("/tags/pleromaart.rss", %{"max_id" => activity2.id})

    assert get_resp_header(conn, "content-type") == ["application/rss+xml; charset=utf-8"]
    resp = response(conn, 200)
    xml = parse(resp)

    assert xpath(xml, ~x"//channel/title/text()") == ~c"#pleromaart"

    assert xpath(xml, ~x"//channel/item/title/text()"l) == [
             ~c"yeah #PleromaArt"
           ]
  end

  describe "private instance" do
    setup do: clear_config([:instance, :public], false)

    test "returns 404 for tags feed", %{conn: conn} do
      conn
      |> put_req_header("accept", "application/rss+xml")
      |> get(tag_feed_path(conn, :feed, "pleromaart.rss"))
      |> response(404)
    end
  end
end
