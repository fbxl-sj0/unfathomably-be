# Project: Unfathomably BE
# File: notification_controller_test.exs
# Purpose: Exercise the read acknowledgement endpoint and its input contract.
# Stream delivery is verified separately in the notification domain tests.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.PleromaAPI.NotificationControllerTest do
  use Pleroma.Web.ConnCase, async: true

  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  describe "POST /api/v1/pleroma/notifications/read" do
    setup do: oauth_access(["write:notifications"])

    test "it marks a single notification as read", %{user: user1, conn: conn} do
      user2 = insert(:user)
      {:ok, activity1} = CommonAPI.post(user2, %{status: "hi @#{user1.nickname}"})
      {:ok, activity2} = CommonAPI.post(user2, %{status: "hi @#{user1.nickname}"})
      {:ok, [notification1]} = Notification.create_notifications(activity1)
      {:ok, [notification2]} = Notification.create_notifications(activity2)

      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/notifications/read", %{id: notification1.id})
        |> json_response_and_validate_schema(:ok)

      assert response == "ok"
      assert Repo.get(Notification, notification1.id).seen
      refute Repo.get(Notification, notification2.id).seen
    end

    test "it marks multiple notifications as read", %{user: user1, conn: conn} do
      user2 = insert(:user)
      {:ok, _activity1} = CommonAPI.post(user2, %{status: "hi @#{user1.nickname}"})
      {:ok, _activity2} = CommonAPI.post(user2, %{status: "hi @#{user1.nickname}"})
      {:ok, _activity3} = CommonAPI.post(user2, %{status: "HIE @#{user1.nickname}"})
      Pleroma.Tests.ObanHelpers.perform_all()

      [notification3, notification2, notification1] = Notification.for_user(user1, %{limit: 3})

      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/notifications/read", %{max_id: to_string(notification2.id)})
        |> json_response_and_validate_schema(:ok)

      assert response == "ok"
      assert Repo.get(Notification, notification1.id).seen
      assert Repo.get(Notification, notification2.id).seen
      refute Repo.get(Notification, notification3.id).seen
    end

    test "rejects competing read modes and invalid cursor bounds", %{user: user, conn: conn} do
      sender = insert(:user)
      {:ok, _activity} = CommonAPI.post(sender, %{status: "hi @#{user.nickname}"})
      Pleroma.Tests.ObanHelpers.perform_all()
      [notification] = Notification.for_user(user)

      for params <- [
            %{id: notification.id, max_id: notification.id},
            %{id: -1},
            %{max_id: 9_223_372_036_854_775_808}
          ] do
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/notifications/read", params)
        |> json_response_and_validate_schema(:bad_request)

        refute Repo.get!(Notification, notification.id).seen
      end
    end

    test "it returns error when notification not found", %{conn: conn} do
      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/pleroma/notifications/read", %{
          id: 22_222_222_222_222
        })
        |> json_response_and_validate_schema(:bad_request)

      assert response == %{"error" => "Cannot get notification"}
    end

    test "it rejects grouped notification keys as client errors instead of raising", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(
          "/api/v1/pleroma/notifications/read",
          Jason.encode!(%{"max_id" => "follow-1-100"})
        )

      assert conn.status in 400..499
      assert %{"error" => _} = json_response(conn, conn.status)
    end
  end
end

# end of notification_controller_test.exs
