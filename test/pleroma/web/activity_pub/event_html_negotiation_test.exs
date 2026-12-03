# Project: Unfathomably event representation negotiation
# File: event_html_negotiation_test.exs
# Purpose: Keep browser event links usable without changing ActivityPub JSON.
# Responsibilities: Native event redirects, wire content types, missing objects.
# This file does not publish events or test production browser sessions.

defmodule Pleroma.Web.ActivityPub.EventHTMLNegotiationTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Endpoint

  import Pleroma.Factory

  setup do
    clear_config([:instance, :static_fe], false)
    clear_config([:activitypub, :authorized_fetch_mode], false)
    clear_config([:instance, :federating], true)
    clear_config([:frontends, :primary], %{"name" => "unfathomably-fe", "ref" => "test"})
    user = insert(:user)

    {:ok, activity} =
      CommonAPI.event(user, %{
        name: "Negotiated event",
        status: "An event is not an ordinary profile post",
        visibility: "public",
        start_time: ~U[2030-01-01 12:00:00Z]
      })

    object = Object.normalize(activity, fetch: false)
    %{user: user, activity: activity, path: URI.parse(object.data["id"]).path}
  end

  test "ActivityPub clients receive the Event JSON", %{conn: conn, path: path} do
    conn = conn |> put_req_header("accept", "application/activity+json") |> get(path)
    assert %{"type" => "Event", "name" => "Negotiated event"} = json_response(conn, 200)

    assert Enum.any?(
             get_resp_header(conn, "content-type"),
             &String.starts_with?(&1, "application/activity+json")
           )
  end

  test "human event links redirect to the native event page", context do
    conn = context.conn |> put_req_header("accept", "text/html") |> get(context.path)
    target = conn |> redirected_to() |> URI.parse()
    assert target.path == "/@#{context.user.nickname}/events/#{context.activity.id}"
    assert is_nil(target.host) or target.host == URI.parse(Endpoint.url()).host
  end

  test "a missing human-readable object is a not-found response", %{conn: conn} do
    conn =
      conn |> put_req_header("accept", "text/html") |> get("/objects/#{Ecto.UUID.generate()}")

    assert conn.status == 404
  end

  test "other frontends retain the legacy notice route", context do
    clear_config([:frontends, :primary], %{"name" => "pleroma-fe", "ref" => "test"})
    conn = context.conn |> put_req_header("accept", "text/html") |> get(context.path)
    assert redirected_to(conn) == "/notice/#{context.activity.id}"
  end

  test "private events are not exposed through browser redirects", %{conn: conn, user: user} do
    {:ok, activity} =
      CommonAPI.event(user, %{
        name: "Private event",
        status: "Not visible anonymously",
        visibility: "private",
        start_time: ~U[2030-01-01 12:00:00Z]
      })

    path =
      activity
      |> Object.normalize(fetch: false)
      |> Map.fetch!(:data)
      |> Map.fetch!("id")
      |> URI.parse()
      |> Map.fetch!(:path)

    conn = conn |> put_req_header("accept", "text/html") |> get(path)
    assert conn.status == 404
    assert get_resp_header(conn, "location") == []
  end

  test "disabled federation still blocks the ActivityPub representation", %{
    conn: conn,
    path: path
  } do
    clear_config([:instance, :federating], false)
    conn = conn |> put_req_header("accept", "application/activity+json") |> get(path)
    assert conn.status == 404
  end
end

# end of event_html_negotiation_test.exs
