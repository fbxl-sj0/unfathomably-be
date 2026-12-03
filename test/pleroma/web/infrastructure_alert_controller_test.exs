# Unfathomably BE
# ----------------
#
# File: infrastructure_alert_controller_test.exs
#
# Purpose:
#   Verify that private proxy transitions cannot be submitted by public or
#   unauthenticated callers.
#
# Responsibilities:
#   - prove source-address and bearer-token checks are both required
#   - prove a valid MASTER transition queues a classified alert
#
# This file intentionally does NOT manipulate Keepalived or a public VIP.

defmodule Pleroma.Web.InfrastructureAlertControllerTest do
  use Pleroma.Web.ConnCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.AdminAlertNotifier
  alias Pleroma.Workers.AdminAlertWorker

  @token "0123456789abcdef0123456789abcdef"

  setup do
    clear_config([AdminAlertNotifier],
      enabled: true,
      cooldown_seconds: 86_400,
      retry_interval: :timer.minutes(5),
      notify_recovery: true,
      infrastructure_token: @token,
      infrastructure_sources: ["192.168.250.57"],
      infrastructure_nodes: ["caddy-a", "caddy-b", "caddy-c"]
    )

    start_supervised!(AdminAlertNotifier)
    :ok
  end

  test "accepts a classified transition from an authenticated proxy", %{conn: conn} do
    conn =
      conn
      |> Map.put(:remote_ip, {192, 168, 250, 57})
      |> put_req_header("authorization", "Bearer " <> @token)
      |> post("/internal/ha-alert", %{
        event: "proxy_state",
        node: "caddy-b",
        state: "MASTER",
        planned: false
      })

    assert %{"accepted" => true} = json_response(conn, 202)

    assert_enqueued(
      worker: AdminAlertWorker,
      args: %{
        "alert_key" => "public_proxy_owner_changed",
        "node_id" => "proxy-cluster",
        "state" => "active"
      }
    )
  end

  test "hides the endpoint from an untrusted source", %{conn: conn} do
    conn =
      conn
      |> Map.put(:remote_ip, {203, 0, 113, 8})
      |> put_req_header("authorization", "Bearer " <> @token)
      |> post("/internal/ha-alert", %{
        event: "proxy_state",
        node: "caddy-b",
        state: "MASTER",
        planned: false
      })

    assert response(conn, 404) == ""

    refute_enqueued(
      worker: AdminAlertWorker,
      args: %{"alert_key" => "public_proxy_owner_changed"}
    )
  end

  test "accepts a spare fault reported by the current proxy owner", %{conn: conn} do
    conn =
      conn
      |> Map.put(:remote_ip, {192, 168, 250, 57})
      |> put_req_header("authorization", "Bearer " <> @token)
      |> post("/internal/ha-alert", %{
        event: "proxy_state",
        node: "caddy-c",
        state: "FAULT",
        planned: false
      })

    assert %{"accepted" => true} = json_response(conn, 202)

    assert_enqueued(
      worker: AdminAlertWorker,
      args: %{
        "alert_key" => "public_proxy_fault",
        "node_id" => "proxy-cluster",
        "state" => "active"
      }
    )
  end
end

# end of infrastructure_alert_controller_test.exs
