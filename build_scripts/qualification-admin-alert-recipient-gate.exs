# Unfathomably administrator alert qualification
# File: qualification-admin-alert-recipient-gate.exs
# Purpose: Exercise the actual worker's recipient gate without application services.
# Responsibilities: prove ineligible recipients cause no service-account writes.
# This isolated runner does not qualify database delivery or run with mix test.

ExUnit.start(autorun: false)

# This replaces User and the endpoint URL boundary inside an offline VM.
# The real worker and Oban.Job are loaded from the supplied source/build cache.
defmodule Pleroma.Web.Endpoint do
  def url, do: "http://qualification.invalid"
end

defmodule Pleroma.User do
  defstruct [:id, :local, :is_active, :is_admin]
  @type t :: %__MODULE__{}

  def all_superusers, do: Process.get(:recipient_fixture, [])

  def get_or_create_service_actor_by_ap_id(uri, nickname) do
    send(self(), {:service_actor_attempt, uri, nickname})
    nil
  end
end

Code.require_file(System.fetch_env!("ADMIN_ALERT_WORKER_SOURCE"))

defmodule AdminAlertRecipientGateQualification do
  use ExUnit.Case, async: false

  alias Pleroma.User
  alias Pleroma.Workers.AdminAlertWorker

  defp alert_job do
    %Oban.Job{
      id: 123,
      args: %{
        "alert_key" => "disk_almost_full",
        "fingerprint" => "disk_almost_full",
        "node_id" => "qualification@localhost",
        "state" => "active"
      }
    }
  end

  for {label, recipients} <- [
        {"no users", []},
        {"remote administrator", [%{id: "remote", local: false, is_active: true, is_admin: true}]},
        {"inactive administrator", [%{id: "inactive", local: true, is_active: false, is_admin: true}]},
        {"local moderator", [%{id: "moderator", local: true, is_active: true, is_admin: false}]}
      ] do
    @recipients recipients
    test "does not provision a sender for #{label}" do
      Process.put(:recipient_fixture, Enum.map(@recipients, &struct!(User, &1)))
      assert {:cancel, :no_active_local_administrators} = AdminAlertWorker.perform(alert_job())
      refute_received {:service_actor_attempt, _, _}
    end
  end

  test "eligible administrator still requires a sender" do
    Process.put(:recipient_fixture, [%User{id: "admin", local: true, is_active: true, is_admin: true}])
    assert {:error, :alert_actor_unavailable} = AdminAlertWorker.perform(alert_job())
    assert_received {:service_actor_attempt, _, "internal.admin_alerts"}
    refute_received {:service_actor_attempt, _, _}
  end

  test "unclassified jobs do not provision a sender" do
    assert {:cancel, :invalid_alert} = AdminAlertWorker.perform(%Oban.Job{args: %{}})
    refute_received {:service_actor_attempt, _, _}
  end
end

result = ExUnit.run()
IO.puts("ADMIN_ALERT_GATE_TEST_RESULT total=#{result.total} failures=#{result.failures}")
if result.failures > 0, do: System.halt(1)

# end of qualification-admin-alert-recipient-gate.exs
