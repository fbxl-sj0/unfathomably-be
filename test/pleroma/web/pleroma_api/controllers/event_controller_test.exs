# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: event_controller_test.exs. Covers event workflows and calendar access.
# Does not publish production events or call external registration providers.

defmodule Pleroma.Web.PleromaAPI.EventControllerTest do
  use Pleroma.Web.ConnCase
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.Activity
  alias Pleroma.Activity.Queries
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.EventReminderWorker

  import Pleroma.Factory

  defp set_event_capacity(activity, capacity) do
    event = Object.get_by_ap_id(activity.data["object"])

    event
    |> Ecto.Changeset.change(data: Map.put(event.data, "maximumAttendeeCapacity", capacity))
    |> Repo.update!()
  end

  describe "POST /api/v1/pleroma/events" do
    setup do
      user = insert(:user)
      %{user: user, conn: conn} = oauth_access(["write"], user: user)
      [user: user, conn: conn]
    end

    test "creates an event", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/events", %{
          "name" => "Event name",
          "start_time" => "2023-01-01T01:00:00.000Z",
          "end_time" => "2023-01-01T04:00:00.000Z",
          "join_mode" => "free"
        })

      assert %{
               "pleroma" => %{
                 "event" => %{
                   "name" => "Event name",
                   "join_mode" => "free"
                 }
               }
             } = json_response_and_validate_schema(conn, 200)
    end

    test "creates a group-hosted event with Mobilizon organizer attribution", %{
      conn: conn,
      user: user
    } do
      group = insert(:user, actor_type: "Group", local: true)
      assert {:ok, _membership} = Pleroma.GroupMembership.ensure_owner(group, user)

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/events", %{
          "name" => "Community calendar event",
          "start_time" => "2026-09-01T17:00:00.000Z",
          "join_mode" => "free",
          "group_id" => group.id
        })

      response = json_response_and_validate_schema(conn, 200)
      activity = Pleroma.Activity.get_by_id_with_object(response["id"])

      assert [group.ap_id] ==
               Pleroma.Web.ActivityPub.Addressing.addressed_group_ap_ids(activity.object.data)

      outgoing = Pleroma.Web.ActivityPub.Transmogrifier.prepare_object(activity.object.data)
      assert outgoing["actor"] == user.ap_id
      assert outgoing["attributedTo"] == group.ap_id
      refute Map.has_key?(outgoing, "pleroma_internal")
    end

    test "keeps the group organizer when an event edit omits group_id", %{
      conn: conn,
      user: user
    } do
      group = insert(:user, actor_type: "Group", local: true)
      assert {:ok, _membership} = Pleroma.GroupMembership.ensure_owner(group, user)

      create_conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/events", %{
          "name" => "Community calendar event",
          "start_time" => "2026-09-01T17:00:00.000Z",
          "join_mode" => "free",
          "group_id" => group.id
        })

      response = json_response_and_validate_schema(create_conn, 200)

      create_conn
      |> recycle()
      |> put_req_header("content-type", "application/json")
      |> put("/api/v1/pleroma/events/#{response["id"]}", %{
        "name" => "Revised community calendar event",
        "start_time" => "2026-09-01T18:00:00.000Z",
        "join_mode" => "free"
      })
      |> json_response_and_validate_schema(200)

      activity = Activity.get_by_id_with_object(response["id"])

      assert activity.object.data["name"] == "Revised community calendar event"
      assert group.ap_id in activity.object.data["to"]

      assert [group.ap_id] ==
               Pleroma.Web.ActivityPub.Addressing.addressed_group_ap_ids(activity.object.data)

      outgoing = Pleroma.Web.ActivityPub.Transmogrifier.prepare_object(activity.object.data)
      assert outgoing["attributedTo"] == group.ap_id
    end

    test "does not let an ordinary group member host an event", %{conn: conn, user: user} do
      owner = insert(:user)
      group = insert(:user, actor_type: "Group", local: true)
      assert {:ok, _membership} = Pleroma.GroupMembership.ensure_owner(group, owner)

      assert {:ok, _membership} =
               Pleroma.GroupMembership.sync_directory_member(group, user, "user")

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/events", %{
          "name" => "Unauthorized group event",
          "start_time" => "2026-09-01T17:00:00.000Z",
          "join_mode" => "free",
          "group_id" => group.id
        })

      assert json_response_and_validate_schema(conn, 422) == %{
               "error" => "Only group managers can host an event"
             }
    end

    test "can't create event that ends before its start", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/events", %{
          "name" => "Event name",
          "start_time" => "2023-01-01T04:00:00.000Z",
          "end_time" => "2022-12-31T04:00:00.000Z",
          "join_mode" => "free"
        })

      assert json_response_and_validate_schema(conn, 422) == %{
               "error" => "Event can't end before its start"
             }
    end

    test "assigns location from location id", %{conn: conn} do
      Tesla.Mock.mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/events", %{
          "name" => "Event name",
          "start_time" => "2023-01-01T01:00:00.000Z",
          "end_time" => "2023-01-01T04:00:00.000Z",
          "join_mode" => "free",
          "location_id" => "3726208425"
        })

      assert %{
               "pleroma" => %{
                 "event" => %{
                   "location" => %{
                     "name" => "Benis",
                     "longitude" => 45.7285348,
                     "latitude" => 38.212263,
                     "street" => " ",
                     "locality" => "بخش مرکزی",
                     "region" => "East Azerbaijan Province",
                     "country" => "Iran"
                   }
                 }
               }
             } = json_response_and_validate_schema(conn, 200)
    end
  end

  test "GET /api/v1/pleroma/events/:id/participations" do
    %{conn: conn} = oauth_access(["read"])

    user_one = insert(:user)
    user_two = insert(:user)
    user_three = insert(:user)

    {:ok, activity} =
      CommonAPI.event(user_one, %{
        name: "test event",
        status: "",
        join_mode: "free",
        start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
      })

    CommonAPI.join(user_two, activity.id)
    CommonAPI.join(user_three, activity.id)

    conn =
      conn
      |> get("/api/v1/pleroma/events/#{activity.id}/participations")

    assert response = json_response_and_validate_schema(conn, 200)
    assert length(response) == 3
  end

  describe "GET /api/v1/pleroma/events/:id/participation_requests" do
    setup do
      user = insert(:user)
      %{user: user, conn: conn} = oauth_access(["read"], user: user)
      [user: user, conn: conn]
    end

    test "show participation requests", %{conn: conn, user: user} do
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.event(user, %{
          name: "test event",
          status: "",
          join_mode: "restricted",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      CommonAPI.join(other_user, activity.id, %{
        participation_message: "I'm interested in this event"
      })

      conn =
        conn
        |> get("/api/v1/pleroma/events/#{activity.id}/participation_requests")

      assert [
               %{
                 "participation_message" => "I'm interested in this event"
               }
             ] = response = json_response_and_validate_schema(conn, 200)

      assert length(response) == 1
    end

    test "don't display requests if not an author", %{conn: conn} do
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.event(other_user, %{
          name: "test event",
          status: "",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      conn =
        conn
        |> get("/api/v1/pleroma/events/#{activity.id}/participation_requests")

      assert %{"error" => "Can't get participation requests"} =
               json_response_and_validate_schema(conn, 403)
    end
  end

  describe "POST /api/v1/pleroma/events/:id/join" do
    setup do
      user = insert(:user)
      %{user: user, conn: conn} = oauth_access(["write"], user: user)
      [user: user, conn: conn]
    end

    test "joins an event", %{conn: conn} do
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.event(other_user, %{
          name: "test event",
          status: "",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      conn =
        conn
        |> post("/api/v1/pleroma/events/#{activity.id}/join")

      assert json_response_and_validate_schema(conn, 200)

      assert %{
               data: %{
                 "participation_count" => 2
               }
             } = Object.get_by_ap_id(activity.data["object"])
    end

    test "does not exceed a federated event's attendee capacity", %{conn: conn} do
      [owner, participant] = insert_pair(:user)

      {:ok, activity} =
        CommonAPI.event(owner, %{
          name: "small event",
          status: "",
          join_mode: "free",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      set_event_capacity(activity, 2)
      assert {:ok, _activity} = CommonAPI.join(participant, activity.id)

      conn = post(conn, "/api/v1/pleroma/events/#{activity.id}/join")

      assert json_response_and_validate_schema(conn, :bad_request) == %{
               "error" => "This event is full"
             }
    end

    test "can't join your own event", %{conn: conn, user: user} do
      {:ok, activity} =
        CommonAPI.event(user, %{
          name: "test event",
          status: "",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      conn =
        conn
        |> post("/api/v1/pleroma/events/#{activity.id}/join")

      assert json_response_and_validate_schema(conn, :bad_request) == %{
               "error" => "Can't join your own event"
             }
    end
  end

  describe "POST /api/v1/pleroma/events/:id/leave" do
    setup do
      user = insert(:user)
      %{user: user, conn: conn} = oauth_access(["write"], user: user)
      [user: user, conn: conn]
    end

    test "leaves an event", %{conn: conn, user: user} do
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.event(other_user, %{
          name: "test event",
          status: "",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      CommonAPI.join(user, activity.id)

      conn =
        conn
        |> post("/api/v1/pleroma/events/#{activity.id}/leave")

      assert json_response_and_validate_schema(conn, 200)

      assert %{
               data: %{
                 "participation_count" => 1
               }
             } = Object.get_by_ap_id(activity.data["object"])

      actor_ap_id = user.ap_id
      event_ap_id = activity.data["object"]

      assert %Activity{
               data: %{
                 "actor" => ^actor_ap_id,
                 "object" => ^event_ap_id,
                 "type" => "Leave"
               }
             } =
               Activity
               |> Queries.by_type("Leave")
               |> Repo.one()
    end

    test "can't leave event you are not participating in", %{conn: conn} do
      other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.event(other_user, %{
          name: "test event",
          status: "",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      conn =
        conn
        |> post("/api/v1/pleroma/events/#{activity.id}/leave")

      assert json_response_and_validate_schema(conn, :bad_request) == %{
               "error" => "Not participating in the event"
             }
    end
  end

  describe "POST /api/v1/pleroma/events/:id/participation_requests/:participant_id/authorize" do
    setup do
      user = insert(:user)
      %{user: user, conn: conn} = oauth_access(["write"], user: user)
      [user: user, conn: conn]
    end

    test "accepts a participation request", %{user: user, conn: conn} do
      %{ap_id: ap_id} = other_user = insert(:user)

      {:ok, activity} =
        CommonAPI.event(user, %{
          name: "test event",
          status: "",
          join_mode: "restricted",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      CommonAPI.join(other_user, activity.id)

      conn =
        conn
        |> post(
          "/api/v1/pleroma/events/#{activity.id}/participation_requests/#{other_user.id}/authorize"
        )

      assert json_response_and_validate_schema(conn, 200)

      assert %{
               data: %{
                 "participations" => [^ap_id, _],
                 "participation_count" => 2
               }
             } = Object.get_by_ap_id(activity.data["object"])

      assert %{data: %{"state" => "accept"}} =
               Utils.get_existing_join(other_user.ap_id, activity.data["object"])
    end

    test "does not approve a restricted event after capacity is full", %{
      user: user,
      conn: conn
    } do
      [accepted_user, waiting_user] = insert_pair(:user)

      {:ok, activity} =
        CommonAPI.event(user, %{
          name: "small restricted event",
          status: "",
          join_mode: "restricted",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      set_event_capacity(activity, 2)
      assert {:ok, _request} = CommonAPI.join(accepted_user, activity.id)
      assert {:ok, _request} = CommonAPI.join(waiting_user, activity.id)

      assert {:ok, _participant} =
               CommonAPI.accept_join_request(
                 user,
                 accepted_user,
                 activity.data["object"]
               )

      conn =
        post(
          conn,
          "/api/v1/pleroma/events/#{activity.id}/participation_requests/#{waiting_user.id}/authorize"
        )

      assert json_response_and_validate_schema(conn, :bad_request) == %{
               "error" => "This event is full"
             }
    end

    test "it refuses to accept a request when event is not by the user", %{conn: conn} do
      [second_user, third_user] = insert_pair(:user)

      {:ok, activity} =
        CommonAPI.event(second_user, %{
          name: "test event",
          status: "",
          join_mode: "restricted",
          start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
        })

      CommonAPI.join(third_user, activity.id)

      conn =
        conn
        |> post(
          "/api/v1/pleroma/events/#{activity.id}/participation_requests/#{third_user.id}/authorize"
        )

      assert json_response_and_validate_schema(conn, :forbidden)
    end
  end

  test "POST /api/v1/pleroma/events/:id/participation_requests/:participant_id/reject" do
    [user, other_user] = insert_pair(:user)
    %{user: user, conn: conn} = oauth_access(["write"], user: user)

    {:ok, activity} =
      CommonAPI.event(user, %{
        name: "test event",
        status: "",
        join_mode: "restricted",
        start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
      })

    CommonAPI.join(other_user, activity.id)

    conn =
      conn
      |> post(
        "/api/v1/pleroma/events/#{activity.id}/participation_requests/#{other_user.id}/reject"
      )

    assert json_response_and_validate_schema(conn, 200)

    assert %{data: %{"state" => "reject"}} =
             Utils.get_existing_join(other_user.ap_id, activity.data["object"])
  end

  test "GET /api/v1/pleroma/events/:id/ics" do
    %{conn: conn} = oauth_access(["read"])
    user = insert(:user)

    {:ok, activity} =
      CommonAPI.event(user, %{
        name: "test event",
        status: "",
        join_mode: "free",
        start_time: DateTime.from_iso8601("2023-01-01T01:00:00.000Z") |> elem(1)
      })

    conn =
      conn
      |> get("/api/v1/pleroma/events/#{activity.id}/ics")

    assert conn.status == 200

    calendar = String.replace(conn.resp_body, "\r\n ", "")
    assert calendar =~ "BEGIN:VCALENDAR\r\n"
    assert calendar =~ "DTSTART:20230101T010000Z\r\n"
    assert calendar =~ "ORGANIZER:#{user.ap_id}\r\n"
    assert calendar =~ "SUMMARY:test event\r\n"
    assert calendar =~ "UID:#{activity.object.data["id"]}\r\n"
    assert calendar =~ "URL:#{activity.object.data["id"]}\r\n"
    assert calendar =~ "DTSTAMP:"
    assert calendar =~ "CREATED:"
    assert calendar =~ "END:VCALENDAR\r\n"
  end

  test "federated cancellation survives an edit and reaches the calendar" do
    %{conn: conn} = oauth_access(["read"])
    organizer = insert(:user, local: false)

    event =
      insert(:event,
        user: organizer,
        data: %{
          "id" => organizer.ap_id <> "/events/1",
          "published" => "2026-11-20T10:00:00Z",
          "eventStatus" => "EventScheduled"
        }
      )

    activity = insert(:event_activity, user: organizer, event: event, local: false)
    assert {:ok, %Oban.Job{} = reminder} = EventReminderWorker.schedule_event_reminder(activity)

    cancellation =
      event.data
      |> Map.put("eventStatus", "EventCancelled")
      |> Map.put("updated", "2026-11-21T10:00:00Z")

    {:ok, update, _} = Builder.update(organizer, cancellation)

    assert {:ok, %Activity{}} =
             Transmogrifier.handle_incoming(Map.put(update, "id", event.data["id"] <> "/cancel"))

    edit =
      event.data
      |> Map.delete("eventStatus")
      |> Map.put("name", "Updated event title")
      |> Map.put("updated", "2026-11-22T10:00:00Z")

    {:ok, update, _} = Builder.update(organizer, edit)

    assert {:ok, %Activity{}} =
             Transmogrifier.handle_incoming(Map.put(update, "id", event.data["id"] <> "/edit"))

    response = get(conn, "/api/v1/pleroma/events/#{activity.id}/ics")
    assert response.status == 200
    assert response.resp_body =~ "SUMMARY:Updated event title\r\n"
    assert response.resp_body =~ "STATUS:CANCELLED\r\n"

    assert %{"pleroma" => %{"event" => %{"lifecycle" => "cancelled"}}} =
             conn
             |> get("/api/v1/statuses/#{activity.id}")
             |> json_response_and_validate_schema(:ok)

    assert {:cancel, :event_not_scheduled} =
             EventReminderWorker.perform(Repo.get!(Oban.Job, reminder.id))

    assert {:error, ^activity} = EventReminderWorker.schedule_event_reminder(activity)
  end

  test "private calendar links return not found instead of raising" do
    owner = insert(:user)
    %{conn: conn} = oauth_access(["read"])
    {:ok, activity} = CommonAPI.post(owner, %{status: "private event", visibility: "private"})

    activity.object
    |> Ecto.Changeset.change(data: Map.put(activity.object.data, "type", "Event"))
    |> Repo.update!()

    conn
    |> get("/api/v1/pleroma/events/#{activity.id}/ics")
    |> json_response(:not_found)
  end

  test "ordinary statuses and invalid IDs are not calendar events" do
    %{user: user, conn: conn} = oauth_access(["read"])
    {:ok, activity} = CommonAPI.post(user, %{status: "ordinary post"})

    for id <- [activity.id, "undefined"] do
      conn |> get("/api/v1/pleroma/events/#{id}/ics") |> json_response(:not_found)
    end
  end

  test "legacy cached events with malformed start dates return a client error" do
    %{user: user, conn: conn} = oauth_access(["read"])

    {:ok, activity} =
      CommonAPI.event(user, %{
        name: "legacy cached event",
        status: "",
        start_time: ~U[2026-10-04 12:00:00Z]
      })

    activity.object
    |> Ecto.Changeset.change(data: Map.put(activity.object.data, "startTime", "tomorrow"))
    |> Repo.update!()

    assert conn
           |> get("/api/v1/pleroma/events/#{activity.id}/ics")
           |> json_response(:unprocessable_entity) == %{
             "error" => "Event has no valid start time"
           }
  end
end

# end of event_controller_test.exs
