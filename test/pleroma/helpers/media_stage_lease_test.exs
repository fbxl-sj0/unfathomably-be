# Unfathomably: media_stage_lease_test.exs
# Exercise recovery after worker death and conservative filesystem boundaries.
# Does not scan real media, kill an OS process or exercise production cron.

defmodule Pleroma.Helpers.MediaStageLeaseTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Mock

  alias Pleroma.Helpers.MediaStageLease

  setup do
    directory = Path.join(System.tmp_dir!(), "uf-stage-test-#{Ecto.UUID.generate()}")
    File.mkdir!(directory)
    original = Path.join(directory, "original")
    File.write!(original, "original bytes")
    on_exit(fn -> File.rm_rf!(directory) end)

    %{directory: directory, original: original, registry: Path.join(directory, "registry")}
  end

  defp reserve(context),
    do: MediaStageLease.reserve(context.original, registry: context.registry)

  defp cleanup(context, offset \\ 7_200),
    do:
      MediaStageLease.cleanup(
        registry: context.registry,
        now: System.system_time(:second) + offset
      )

  defp dead_worker(context) do
    parent = self()

    {worker, monitor} =
      spawn_monitor(fn ->
        {:ok, lease} = reserve(context)
        File.write!(lease.stage, "orphan candidate")
        send(parent, {:lease, lease})
      end)

    assert_receive {:lease, lease}
    assert_receive {:DOWN, ^monitor, :process, ^worker, :normal}
    lease
  end

  defp update_record(lease, callback) do
    record = lease.ticket |> File.read!() |> Jason.decode!() |> callback.()
    File.write!(lease.ticket, Jason.encode!(record))
  end

  test "reclaims an old candidate after its BEAM worker exits", context do
    lease = dead_worker(context)
    assert cleanup(context) == 1
    refute File.exists?(lease.stage)
    refute File.exists?(lease.ticket)
    assert File.read!(context.original) == "original bytes"
  end

  test "never deletes a living worker's candidate even when old", context do
    {:ok, lease} = reserve(context)
    File.write!(lease.stage, "active candidate")
    assert cleanup(context) == 0
    assert File.read!(lease.stage) == "active candidate"
  end

  test "an untrappable worker kill still leaves a recoverable lease", context do
    parent = self()

    {worker, monitor} =
      spawn_monitor(fn ->
        {:ok, lease} = reserve(context)
        File.write!(lease.stage, "interrupted commit")
        send(parent, {:lease, lease})
        Process.sleep(:infinity)
      end)

    assert_receive {:lease, lease}
    Process.exit(worker, :kill)
    assert_receive {:DOWN, ^monitor, :process, ^worker, :killed}
    assert cleanup(context) == 1
    refute File.exists?(lease.stage)
    assert File.read!(context.original) == "original bytes"
  end

  test "grace period protects a recently killed worker's files", context do
    lease = dead_worker(context)
    assert cleanup(context, 0) == 0
    assert File.exists?(lease.stage)
    assert File.exists?(lease.ticket)
  end

  test "retires a dead owner's lease when the candidate was already renamed", context do
    lease = dead_worker(context)
    File.rm!(lease.stage)
    assert cleanup(context) == 0
    refute File.exists?(lease.ticket)
  end

  test "a previous host boot proves that the owner cannot still be active", context do
    {:ok, lease} = reserve(context)
    File.write!(lease.stage, "old boot")
    update_record(lease, &put_in(&1, ["owner", "boot"], "old-host-boot"))
    assert cleanup(context) == 1
  end

  test "reused OS PID with another start time is not an active owner", context do
    {:ok, lease} = reserve(context)
    File.write!(lease.stage, "old process")
    update_record(lease, &put_in(&1, ["owner", "start"], "0"))
    assert cleanup(context) == 1
  end

  test "a candidate symlink cannot delete its target", context do
    lease = dead_worker(context)
    File.rm!(lease.stage)
    File.ln_s!(context.original, lease.stage)

    assert capture_log(fn -> assert cleanup(context) == 0 end) =~ "deferred"
    assert File.read!(context.original) == "original bytes"
    assert File.exists?(lease.ticket)
  end

  test "a symlinked parent cannot redirect cleanup", context do
    lease = dead_worker(context)
    moved = context.directory <> "-moved"
    File.rename!(context.directory, moved)
    File.ln_s!(moved, context.directory)

    try do
      assert_raise RuntimeError, ~r/unsafe_media_stage_directory/, fn -> cleanup(context) end
      assert File.exists?(Path.join(moved, Path.basename(lease.stage)))
    after
      File.rm!(context.directory)
      File.rename!(moved, context.directory)
    end
  end

  test "unregistered legacy candidates are not guessed from their filenames", context do
    old = Path.join(context.directory, ".uf-transform-#{Ecto.UUID.generate()}")
    File.write!(old, "unregistered")
    assert cleanup(context) == 0
    assert File.read!(old) == "unregistered"
  end

  test "a world-readable registry is rejected rather than repaired blindly", context do
    {:ok, lease} = reserve(context)
    File.chmod!(context.registry, 0o755)

    assert {:error, :unsafe_media_stage_registry} = reserve(context)
    assert File.exists?(lease.ticket)
  end

  test "malformed worker identifiers are retained and reported", context do
    lease = dead_worker(context)
    update_record(lease, &put_in(&1, ["owner", "beam_pid"], "not a serialized pid"))
    assert capture_log(fn -> assert cleanup(context) == 0 end) =~ "deferred"
    assert File.exists?(lease.stage)
  end

  test "the private registry never grants group or world access", context do
    {:ok, lease} = reserve(context)
    assert Bitwise.band(File.stat!(context.registry).mode, 0o777) == 0o700
    assert Bitwise.band(File.stat!(lease.ticket).mode, 0o777) == 0o600
    assert :ok = MediaStageLease.release(lease)
    refute File.exists?(lease.ticket)
  end

  test "cluster cron cleans each connected node rather than only its executor" do
    with_mocks [
      {MediaStageLease, [:passthrough], [cleanup: fn -> 3 end]},
      {:erpc, [:passthrough, :unstick],
       [call: fn :uf_stage_peer, MediaStageLease, :cleanup, [], 5_000 -> 7 end]}
    ] do
      assert MediaStageLease.cleanup_cluster([node(), :uf_stage_peer]) == 10
    end
  end

  test "an unavailable peer does not lose successful local cleanup" do
    with_mocks [
      {MediaStageLease, [:passthrough], [cleanup: fn -> 3 end]},
      {:erpc, [:passthrough, :unstick], [call: fn _, _, _, _, _ -> exit(:timeout) end]}
    ] do
      assert capture_log(fn ->
               assert MediaStageLease.cleanup_cluster([node(), :uf_stage_peer]) == 3
             end) =~
               "Media staging cleanup failed"
    end
  end
end

# end of media_stage_lease_test.exs
