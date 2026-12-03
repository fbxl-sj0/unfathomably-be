# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably healthcheck regression tests: node-local pool and failure contracts.
# Does not select HA primaries or contact external peers.

defmodule Pleroma.HealthcheckTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Healthcheck
  alias Pleroma.Repo

  test "system_info/0 preserves its client response keys" do
    result = Healthcheck.system_info() |> Map.from_struct()

    assert MapSet.new(Map.keys(result)) ==
             MapSet.new([:active, :healthy, :idle, :job_queue_stats, :memory_used, :pool_size])
  end

  defp with_pool(metrics, options, callback) do
    pid = self()

    with_mocks [
      {Repo, [:passthrough],
       [
         query: fn "SELECT 1", [], probe_options ->
           assert probe_options[:timeout] == 2_000
           assert probe_options[:queue] == false
           {:ok, %{rows: [[1]]}}
         end,
         config: fn -> [database: "quoted'database", pool_size: 999] end
       ]},
      {Ecto.Adapter, [:passthrough], [lookup_meta: fn _repo -> %{pid: pid, opts: options} end]},
      {DBConnection, [:passthrough], [get_connection_metrics: fn ^pid, ^options -> metrics end]}
    ] do
      callback.()
    end
  end

  defp metric(ready, waiting \\ 0) do
    %{source: {:pool, self()}, ready_conn_count: ready, checkout_queue_length: waiting}
  end

  test "health uses the node pool instead of all HA database activity" do
    with_pool([metric(8)], [pool_size: 10], fn ->
      assert %{pool_size: 10, idle: 8, active: 2, healthy: true} = Healthcheck.system_info()
    end)
  end

  test "checked-out ownership proxies are not counted twice" do
    proxy = %{source: {:proxy, self()}, ready_conn_count: 1, checkout_queue_length: 0}

    with_pool([metric(4), proxy], [pool_size: 10], fn ->
      assert %{idle: 4, active: 6, healthy: true} = Healthcheck.system_info()
    end)
  end

  test "fully occupied local capacity is unhealthy" do
    with_pool([metric(0, 3)], [pool_size: 10], fn ->
      refute Healthcheck.system_info().healthy
    end)
  end

  for {label, metrics} <- [
        {"missing metrics", []},
        {"negative ready count",
         [%{source: {:pool, nil}, ready_conn_count: -1, checkout_queue_length: 0}]},
        {"malformed metric", [%{source: {:pool, nil}}]},
        {"excess capacity",
         [%{source: {:pool, nil}, ready_conn_count: 11, checkout_queue_length: 0}]}
      ] do
    test "unavailable or invalid capacity fails closed: #{label}" do
      with_pool(unquote(Macro.escape(metrics)), [pool_size: 10], fn ->
        refute Healthcheck.system_info().healthy
      end)
    end
  end

  test "invalid local pool configuration is unhealthy" do
    with_pool([metric(1)], [pool_size: 0], fn ->
      refute Healthcheck.system_info().healthy
    end)
  end

  test "all local Ecto pool partitions contribute capacity" do
    name = Pleroma.HealthcheckTest.Partitions

    with_mocks [
      {Repo, [:passthrough],
       [
         query: fn "SELECT 1", [], _options -> {:ok, %{rows: [[1]]}} end,
         config: fn -> [pool_size: 10] end
       ]},
      {Ecto.Adapter, [:passthrough],
       [
         lookup_meta: fn _repo ->
           %{pid: self(), partition_supervisor: {name, 2}, opts: [pool_size: 10]}
         end
       ]},
      {DBConnection, [:passthrough],
       [
         get_connection_metrics: fn {:via, PartitionSupervisor, {^name, index}}, _options ->
           [metric(index)]
         end
       ]}
    ] do
      assert %{pool_size: 20, idle: 3, active: 17, healthy: true} = Healthcheck.system_info()
    end
  end

  test "an unsuccessful database probe is an unhealthy report, not an exception" do
    with_mock Repo, [:passthrough],
      query: fn _query, _params, _options -> {:error, :unavailable} end do
      refute Healthcheck.system_info().healthy
    end
  end

  test "a failed connection checkout is an unhealthy report" do
    with_mock Repo, [:passthrough],
      query: fn _query, _params, _options ->
        raise DBConnection.ConnectionError, message: "connection unavailable"
      end do
      refute Healthcheck.system_info().healthy
    end
  end

  test "a pool exit is an unhealthy report" do
    with_mock Repo, [:passthrough], query: fn _query, _params, _options -> exit(:noproc) end do
      refute Healthcheck.system_info().healthy
    end
  end

  describe "check_health/1" do
    test "pool size equals active connections" do
      refute Healthcheck.check_health(%Healthcheck{pool_size: 10, active: 10}).healthy
    end

    test "capacity remains available" do
      assert Healthcheck.check_health(%Healthcheck{pool_size: 10, active: 9}).healthy
    end

    test "a missing pool fails closed" do
      refute Healthcheck.check_health(%Healthcheck{pool_size: 0, active: 0}).healthy
    end

    test "available capacity does not erase a database probe failure" do
      failed_probe = %Healthcheck{pool_size: 10, active: 1, healthy: false}
      refute Healthcheck.check_health(failed_probe).healthy
    end
  end
end

# end of test/pleroma/healthcheck_test.exs
