# Unfathomably BE
# ----------------
#
# File: workers/admin_alert_worker_test.exs
#
# Purpose:
#   Verify durable rate limiting and administrator-only delivery for critical
#   instance alerts.
#
# Responsibilities:
#   - prove repeated alert insertion reuses one Oban job
#   - prove alert chats reach active local administrators only
#
# This file intentionally does NOT set real OTP alarms or exercise production
# host-health thresholds.

defmodule Pleroma.Workers.AdminAlertWorkerTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.AdminAlertWorker

  setup do
    clear_config([Pleroma.AdminAlertNotifier, :cooldown_seconds], 86_400)
  end

  test "deduplicates the same node and alarm state after completion" do
    args = alert_args()

    assert {:ok, %Oban.Job{id: job_id} = job} = AdminAlertWorker.enqueue(args)

    assert {:ok, _job} =
             job
             |> Ecto.Changeset.change(state: "completed", completed_at: DateTime.utc_now())
             |> Repo.update()

    assert {:ok, %Oban.Job{id: ^job_id, conflict?: true}} = AdminAlertWorker.enqueue(args)
  end

  test "delivers only to active local administrators" do
    admin = insert(:user, is_admin: true)
    moderator = insert(:user, is_moderator: true)
    _inactive_admin = insert(:user, is_admin: true, is_active: false)
    _remote_admin = insert(:user, is_admin: true, local: false)

    assert :ok =
             AdminAlertWorker.perform(%Oban.Job{
               id: 12_345,
               args: alert_args()
             })

    assert [%Notification{type: "pleroma:chat_mention"}] = Notification.for_user(admin)
    assert [] = Notification.for_user(moderator)
  end

  test "rejects unclassified alert jobs" do
    assert {:cancel, :invalid_alert} =
             AdminAlertWorker.perform(%Oban.Job{
               args: %{
                 "alert_key" => "arbitrary_log_line",
                 "fingerprint" => "arbitrary_log_line",
                 "node_id" => "test@localhost",
                 "state" => "active"
               }
             })
  end

  test "does not create a service actor when no local administrator can receive an alert" do
    insert(:user, is_moderator: true)
    insert(:user, is_admin: true, is_active: false)
    insert(:user, is_admin: true, local: false)

    refute Repo.get_by(User, nickname: "internal.admin_alerts")

    assert {:cancel, :no_active_local_administrators} =
             AdminAlertWorker.perform(%Oban.Job{id: 12_346, args: alert_args()})

    refute Repo.get_by(User, nickname: "internal.admin_alerts")
  end

  defp alert_args do
    %{
      "alert_key" => "system_memory_available_low",
      "fingerprint" => "system_memory_available_low",
      "node_id" => "test@localhost",
      "state" => "active",
      "occurred_at" => "2026-09-22T12:00:00Z",
      "details" => %{
        "available_bytes" => 1_073_741_824,
        "total_bytes" => 17_179_869_184,
        "available_ratio" => 0.0625,
        "alarm_threshold" => 0.10,
        "clear_threshold" => 0.15
      }
    }
  end
end

# end of workers/admin_alert_worker_test.exs
