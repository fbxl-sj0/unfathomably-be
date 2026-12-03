# Project: Unfathomably marker stream commits
# File: marker_stream_commit_test.exs
# Purpose: Keep read acknowledgements tied to committed database state.
# Responsibilities: Real rollback/nesting and observable stream boundaries.
# This file does not mock repository transactions or publish federated data.
defmodule Pleroma.MarkerStreamCommitTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Marker
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Web.Streamer

  test "an outer rollback emits no read marker and restores notification state" do
    user = insert(:user)
    notification = insert(:notification, user: user, activity: insert(:note_activity))
    parent = self()

    with_mock Streamer, [:passthrough],
      stream: fn topics, marker ->
        send(parent, {:marker_stream, topics, marker})
        :ok
      end do
      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _} =
                          Marker.upsert(
                            user,
                            %{notifications: %{last_read_id: to_string(notification.id)}},
                            mark_notifications_read: true
                          )

                 assert Repo.get!(Notification, notification.id).seen
                 refute_received {:marker_stream, _, _}
                 Repo.rollback(:fixture_rollback)
               end)

      refute_received {:marker_stream, _, _}
    end

    refute Repo.get!(Notification, notification.id).seen
    assert Marker.get_markers(user, ["notifications"]) == []
  end

  test "multiple nested saves publish only the final committed marker" do
    user = insert(:user)
    first = insert(:notification, user: user, activity: insert(:note_activity))
    last = insert(:notification, user: user, activity: insert(:note_activity))
    parent = self()

    with_mock Streamer, [:passthrough],
      stream: fn topics, marker ->
        send(parent, {:marker_stream, topics, marker})
        :ok
      end do
      assert {:ok, :done} =
               Repo.transaction(fn ->
                 for notification <- [first, last] do
                   assert {:ok, _} =
                            Marker.upsert(
                              user,
                              %{notifications: %{last_read_id: to_string(notification.id)}},
                              mark_notifications_read: true
                            )
                 end

                 refute_received {:marker_stream, _, _}
                 :done
               end)

      assert_received {:marker_stream, ["user", "user:notification"], marker}
      assert marker.last_read_id == to_string(last.id)
      refute_received {:marker_stream, _, _}
    end
  end

  test "different owners do not coalesce each other's read markers" do
    users = [insert(:user), insert(:user)]
    parent = self()

    with_mock Streamer, [:passthrough],
      stream: fn _topics, marker ->
        send(parent, {:marker_owner, marker.user_id})
        :ok
      end do
      Repo.transaction(fn ->
        for user <- users do
          assert {:ok, _} =
                   Marker.upsert(user, %{notifications: %{last_read_id: "0"}},
                     mark_notifications_read: true
                   )
        end

        refute_received {:marker_owner, _}
      end)

      for user <- users do
        id = user.id
        assert_received {:marker_owner, ^id}
      end
    end
  end
end

# end of marker_stream_commit_test.exs
