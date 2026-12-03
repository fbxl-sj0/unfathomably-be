# Project: Unfathomably marker API
# File: marker_atomic_test.exs
# Purpose: Exercise nested cursors and atomic notification acknowledgement.
# Responsibilities: Real request casting, database state and malformed cursors.
# This file does not create production data or model browser layout.
defmodule Pleroma.Web.MastodonAPI.MarkerAtomicTest do
  use Pleroma.Web.ConnCase, async: true

  import Pleroma.Factory

  alias Pleroma.Marker
  alias Pleroma.Notification
  alias Pleroma.Repo

  test "both nested key forms acknowledge only the owner's bounded notifications" do
    user = insert(:user)
    first = insert(:notification, user: user, activity: insert(:note_activity))
    later = insert(:notification, user: user, activity: insert(:note_activity))
    other = insert(:notification, activity: insert(:note_activity))

    for attrs <- [
          %{"notifications" => %{"last_read_id" => to_string(first.id)}},
          %{notifications: %{last_read_id: to_string(first.id)}}
        ] do
      assert {:ok, %{"notifications" => marker}} =
               Marker.upsert(user, attrs, mark_notifications_read: true)

      assert marker.last_read_id == to_string(first.id)
      assert Repo.get!(Notification, first.id).seen
      refute Repo.get!(Notification, later.id).seen
      refute Repo.get!(Notification, other.id).seen
    end
  end

  test "invalid home cursor cannot partially acknowledge valid notifications" do
    user = insert(:user)
    notification = insert(:notification, user: user, activity: insert(:note_activity))

    assert {:error, "home", %Ecto.Changeset{}, _} =
             Marker.upsert(
               user,
               %{
                 "home" => %{"last_read_id" => ""},
                 "notifications" => %{"last_read_id" => to_string(notification.id)}
               },
               mark_notifications_read: true
             )

    refute Repo.get!(Notification, notification.id).seen
    assert Marker.get_markers(user, ["home", "notifications"]) == []
  end

  test "direct marker saves retain their non-acknowledging semantics" do
    user = insert(:user)
    notification = insert(:notification, user: user, activity: insert(:note_activity))

    assert {:ok, _} =
             Marker.upsert(user, %{notifications: %{last_read_id: to_string(notification.id)}})

    refute Repo.get!(Notification, notification.id).seen
  end

  test "home cursor round trips and does not claim notification unread counts" do
    user = insert(:user)
    insert(:notification, user: user, activity: insert(:note_activity))

    assert {:ok, %{"home" => marker}} =
             Marker.upsert(user, %{home: %{last_read_id: "B9homeCursor"}})

    assert marker.last_read_id == "B9homeCursor"
    assert [%Marker{unread_count: 0}] = Marker.get_markers(user, ["home"])
  end

  test "null timeline containers mean no update" do
    assert {:ok, %{}} = Marker.upsert(insert(:user), %{notifications: nil, home: nil})
  end

  test "mixed nested key representations do not reach Ecto as mixed-key maps" do
    user = insert(:user)

    assert {:ok, %{"notifications" => marker}} =
             Marker.upsert(user, %{
               "notifications" => %{:ignored => true, "last_read_id" => "34"}
             })

    assert marker.last_read_id == "34"
  end

  test "invalid notification cursors return client errors without side effects", %{conn: conn} do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["write:statuses"])
    notification = insert(:notification, user: user, activity: insert(:note_activity))

    for cursor <- ["mention:grouped", "-1", "9223372036854775808"] do
      response =
        conn
        |> assign(:user, user)
        |> assign(:token, token)
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/markers", %{notifications: %{last_read_id: cursor}})
        |> json_response_and_validate_schema(422)

      assert response["error"] =~ "valid notification ID"
      refute Repo.get!(Notification, notification.id).seen
    end
  end
end

# end of marker_atomic_test.exs
