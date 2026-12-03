# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.StaticFE.StaticFEControllerTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup_all do: clear_config([:static_fe, :enabled], true)

  setup %{conn: conn} do
    conn = put_req_header(conn, "accept", "text/html")
    user = insert(:user)

    %{conn: conn, user: user}
  end

  describe "user profile html" do
    test "just the profile as HTML", %{conn: conn, user: user} do
      conn = get(conn, "/users/#{user.nickname}")

      assert html_response(conn, 200) =~ user.nickname
    end

    test "profile shorthand route as HTML", %{conn: conn, user: user} do
      conn = get(conn, "/@#{user.nickname}")

      assert html_response(conn, 200) =~ user.nickname
    end

    test "remote compatibility status route falls back to the frontend", %{conn: conn} do
      user = insert(:user, local: false, nickname: "remote@social.example")
      {:ok, activity} = CommonAPI.post(user, %{status: "Remote post"})

      conn = get(conn, "/users/#{user.nickname}/statuses/#{activity.id}")

      assert html_response(conn, 200) =~ "</html>"
    end

    test "profile app subroutes fall back to the frontend app", %{conn: conn, user: user} do
      for tab <- ~w(with_replies followers following media favorites pins) do
        conn = get(conn, "/@#{user.nickname}/#{tab}")
        html = html_response(conn, 200)

        assert html =~ "</html>"
        refute html =~ "Post not found"
      end
    end

    test "remote profile shorthand route falls back to the frontend app", %{conn: conn} do
      user = insert(:user, local: false, nickname: "dwarvenallfather@www.minds.com")

      conn = get(conn, "/@#{user.nickname}")
      html = html_response(conn, 200)

      assert html =~ "</html>"
      refute html =~ "User not found"
    end

    test "renders profile HTML inside the default app layout", %{conn: conn, user: user} do
      conn = get(conn, "/users/#{user.nickname}")

      html = html_response(conn, 200)
      assert html =~ "<!DOCTYPE html>"
      assert html =~ ~s(class="instance-header")
      assert html =~ ~s(<link rel="stylesheet" href="/instance/static.css">)
    end

    test "404 when user not found", %{conn: conn} do
      conn = get(conn, "/users/limpopo")

      assert html_response(conn, 404) =~ "not found"
    end

    test "profile does not include private messages", %{conn: conn, user: user} do
      CommonAPI.post(user, %{status: "public"})
      CommonAPI.post(user, %{status: "private", visibility: "private"})

      conn = get(conn, "/users/#{user.nickname}")

      html = html_response(conn, 200)

      assert html =~ ">public<"
      refute html =~ ">private<"
    end

    test "pagination", %{conn: conn, user: user} do
      Enum.map(1..30, fn i -> CommonAPI.post(user, %{status: "test#{i}"}) end)

      conn = get(conn, "/users/#{user.nickname}")

      html = html_response(conn, 200)

      assert html =~ ">test30<"
      assert html =~ ">test11<"
      refute html =~ ">test10<"
      refute html =~ ">test1<"
    end

    test "pagination, page 2", %{conn: conn, user: user} do
      activities = Enum.map(1..30, fn i -> CommonAPI.post(user, %{status: "test#{i}"}) end)
      {:ok, a11} = Enum.at(activities, 11)

      conn = get(conn, "/users/#{user.nickname}?max_id=#{a11.id}")

      html = html_response(conn, 200)

      assert html =~ ">test1<"
      assert html =~ ">test10<"
      refute html =~ ">test20<"
      refute html =~ ">test29<"
    end

    test "does not require authentication on non-federating instances", %{
      conn: conn,
      user: user
    } do
      clear_config([:instance, :federating], false)

      conn = get(conn, "/users/#{user.nickname}")

      assert html_response(conn, 200) =~ user.nickname
    end

    test "returns 404 for local user with `restrict_unauthenticated/profiles/local` setting", %{
      conn: conn
    } do
      clear_config([:restrict_unauthenticated, :profiles, :local], true)

      local_user = insert(:user, local: true)

      conn
      |> get("/users/#{local_user.nickname}")
      |> html_response(404)
    end
  end

  describe "notice html" do
    test "single notice page", %{conn: conn, user: user} do
      {:ok, activity} = CommonAPI.post(user, %{status: "testing a thing!"})

      conn = get(conn, "/notice/#{activity.id}")

      html = html_response(conn, 200)
      assert html =~ "<header>"
      assert html =~ user.nickname
      assert html =~ "testing a thing!"
    end

    test "remote frontend post route falls back to the frontend app", %{conn: conn} do
      user = insert(:user, local: false, nickname: "alice@example.com")
      note = insert(:note, user: user, data: %{"url" => "https://example.com/notice/1"})
      activity = insert(:note_activity, user: user, note: note, local: false)

      conn = get(conn, "/@#{user.nickname}/posts/#{activity.id}")
      html = html_response(conn, 200)

      assert html =~ "</html>"
      refute html =~ "notice/1"
    end

    test "single notice page with missing object published date", %{conn: conn, user: user} do
      {:ok, activity} = CommonAPI.post(user, %{status: "testing a dateless thing!"})
      object = Object.normalize(activity, fetch: false)

      object
      |> Object.change(%{
        data:
          object.data
          |> Map.delete("published")
          |> Map.put("attachment", nil)
          |> Map.put("summary", nil)
      })
      |> Repo.update!()

      Object.invalid_object_cache(object)

      conn = get(conn, "/notice/#{activity.id}")

      html = html_response(conn, 200)
      assert html =~ user.nickname
      assert html =~ "testing a dateless thing!"
    end

    test "renders a cached notice when its remote author cannot be resolved", %{
      conn: conn,
      user: user
    } do
      {:ok, activity} = CommonAPI.post(user, %{status: "cached remote post"})
      object = Object.normalize(activity, fetch: false)

      object
      |> Object.change(%{data: Map.put(object.data, "actor", "not-an-actor-uri")})
      |> Repo.update!()

      Object.invalid_object_cache(object)

      conn = get(conn, "/notice/#{activity.id}")

      assert html_response(conn, 200) =~ "cached remote post"
    end

    test "redirects to json if requested", %{conn: conn, user: user} do
      {:ok, activity} = CommonAPI.post(user, %{status: "testing a thing!"})

      conn =
        conn
        |> put_req_header(
          "accept",
          "Accept: application/activity+json, application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\", text/html"
        )
        |> get("/notice/#{activity.id}")

      assert redirected_to(conn, 302) =~ activity.data["object"]
    end

    test "filters HTML tags", %{conn: conn} do
      user = insert(:user)
      {:ok, activity} = CommonAPI.post(user, %{status: "<script>alert('xss')</script>"})

      conn =
        conn
        |> put_req_header("accept", "text/html")
        |> get("/notice/#{activity.id}")

      html = html_response(conn, 200)
      assert html =~ ~s[&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;]
    end

    test "shows the whole thread", %{conn: conn, user: user} do
      {:ok, activity} = CommonAPI.post(user, %{status: "space: the final frontier"})

      CommonAPI.post(user, %{
        status: "these are the voyages or something",
        in_reply_to_status_id: activity.id
      })

      conn = get(conn, "/notice/#{activity.id}")

      html = html_response(conn, 200)
      assert html =~ "the final frontier"
      assert html =~ "voyages"
    end

    test "redirect by AP object ID", %{conn: conn, user: user} do
      {:ok, %Activity{data: %{"object" => object_url}}} =
        CommonAPI.post(user, %{status: "beam me up"})

      conn = get(conn, URI.parse(object_url).path)

      assert html_response(conn, 302) =~ "redirected"
    end

    test "redirect by activity ID", %{conn: conn, user: user} do
      {:ok, %Activity{data: %{"id" => id}}} =
        CommonAPI.post(user, %{status: "I'm a doctor, not a devops!"})

      conn = get(conn, URI.parse(id).path)

      assert html_response(conn, 302) =~ "redirected"
    end

    test "404 when notice not found", %{conn: conn} do
      conn = get(conn, "/notice/88c9c317")

      assert html_response(conn, 404) =~ "not found"
    end

    test "404 for private status", %{conn: conn, user: user} do
      {:ok, activity} = CommonAPI.post(user, %{status: "don't show me!", visibility: "private"})

      conn = get(conn, "/notice/#{activity.id}")

      assert html_response(conn, 404) =~ "not found"
    end

    test "404 for a private cached remote status on both notice routes", %{conn: conn} do
      user = insert(:user, local: false, nickname: "private@example.com")

      {:ok, activity} =
        CommonAPI.post(user, %{status: "private remote post", visibility: "private"})

      assert conn
             |> get("/notice/#{activity.id}")
             |> html_response(404) =~ "not found"

      assert conn
             |> get("/@#{user.nickname}/posts/#{activity.id}")
             |> html_response(404) =~ "not found"
    end

    test "302 for remote cached status", %{conn: conn, user: user} do
      message = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type" => "Create",
        "actor" => user.ap_id,
        "object" => %{
          "to" => user.follower_address,
          "cc" => "https://www.w3.org/ns/activitystreams#Public",
          "id" => Utils.generate_object_id(),
          "content" => "blah blah blah",
          "type" => "Note",
          "attributedTo" => user.ap_id
        }
      }

      assert {:ok, activity} = Transmogrifier.handle_incoming(message)

      conn = get(conn, "/notice/#{activity.id}")

      assert html_response(conn, 302) =~ "redirected"
    end

    test "does not require authentication on non-federating instances", %{
      conn: conn,
      user: user
    } do
      clear_config([:instance, :federating], false)

      {:ok, activity} = CommonAPI.post(user, %{status: "testing a thing!"})

      conn = get(conn, "/notice/#{activity.id}")

      assert html_response(conn, 200) =~ "testing a thing!"
    end

    test "returns 404 for local public activity with `restrict_unauthenticated/activities/local` setting",
         %{conn: conn, user: user} do
      clear_config([:restrict_unauthenticated, :activities, :local], true)

      {:ok, activity} = CommonAPI.post(user, %{status: "testing a thing!"})

      conn
      |> get("/notice/#{activity.id}")
      |> html_response(404)
    end
  end
end
