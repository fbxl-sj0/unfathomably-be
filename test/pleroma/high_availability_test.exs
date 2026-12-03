# Unfathomably high-availability readiness tests
#
# These tests prove the load-balancer contract, local draining, database write
# authority, and rejection of unsafe local-only media in HA mode.

defmodule Pleroma.HighAvailabilityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HighAvailability
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local

  setup do
    root = Path.join(System.tmp_dir!(), "unfathomably-ha-#{System.unique_integer([:positive])}")
    uploads = Path.join(root, "uploads")
    drain_file = Path.join(root, "node.draining")
    File.mkdir_p!(uploads)

    clear_config([Upload, :uploader], Local)
    clear_config([Local, :uploads], uploads)

    clear_config([HighAvailability],
      enabled: false,
      node_id: "test-node",
      drain_file: drain_file,
      expected_nodes: 1,
      readiness_timeout: 2_000,
      media_storage: :single_node
    )

    on_exit(fn -> File.rm_rf(root) end)

    %{drain_file: drain_file}
  end

  test "a writable single-node installation is ready" do
    report = HighAvailability.readiness()

    assert report.ready
    assert report.status == "ready"
    assert report.checks.database.status == "ok"
    assert report.checks.media.status == "ok"
  end

  test "draining is idempotent and removes the node from readiness", %{drain_file: drain_file} do
    assert :ok = HighAvailability.drain()
    assert :ok = HighAvailability.drain()
    assert File.exists?(drain_file)
    refute HighAvailability.readiness().ready

    assert :ok = HighAvailability.undrain()
    assert :ok = HighAvailability.undrain()
    refute File.exists?(drain_file)
    assert HighAvailability.readiness().ready
  end

  test "HA mode rejects local-only media" do
    clear_config([HighAvailability, :enabled], true)
    clear_config([HighAvailability, :media_storage], :single_node)

    report = HighAvailability.readiness()

    refute report.ready
    assert report.checks.media.reason == "local_media_not_redundant"
  end
end

# end of test/pleroma/high_availability_test.exs
