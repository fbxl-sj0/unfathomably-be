# Unfathomably BE - abandoned_checkout_test.exs
# Purpose: Exercise callers waiting while a pooled socket is opening.
# Responsibilities: Check admission, reuse, and propagation of startup errors.
# Gun is mocked. This fixture does not open external sockets.

defmodule Pleroma.Gun.AbandonedCheckoutTest do
  use Pleroma.DataCase, async: false

  import Mox

  alias Pleroma.Gun
  alias Pleroma.Gun.ConnectionPool
  alias Pleroma.GunMock
  alias Pleroma.Web.Federation.Churn

  test "a canceled checkout waiting for Gun never acquires a lease" do
    uri = URI.parse("https://abandoned-checkout.example:38191/")
    owner = self()
    attach_events()
    {first, worker, socket} = start_opening(uri, {:ok, :http2})

    {waiter, ref} = spawn_monitor(fn -> ConnectionPool.get_conn(uri, []) end)
    assert queued_checkout?(worker, waiter, 100)
    Process.exit(waiter, :kill)
    assert_receive {:DOWN, ^ref, :process, ^waiter, :killed}
    send(worker, :finish_opening)
    assert Task.await(first) == {:ok, socket}

    assert {:ok, ^socket} = ConnectionPool.get_conn(uri, [])
    assert :ok = ConnectionPool.release_conn(socket)
    refute_receive {:pool_event, :add, ^waiter}
    refute_receive {:pool_event, :dead, ^waiter}

    {client, client_ref} =
      spawn_monitor(fn ->
        if ConnectionPool.get_conn(uri, []) == {:ok, socket}, do: send(owner, :checked_out)
        Process.sleep(3_000)
      end)

    assert_receive :checked_out
    assert_receive {:pool_event, :add, ^client}
    Process.exit(client, :kill)
    assert_receive {:DOWN, ^client_ref, :process, ^client, :killed}
    assert_receive {:pool_event, :dead, ^client}
  end

  test "a waiting checkout preserves the terminal TLS alert from Gun" do
    uri = URI.parse("https://checkout-certificate.example:38192/")
    reason = {:tls_alert, {:bad_certificate, ~c"peer presented a different hostname"}}
    {first, worker, _socket} = start_opening(uri, reason)
    waiter = Task.async(fn -> ConnectionPool.get_conn(uri, []) end)

    assert queued_checkout?(worker, waiter.pid, 100)
    send(worker, :finish_opening)
    assert Task.await(first) == {:error, reason}
    assert Task.await(waiter) == {:error, reason}
    assert Churn.terminal_transport_error?(reason)
  end

  test "a linked Gun socket exit preserves the terminal TLS alert for queued callers" do
    uri = URI.parse("https://checkout-linked-certificate.example:38193/")
    reason = {:tls_alert, {:bad_certificate, ~c"peer presented a different hostname"}}
    {first, worker, socket} = start_opening(uri, {:ok, :http2}, &Process.link/1)
    waiter = Task.async(fn -> ConnectionPool.get_conn(uri, []) end)

    assert queued_checkout?(worker, waiter.pid, 100)
    send(socket, {:exit, {:shutdown, reason}})
    assert Task.await(first) == {:error, reason}
    assert Task.await(waiter) == {:error, reason}
    assert Churn.terminal_transport_error?(reason)
  end

  defp start_opening(uri, outcome, link_socket \\ fn _socket -> :ok end) do
    clear_config(Gun, GunMock)
    owner = self()

    socket =
      spawn(fn ->
        receive do
          {:exit, reason} -> exit(reason)
        after
          10_000 -> :ok
        end
      end)

    on_exit(fn ->
      ConnectionPool.discard_conn(socket)
      if Process.alive?(socket), do: Process.exit(socket, :kill)
    end)

    stub(GunMock, :open, fn _, _, _ -> {:ok, socket} end)
    stub(GunMock, :close, fn ^socket -> :ok end)

    stub(GunMock, :await_up, fn ^socket, _timeout ->
      link_socket.(socket)
      send(owner, {:opening, self()})

      receive do
        :finish_opening -> outcome
      after
        3_000 -> flunk("test did not release the Gun connection")
      end
    end)

    first = Task.async(fn -> ConnectionPool.get_conn(uri, []) end)
    assert_receive {:opening, worker}, 1_000
    {first, worker, socket}
  end

  defp attach_events do
    handler = {__MODULE__, make_ref()}
    events = for event <- [:add, :dead], do: [:pleroma, :connection_pool, :client, event]
    :ok = :telemetry.attach_many(handler, events, &__MODULE__.forward_event/4, self())
    on_exit(fn -> :telemetry.detach(handler) end)
  end

  @doc false
  def forward_event([:pleroma, :connection_pool, :client, event], %{client_pid: client}, _, owner) do
    send(owner, {:pool_event, event, client})
  end

  defp queued_checkout?(_worker, _waiter, 0), do: false

  defp queued_checkout?(worker, waiter, attempts) do
    {:messages, messages} = Process.info(worker, :messages)

    if Enum.any?(messages, &match?({:"$gen_call", {^waiter, _}, :checkout}, &1)) do
      true
    else
      Process.sleep(10)
      queued_checkout?(worker, waiter, attempts - 1)
    end
  end
end

# end of abandoned_checkout_test.exs
