# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably timeline markers
# File: marker_test.exs
# Purpose: Verify stored cursors and read-marker updates.
# Responsibilities: Exercise client and automatic writes against the database.
# Does not fetch timelines or open streaming connections.

defmodule Pleroma.MarkerTest do
  use Pleroma.DataCase, async: true
  alias Pleroma.Marker
  alias Pleroma.Repo

  import Pleroma.Factory

  describe "multi_set_unread_count/3" do
    test "returns multi" do
      user = insert(:user)

      assert %Ecto.Multi{
               operations: [marker: {:run, _}, counters: {:run, _}]
             } =
               Marker.multi_set_last_read_id(
                 Ecto.Multi.new(),
                 user,
                 "notifications"
               )
    end

    test "return empty multi" do
      user = insert(:user)
      multi = Ecto.Multi.new()
      assert Marker.multi_set_last_read_id(multi, user, "home") == multi
    end
  end

  describe "get_markers/2" do
    test "returns user markers" do
      user = insert(:user)
      marker = insert(:marker, user: user)
      insert(:notification, user: user, activity: insert(:note_activity))
      insert(:notification, user: user, activity: insert(:note_activity))
      insert(:marker, timeline: "home", user: user)

      %Marker{} = marker = refresh_record(marker)

      assert Marker.get_markers(
               user,
               ["notifications"]
             ) == [%Marker{marker | unread_count: 2}]
    end
  end

  describe "upsert/2" do
    test "older client and automatic writes cannot rewind a notification marker" do
      user = insert(:user)
      insert(:marker, user: user, timeline: "notifications", last_read_id: "100")

      assert {:ok, %{"notifications" => %Marker{last_read_id: "100"}}} =
               Marker.upsert(user, %{"notifications" => %{"last_read_id" => "9"}})

      assert {:ok, %{marker: %Marker{last_read_id: "100"}}} =
               Ecto.Multi.new()
               |> Marker.multi_set_last_read_id(user, "notifications")
               |> Repo.transaction()
    end

    test "creates a marker" do
      user = insert(:user)

      {:ok, %{"notifications" => %Marker{} = marker}} =
        Marker.upsert(
          user,
          %{"notifications" => %{"last_read_id" => "34"}}
        )

      assert marker.timeline == "notifications"
      assert marker.last_read_id == "34"
      assert marker.lock_version == 0
    end

    test "updates exist marker" do
      user = insert(:user)
      marker = insert(:marker, user: user, last_read_id: "8909")

      {:ok, %{"notifications" => %Marker{}}} =
        Marker.upsert(
          user,
          %{"notifications" => %{"last_read_id" => "9909"}}
        )

      marker = refresh_record(marker)
      assert marker.timeline == "notifications"
      assert marker.last_read_id == "9909"
      assert marker.lock_version == 0
    end
  end
end

# end of marker_test.exs
