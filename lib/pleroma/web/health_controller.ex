# Unfathomably load-balancer health controller
#
# This controller exposes minimal liveness and readiness contracts. It does not
# expose secrets, database errors, configured peer names, or host file paths.

defmodule Pleroma.Web.HealthController do
  use Pleroma.Web, :controller

  alias Pleroma.HighAvailability

  def liveness(conn, _params) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> json(HighAvailability.liveness())
  end

  def readiness(conn, _params) do
    report = HighAvailability.readiness()

    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_status(if(report.ready, do: :ok, else: :service_unavailable))
    |> json(report)
  end
end

# end of lib/pleroma/web/health_controller.ex
