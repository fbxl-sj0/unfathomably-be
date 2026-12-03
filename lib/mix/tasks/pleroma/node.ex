# Unfathomably node traffic management task
#
# This task controls only the local node's drain marker. A live clustered
# rollout should instead use unfathomably-ha-queue-control.py against the
# running node so its peer learns about the planned drain before shutdown.
# Neither path changes shared ConfigDB state or stops the application service.

defmodule Mix.Tasks.Pleroma.Node do
  @moduledoc """
  Controls the host-local load-balancer drain marker.

      mix pleroma.node status
      mix pleroma.node drain
      mix pleroma.node undrain
  """

  use Mix.Task

  import Mix.Pleroma

  alias Pleroma.HighAvailability

  @shortdoc "Controls local load-balancer readiness"

  def run(["status"]) do
    load_pleroma()
    shell_info(Jason.encode!(HighAvailability.readiness(), pretty: true))
  end

  def run(["drain"]) do
    load_pleroma()
    change_state(:drain, "Node is drained and /readyz will return 503.")
  end

  def run(["undrain"]) do
    load_pleroma()
    change_state(:undrain, "Node is eligible for traffic when its other readiness checks pass.")
  end

  def run(_arguments) do
    Mix.raise("Usage: mix pleroma.node status|drain|undrain")
  end

  defp change_state(operation, success_message) do
    case apply(HighAvailability, operation, []) do
      :ok -> shell_info(success_message)
      {:error, reason} -> Mix.raise("Unable to change node readiness: #{inspect(reason)}")
    end
  end
end

# end of lib/mix/tasks/pleroma/node.ex
