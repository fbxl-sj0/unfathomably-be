# Unfathomably BE
#
# File: receiver_worker_private_address_test.exs
#
# Purpose:
#   Verify that SSRF policy rejections are terminal incoming federation
#   outcomes rather than retryable transport failures.
#
# This file intentionally does not weaken or bypass private-address checks.

defmodule Pleroma.Workers.ReceiverWorkerPrivateAddressTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Oban.Job
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.ReceiverWorker

  test "cancels private-network address failures immediately" do
    clear_config([:instance, :federating], true)

    job = %Job{args: %{"op" => "incoming_ap_doc", "params" => %{}}}

    with_mock Federator,
      perform: fn :incoming_ap_doc, %{} -> {:error, :private_network_address} end do
      assert ReceiverWorker.perform(job) ==
               {:cancel, :private_network_address}
    end
  end
end

# end of receiver_worker_private_address_test.exs
