# Unfathomably BE - document_pool_deadline_test.exs
# Purpose: Verify lease cleanup when a local peer stalls during a document read.
# Responsibilities: Check header and body deadlines through real pooled sockets.
# The tests use loopback HTTP peers.

defmodule Pleroma.HTTP.DocumentPoolDeadlineTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.HTTP
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.NativeDocumentPeer, as: Peer

  setup do
    clear_config(Pleroma.Gun, Pleroma.Gun.API)
    previous = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Tesla.Adapter.Gun)
    on_exit(fn -> Application.put_env(:tesla, :adapter, previous) end)

    handler = {__MODULE__, make_ref()}
    event = [:pleroma, :connection_pool, :client, :dead]
    :ok = :telemetry.attach(handler, event, &__MODULE__.forward_dead_client/4, self())
    on_exit(fn -> :telemetry.detach(handler) end)
  end

  test "a stalled header read closes its lease before the document deadline" do
    peer = Peer.start(fn _request -> %{wait_for_client_close: true} end)
    url = "http://127.0.0.1:#{peer.port}/document"

    assert {:error, :timeout} = read(url, 2_000)
    assert [%{target: "/document"}] = Peer.requests(peer)
    assert_receive {:document_owner, owner}
    refute_receive {:lease_owner_died, ^owner, _reason}, 200
    assert Peer.closed(peer) == 1
  end

  test "the absolute deadline closes a buffered body that started arriving" do
    {url, peer} = partial_body_peer()

    assert {:ok, %{status: 200, body: "(timed out reading response body)"}} = read(url, 2_000)
    assert_receive {:document_owner, owner}
    refute_receive {:lease_owner_died, ^owner, _reason}, 200
    assert Task.await(peer) == {:error, :closed}
  end

  test "a stalled response body retains its received HTTP status" do
    {url, peer} = partial_post_response_peer(410)

    result =
      DocumentBudget.run(
        fn budget ->
          :ok = DocumentBudget.start(budget, url)
          HTTP.post(url, "{}", [], pool: :default, document_budget: budget)
        end,
        timeout: 700
      )

    assert {:ok, %{status: 410, body: "(timed out reading response body)"}} = result
    assert Task.await(peer) == {:error, :closed}
  end

  test "the ordinary shorter header timeout still wins" do
    peer = Peer.start(fn _request -> %{wait_for_client_close: true} end)
    url = "http://127.0.0.1:#{peer.port}/document"

    assert {:error, :recv_response_timeout} = read(url, 80)
    assert [%{target: "/document"}] = Peer.requests(peer)
    assert_receive {:document_owner, owner}
    refute_receive {:lease_owner_died, ^owner, _reason}, 200
  end

  defp partial_body_peer do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    on_exit(fn -> :gen_tcp.close(listener) end)
    {:ok, {_address, port}} = :inet.sockname(listener)

    task =
      Task.async(fn ->
        {:ok, socket} = :gen_tcp.accept(listener, 2_000)

        try do
          assert {:ok, {:http_request, :GET, {:abs_path, "/document"}, _version}} =
                   :gen_tcp.recv(socket, 0, 1_000)

          assert {:ok, _headers} = Peer.read_headers(socket, [], 0)
          :ok = :inet.setopts(socket, packet: :raw)
          :ok = :gen_tcp.send(socket, "HTTP/1.1 200 OK\r\nContent-Length: 8\r\n\r\na")
          :gen_tcp.recv(socket, 0, 1_500)
        after
          :gen_tcp.close(socket)
        end
      end)

    {"http://127.0.0.1:#{port}/document", task}
  end

  defp partial_post_response_peer(status) do
    {:ok, listener} =
      :gen_tcp.listen(0, [:binary, packet: :http_bin, active: false, ip: {127, 0, 0, 1}])

    on_exit(fn -> :gen_tcp.close(listener) end)
    {:ok, {_address, port}} = :inet.sockname(listener)

    task =
      Task.async(fn ->
        {:ok, socket} = :gen_tcp.accept(listener, 2_000)

        try do
          assert {:ok, {:http_request, :POST, {:abs_path, "/inbox"}, _version}} =
                   :gen_tcp.recv(socket, 0, 1_000)

          assert {:ok, _headers} = Peer.read_headers(socket, [], 0)
          :ok = :inet.setopts(socket, packet: :raw)
          assert {:ok, "{}"} = :gen_tcp.recv(socket, 2, 1_000)

          reason = if status == 410, do: "Gone", else: "Response"

          :ok =
            :gen_tcp.send(socket, "HTTP/1.1 #{status} #{reason}\r\nContent-Length: 8\r\n\r\ng")

          :gen_tcp.recv(socket, 0, 1_500)
        after
          :gen_tcp.close(socket)
        end
      end)

    {"http://127.0.0.1:#{port}/inbox", task}
  end

  defp read(url, receive_timeout) do
    parent = self()

    DocumentBudget.run(
      fn budget ->
        send(parent, {:document_owner, self()})
        :ok = DocumentBudget.start(budget, url)
        HTTP.get(url, [], pool: :default, recv_timeout: receive_timeout, document_budget: budget)
      end,
      timeout: 500
    )
  end

  @doc false
  def forward_dead_client(_event, %{client_pid: pid, reason: reason}, _metadata, owner) do
    send(owner, {:lease_owner_died, pid, reason})
  end
end

# end of document_pool_deadline_test.exs
