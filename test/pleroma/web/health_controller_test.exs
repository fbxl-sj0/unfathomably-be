# Unfathomably load-balancer health endpoint tests
#
# These tests keep liveness independent from traffic readiness and verify that
# a drained node remains alive while returning 503 to an active health check.

defmodule Pleroma.Web.HealthControllerTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock

  alias Pleroma.CacheRecovery
  alias Pleroma.HighAvailability
  alias Pleroma.Repo
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local

  setup do
    root =
      Path.join(System.tmp_dir!(), "unfathomably-health-#{System.unique_integer([:positive])}")

    uploads = Path.join(root, "uploads")
    File.mkdir_p!(uploads)

    clear_config([Upload, :uploader], Local)
    clear_config([Local, :uploads], uploads)

    clear_config([HighAvailability],
      enabled: false,
      node_id: "controller-test",
      drain_file: Path.join(root, "node.draining"),
      expected_nodes: 1,
      readiness_timeout: 2_000,
      media_storage: :single_node
    )

    on_exit(fn -> File.rm_rf(root) end)
    :ok
  end

  test "liveness and readiness are independently observable", %{conn: conn} do
    assert %{"status" => "alive"} = conn |> get("/healthz") |> json_response(200)
    assert %{"ready" => true} = conn |> get("/readyz") |> json_response(200)

    assert :ok = HighAvailability.drain()

    assert %{"status" => "alive"} = conn |> recycle() |> get("/healthz") |> json_response(200)

    assert %{"ready" => false, "status" => "unready"} =
             conn |> recycle() |> get("/readyz") |> json_response(503)
  end

  test "checks the cache barrier after the database probe", %{conn: conn} do
    fixture = start_cache_repair()

    try do
      with_mock Repo, [:passthrough],
        query: fn
          <<"SELECT (NOT pg_is_in_recovery()", _::binary>>, _params, _opts ->
            complete_cache_repair(fixture)
            {:ok, %{rows: [[true]]}}

          query, params, opts ->
            :meck.passthrough([query, params, opts])
        end do
        assert %{"ready" => true, "checks" => %{"cache_recovery" => %{"status" => "ok"}}} =
                 conn |> get("/readyz") |> json_response(200)
      end
    after
      stop_cache_repair(fixture)
    end
  end

  test "returns ready when an active cache barrier clears before the deadline", %{conn: conn} do
    fixture = start_cache_repair()

    try do
      with_mock CacheRecovery, [:passthrough],
        ready?: fn timeout ->
          if Process.get(:checked_active_cache_barrier) do
            :meck.passthrough([timeout])
          else
            Process.put(:checked_active_cache_barrier, true)
            refute :meck.passthrough([timeout])
            complete_cache_repair(fixture)
            false
          end
        end do
        assert %{"ready" => true, "checks" => %{"cache_recovery" => %{"status" => "ok"}}} =
                 conn |> get("/readyz") |> json_response(200)
      end
    after
      stop_cache_repair(fixture)
    end
  end

  test "waits for cache recovery and retains a new drain", %{conn: conn} do
    fixture = start_cache_repair()

    try do
      with_mock CacheRecovery, [:passthrough],
        ready?: fn timeout ->
          unless Process.get(:checked_cache_for_drain) do
            Process.put(:checked_cache_for_drain, true)
            refute :meck.passthrough([timeout])
            assert :ok = HighAvailability.drain()
            complete_cache_repair(fixture)
            false
          else
            :meck.passthrough([timeout])
          end
        end do
        assert %{
                 "ready" => false,
                 "checks" => %{
                   "cache_recovery" => %{"status" => "ok"},
                   "drain" => %{"reason" => "node_drained"}
                 }
               } = conn |> get("/readyz") |> json_response(503)
      end
    after
      stop_cache_repair(fixture)
    end
  end

  test "a still-active cache barrier keeps readiness closed", %{conn: conn} do
    fixture = start_cache_repair()

    try do
      assert %{
               "ready" => false,
               "checks" => %{"cache_recovery" => %{"reason" => "cache_recovery_pending"}}
             } = conn |> get("/readyz") |> json_response(503)
    after
      complete_cache_repair(fixture)
      stop_cache_repair(fixture)
    end
  end

  defp start_cache_repair do
    parent = self()

    loader =
      Task.async(fn ->
        CacheRecovery.with_loader(fn ->
          send(parent, :health_probe_loader_ready)

          receive do
            :release -> :ok
          end
        end)
      end)

    assert_receive :health_probe_loader_ready, 1_000
    # The local cast and subsequent call come from the same process. That
    # ordering proves the real barrier is active before issuing the HTTP probe.
    CacheRecovery.request([node()])
    refute CacheRecovery.ready?()
    loader
  end

  defp complete_cache_repair(loader) do
    send(loader.pid, :release)
    assert :ok = Task.await(loader)
    assert :ok = CacheRecovery.recover()
  end

  defp stop_cache_repair(loader) do
    send(loader.pid, :release)
    Task.shutdown(loader, :brutal_kill)
    :ok
  end
end

# end of test/pleroma/web/health_controller_test.exs
