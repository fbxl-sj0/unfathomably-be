# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Gun.ConnectionPoolTest do
  use Pleroma.DataCase

  import Mox
  import ExUnit.CaptureLog
  alias Pleroma.Gun.ConnectionPool

  defmodule NormalExitWorker do
    use GenServer

    def start_link(key, conn_pid) do
      GenServer.start_link(__MODULE__, {key, conn_pid})
    end

    @impl true
    def init({key, conn_pid}) do
      Registry.register(
        ConnectionPool,
        key,
        {conn_pid, nil}
      )

      {:ok, %{}}
    end

    @impl true
    def handle_call(:remove_client, _from, state) do
      {:stop, :normal, state}
    end
  end

  defmodule StaleAddWorker do
    use GenServer

    def start_link(key, conn_pid) do
      GenServer.start_link(__MODULE__, {key, conn_pid})
    end

    @impl true
    def init({key, conn_pid}) do
      Registry.register(
        ConnectionPool,
        key,
        {conn_pid, nil}
      )

      {:ok, %{}}
    end

    @impl true
    def handle_call(:checkout, _from, state) do
      {:stop, :normal, state}
    end
  end

  defp gun_mock(_) do
    Pleroma.GunMock
    |> stub(:open, fn _, _, _ -> Task.start_link(fn -> Process.sleep(100) end) end)
    |> stub(:await_up, fn _, _ -> {:ok, :http} end)
    |> stub(:set_owner, fn _, _ -> :ok end)

    :ok
  end

  setup :gun_mock

  test "an abandoned opening request does not register an unused connection" do
    parent = self()
    client = spawn(fn -> Process.sleep(:infinity) end)
    client_ref = Process.monitor(client)
    socket = spawn(fn -> Process.sleep(:infinity) end)

    on_exit(fn ->
      Process.exit(client, :kill)
      Process.exit(socket, :kill)
    end)

    key = "abandoned-opening-request"

    expect(Pleroma.GunMock, :open, fn _host, _port, _opts ->
      {:ok, socket}
    end)

    expect(Pleroma.GunMock, :await_up, fn ^socket, _timeout ->
      send(parent, {:opening_connection, self()})

      receive do
        :finish_opening -> {:ok, :http}
      after
        1_000 -> flunk("test did not release Gun startup")
      end
    end)

    expect(Pleroma.GunMock, :close, fn ^socket ->
      send(parent, :abandoned_connection_closed)
      :ok
    end)

    {:ok, worker} =
      Pleroma.Gun.ConnectionPool.Worker.start_link([
        key,
        URI.parse("http://abandoned.example"),
        [],
        client
      ])

    ref = Process.monitor(worker)
    assert_receive {:opening_connection, ^worker}, 1_000
    Process.exit(client, :shutdown)
    assert_receive {:DOWN, ^client_ref, :process, ^client, :shutdown}, 1_000
    send(worker, :finish_opening)
    assert_receive :abandoned_connection_closed, 1_000
    assert_receive {:DOWN, ^ref, :process, ^worker, :normal}, 1_000
    assert Registry.lookup(ConnectionPool, key) == []
    verify!()
  end

  test "release_conn/1 tolerates a worker that exits normally before replying" do
    conn_pid = spawn(fn -> Process.sleep(:infinity) end)
    on_exit(fn -> if Process.alive?(conn_pid), do: Process.exit(conn_pid, :kill) end)

    {:ok, worker_pid} = NormalExitWorker.start_link("normal-exit-release", conn_pid)
    worker_ref = Process.monitor(worker_pid)

    assert :ok = ConnectionPool.release_conn(conn_pid)
    assert_receive {:DOWN, ^worker_ref, :process, ^worker_pid, :normal}
  end

  test "get_conn/2 retries when a registered worker exits before checkout" do
    uri = URI.parse("http://stale-worker.example")

    fingerprint =
      %{}
      |> :erlang.term_to_binary()
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.encode16(case: :lower)

    key = "#{uri.scheme}:#{uri.host}:#{uri.port}:#{fingerprint}"
    stale_conn_pid = spawn(fn -> Process.sleep(:infinity) end)

    on_exit(fn ->
      if Process.alive?(stale_conn_pid), do: Process.exit(stale_conn_pid, :kill)
    end)

    {:ok, stale_worker_pid} = StaleAddWorker.start_link(key, stale_conn_pid)
    stale_worker_ref = Process.monitor(stale_worker_pid)

    assert {:ok, conn_pid} = ConnectionPool.get_conn(uri, [])
    refute conn_pid == stale_conn_pid
    assert_receive {:DOWN, ^stale_worker_ref, :process, ^stale_worker_pid, :normal}
    assert :ok = ConnectionPool.release_conn(conn_pid)
  end

  test "gives the same connection to 2 concurrent requests" do
    Enum.map(
      [
        "http://www.korean-books.com.kp/KBMbooks/en/periodic/pictorial/20200530163914.pdf",
        "http://www.korean-books.com.kp/KBMbooks/en/periodic/pictorial/20200528183427.pdf"
      ],
      fn uri ->
        uri = URI.parse(uri)
        task_parent = self()

        Task.start_link(fn ->
          {:ok, conn} = ConnectionPool.get_conn(uri, [])
          ConnectionPool.release_conn(conn)
          send(task_parent, conn)
        end)
      end
    )

    [pid, pid] =
      for _ <- 1..2 do
        receive do
          pid -> pid
        end
      end
  end

  @tag :erratic
  test "connection limit is respected with concurrent requests" do
    clear_config([:connections_pool, :max_connections]) do
      clear_config([:connections_pool, :max_connections], 1)
      # The supervisor needs a reboot to apply the new config setting
      Process.exit(Process.whereis(Pleroma.Gun.ConnectionPool.WorkerSupervisor), :kill)

      on_exit(fn ->
        Process.exit(Process.whereis(Pleroma.Gun.ConnectionPool.WorkerSupervisor), :kill)
      end)
    end

    capture_log(fn ->
      Enum.map(
        [
          "https://ninenines.eu/",
          "https://youtu.be/PFGwMiDJKNY"
        ],
        fn uri ->
          uri = URI.parse(uri)
          task_parent = self()

          Task.start_link(fn ->
            result = ConnectionPool.get_conn(uri, [])
            # Sleep so that we don't end up with a situation,
            # where request from the second process gets processed
            # only after the first process already released the connection
            Process.sleep(50)

            case result do
              {:ok, pid} ->
                ConnectionPool.release_conn(pid)

              _ ->
                nil
            end

            send(task_parent, result)
          end)
        end
      )

      [{:error, :pool_full}, {:ok, _pid}] =
        for _ <- 1..2 do
          receive do
            result -> result
          end
        end
        |> Enum.sort()
    end)
  end
end
