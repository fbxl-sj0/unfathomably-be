# Project: Unfathomably notification qualification
# File: report_websocket_test.exs
# Purpose: Verify report privacy over an authenticated, physical WebSocket.
# Responsibilities: Native wire delivery and stale-session privilege checks.
# Does not create production reports or replace cross-node qualification.

defmodule Pleroma.Integration.ReportWebsocketTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Integration.WebsocketClient
  alias Pleroma.Notification
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Streamer

  @moduletag :needs_streamer
  @moduletag :capture_log

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :admin_privileges], [:reports_manage_reports])
    clear_config([:instance, :moderator_privileges], [])
    clear_config([:instance, :skip_thread_containment], true)
    :ok
  end

  for revocation <- [:none, :staff_role, :runtime_privilege, :inactive] do
    test "report wire delivery after #{revocation}" do
      staff = insert(:user, is_admin: true)
      reporter = insert(:user)
      target = insert(:user)

      {:ok, report} =
        CommonAPI.report(reporter, %{
          account_id: target.id,
          comment: "Private report wire qualification",
          status_ids: []
        })

      notification =
        Repo.get_by(Notification, activity_id: report.id, user_id: staff.id) ||
          elem(Notification.persist_notification(report, staff, "pleroma:report"), 1)

      notification = %{notification | activity: report}

      # Finish creation fanout before connecting, so the test observes only
      # the explicit delivery below rather than a race with report creation.
      Streamer.wait_for_test_streams(self())
      User.get_cached_by_id(staff.id)
      token = insert(:oauth_token, user: staff, scopes: ["read:notifications"])

      uri =
        Pleroma.Web.Endpoint.url()
        |> URI.parse()
        |> Map.put(:scheme, "ws")
        |> Map.put(:path, "/api/v1/streaming")
        |> Map.put(
          :query,
          URI.encode_query(%{
            "stream" => "user:notification",
            "access_token" => token.token
          })
        )
        |> URI.to_string()

      {:ok, socket} = WebsocketClient.start_link(self(), uri)
      on_exit(fn -> if Process.alive?(socket), do: WebsocketClient.close(socket) end)

      case unquote(revocation) do
        :none -> :ok
        :runtime_privilege -> Pleroma.Config.put([:instance, :admin_privileges], [])
        :staff_role -> staff |> Ecto.Changeset.change(is_admin: false) |> Repo.update!()
        :inactive -> staff |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
      end

      Streamer.stream(["user", "user:notification"], notification)
      Streamer.wait_for_test_streams(self())

      # The native worker barrier completes dispatch before this marker is
      # enqueued. The same server socket writes both frames in mailbox order,
      # providing a positive wire boundary instead of a timed negative sleep.
      marker = Jason.encode!(%{"qualification" => "report-wire-boundary"})
      topic = "user:notification:#{staff.id}"
      entries = Registry.lookup(Pleroma.Web.StreamerRegistry, topic)
      assert length(entries) == 1
      Enum.each(entries, fn {pid, _} -> send(pid, {:text, marker}) end)

      frames = receive_until_marker(marker, [])

      if unquote(revocation) == :none do
        assert [frame] = frames
        assert %{"event" => "notification", "payload" => payload} = Jason.decode!(frame)
        assert %{"type" => "pleroma:report"} = Jason.decode!(payload)
      else
        assert frames == []
      end
    end
  end

  defp receive_until_marker(marker, frames) do
    receive do
      {:text, ^marker} -> Enum.reverse(frames)
      {:text, frame} -> receive_until_marker(marker, [frame | frames])
    after
      2_000 -> flunk("native WebSocket did not deliver its dispatch boundary")
    end
  end
end

# end of report_websocket_test.exs
