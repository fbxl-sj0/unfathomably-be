# Project: Unfathomably outbound connection policy
# File: public_policy_pool_test.exs
# Purpose: Prove public-only validation cannot be skipped by cached trusted sockets.
# Responsibilities: Exercise real pool/worker checkout with bounded mock sockets.
# This file does not contact external hosts or change production configuration.

defmodule Pleroma.Gun.PublicPolicyPoolTest do
  use Pleroma.DataCase, async: false

  import Mox

  alias Pleroma.Gun
  alias Pleroma.Gun.ConnectionPool
  alias Pleroma.GunMock

  setup :verify_on_exit!

  setup do
    clear_config(Gun, GunMock)
    clear_config([:http, :private_address_allowlist], [])

    # Mock sockets outlive checkouts but expire within ten seconds if test
    # cleanup is interrupted. No actual network socket is opened.
    stub(GunMock, :open, fn _host, _port, _opts ->
      Task.start_link(fn -> Process.sleep(10_000) end)
    end)

    stub(GunMock, :await_up, fn _pid, _timeout -> {:ok, :http} end)
    stub(GunMock, :set_owner, fn _pid, _owner -> :ok end)

    stub(GunMock, :close, fn pid ->
      if Process.alive?(pid), do: Process.exit(pid, :kill)
      :ok
    end)

    :ok
  end

  # Distinct fixture ports prevent accidental reuse across test cases. All
  # connections are mocked, including the deliberately trusted loopback ones.
  for {family, url} <- [
        {"IPv4", "http://127.0.0.1:38201/"},
        {"IPv6", "http://[::1]:38202/"}
      ] do
    test "cached trusted #{family} loopback cannot satisfy a public-only checkout" do
      uri = URI.parse(unquote(url))

      with_sockets(fn checkout ->
        trusted = checkout.(uri, public_only: false)

        assert {:error, :private_network_address} =
                 ConnectionPool.get_conn(uri, public_only: true)

        assert checkout.(uri, public_only: false) == trusted
      end)
    end
  end

  for {family, url} <- [
        {"IPv4", "http://127.0.0.1:38203/"},
        {"IPv6", "http://[::1]:38208/"}
      ] do
    test "cold #{family} private destinations return the ordinary policy error" do
      assert {:error, :private_network_address} =
               ConnectionPool.get_conn(URI.parse(unquote(url)), public_only: true)
    end
  end

  test "rapid startup failures keep their cause and leave no monitor messages" do
    uri = URI.parse("http://127.0.0.1:38209/")

    # Repeated immediate failures exercise the startup/monitor ordering without
    # depending on timers or opening any real sockets.
    for _ <- 1..25 do
      assert {:error, :private_network_address} =
               ConnectionPool.get_conn(uri, public_only: true)
    end

    refute_receive {:DOWN, _, :process, _, _}
    refute_receive {:conn_error, _, _}
  end

  for {reason, port} <- [{:econnrefused, 38_210}, {:timeout, 38_211}] do
    test "early #{reason} connection failure is not replaced with noproc" do
      stub(GunMock, :open, fn _host, _port, _opts -> {:error, unquote(reason)} end)

      assert {:error, unquote(reason)} =
               ConnectionPool.get_conn(
                 URI.parse("http://origin.example:#{unquote(port)}/"),
                 []
               )
    end
  end

  test "unset false and nil policies retain one historical trusted route" do
    uri = URI.parse("http://8.8.8.8:38204/")

    with_sockets(fn checkout ->
      original = checkout.(uri, [])
      assert checkout.(uri, public_only: false) == original
      assert checkout.(uri, public_only: nil) == original
    end)
  end

  test "protected and trusted policies have distinct routes for a public origin" do
    uri = URI.parse("http://8.8.8.8:38205/")

    with_sockets(fn checkout ->
      trusted = checkout.(uri, [])
      protected = checkout.(uri, public_only: true)
      refute trusted == protected
      assert checkout.(uri, public_only: true) == protected
      assert checkout.(uri, []) == trusted
    end)
  end

  test "protected requests continue reusing their own validated route" do
    uri = URI.parse("http://8.8.8.8:38206/")

    with_sockets(fn checkout ->
      original = checkout.(uri, public_only: true)
      assert checkout.(uri, public_only: true) == original
    end)
  end

  test "existing protocol preferences still partition routes" do
    uri = URI.parse("http://origin.example:38207/")

    with_sockets(fn checkout ->
      http1 = checkout.(uri, protocols: [:http])
      http2 = checkout.(uri, protocols: [:http2])
      refute http1 == http2
      assert checkout.(uri, protocols: [:http]) == http1
    end)
  end

  defp with_sockets(fun) do
    {:ok, tracker} = Agent.start_link(fn -> MapSet.new() end)

    checkout = fn uri, opts ->
      assert {:ok, pid} = ConnectionPool.get_conn(uri, opts)
      Agent.update(tracker, &MapSet.put(&1, pid))
      assert :ok = ConnectionPool.release_conn(pid)
      pid
    end

    try do
      fun.(checkout)
    after
      tracker
      |> Agent.get(& &1)
      |> Enum.each(fn pid ->
        ConnectionPool.discard_conn(pid)
        if Process.alive?(pid), do: Process.exit(pid, :kill)
      end)

      Agent.stop(tracker)
    end
  end
end

# end of public_policy_pool_test.exs
