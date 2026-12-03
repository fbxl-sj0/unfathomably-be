# Project: Unfathomably private report transport HA qualification
# File: qualification_report_transport_test.exs
# Purpose: Recheck report authority at clustered dispatch and delayed consumption.
# Responsibilities: Native authentication/rendering, stale roles and runtime policy.
# Does not publish production reports or pretend report web-push is supported.

defmodule Pleroma.QualificationReportTransportTest do
  use ExUnit.Case, async: false

  alias Pleroma.Config
  alias Pleroma.Notification
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationNotificationTransport, as: Transport
  alias Pleroma.QualificationStreamObserver, as: Observer
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Streamer

  @moduletag :ha_qualification

  for revocation <- [:none, :staff_role, :runtime_privilege, :inactive] do
    @tag revocation: revocation
    test "native clustered report transport handles #{revocation} before queued consumption", %{
      revocation: revocation
    } do
      Cluster.with_cluster(
        fn cluster ->
          users = Cluster.users(cluster, [:reporter, :staff, :target])

          for side <- [:a, :b],
              do:
                Cluster.call(cluster, side, Config, :put, [
                  [:instance, :admin_privileges],
                  [:reports_manage_reports]
                ])

          {staff, notification, token} = fixture(cluster, users)

          for side <- [:a, :b],
              do: assert(:ok == Cluster.call(cluster, side, Observer, :await, []))

          {:ok, socket} = Cluster.call(cluster, :b, Transport, :start, [token])
          assert :ok == Cluster.call(cluster, :b, Transport, :pause, [socket])
          # Match Notification.stream/1's native socket fanout. Its separate push
          # enqueue requires Oban and is qualified by the full-app policy cohort.
          Cluster.call(cluster, :a, Streamer, :stream, [
            ["user", "user:notification"],
            notification
          ])

          assert wait_until(fn ->
                   Cluster.call(cluster, :b, Transport, :snapshot, [socket]).received >= 1
                 end)

          assert :ok == Cluster.call(cluster, :b, Observer, :await, [])

          case revocation do
            :none ->
              :ok

            :runtime_privilege ->
              Cluster.call(cluster, :b, Config, :put, [[:instance, :admin_privileges], []])

            kind ->
              fields = if kind == :staff_role, do: [is_admin: false], else: [is_active: false]
              # B's authenticated preload/cache deliberately remains stale.
              Cluster.committed(fn ->
                staff |> Ecto.Changeset.change(fields) |> Repo.update!()
              end)
          end

          assert :ok == Cluster.call(cluster, :b, Transport, :resume, [socket])
          result = Cluster.call(cluster, :b, Transport, :snapshot, [socket])
          assert result.consumed >= 1

          if revocation == :none do
            assert [frame] = result.frames
            assert Jason.decode!(frame)["event"] == "notification"
            payload = frame |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
            assert payload["type"] == "pleroma:report"
          else
            assert result.frames == []
          end
        end,
        streamer: true
      )
    end
  end

  defp fixture(cluster, users) do
    Cluster.committed(fn ->
      {:ok, result} =
        Repo.transaction(fn ->
          staff = users.staff |> Ecto.Changeset.change(is_admin: true) |> Repo.update!()

          {:ok, report} =
            CommonAPI.report(users.reporter, %{
              account_id: users.target.id,
              comment: "Private HA report",
              status_ids: []
            })

          Cluster.own_report(cluster, report)

          notification =
            Repo.get_by(Notification, user_id: staff.id, activity_id: report.id) ||
              elem(Notification.persist_notification(report, staff, "pleroma:report"), 1)

          app = Repo.insert!(Pleroma.Factory.build(:oauth_app, scopes: ["read"]))
          Cluster.own_app(cluster, app)

          token =
            Repo.insert!(
              Pleroma.Factory.build(:oauth_token, user: staff, app: app, scopes: ["read"])
            )

          {staff, %{notification | activity: report}, token}
        end)

      result
    end)
  end

  defp wait_until(callback, remaining \\ 200)
  defp wait_until(_callback, 0), do: false

  defp wait_until(callback, remaining) do
    if callback.(),
      do: true,
      else:
        (
          Process.sleep(10)
          wait_until(callback, remaining - 1)
        )
  end
end

# end of qualification_report_transport_test.exs
