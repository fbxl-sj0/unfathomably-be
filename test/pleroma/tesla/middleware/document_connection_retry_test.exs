# Unfathomably backend
#
# File: document_connection_retry_test.exs
# Purpose: Exercise the pooled document read when Gun closes a connection.
# Responsibilities: Verify the response phase, retry limit, and retained request budget.
# The fixtures deliver Gun messages in process and make no network requests.

defmodule Pleroma.Tesla.Middleware.DocumentConnectionRetryTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Gun.ConnectionPool
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.Tesla.Middleware.ConnectionPool, as: Middleware

  @url "https://remote.example/collection"
  @closures [:closed, {:closed, {:error, :closed}}]
  @signature "fixture signature"

  test "a closed connection before headers retries a document read once" do
    for method <- [:get, :head], reason <- @closures do
      assert {{:ok, %{status: 200}}, {2, 1}} =
               perform(method, "", [{:close_before_headers, reason}, :success])
    end
  end

  test "another closed connection returns the real failure without a third request" do
    for reason <- @closures do
      close = {:close_before_headers, reason}
      assert {{:error, ^reason}, {2, 1}} = perform(:get, "", [close, close, :success])
    end
  end

  test "a close after headers and body bytes does not replay the document" do
    for reason <- @closures do
      assert {{:error, ^reason}, {1, 0}} =
               perform(:get, "", [{:close_after_body, reason}, :success])
    end
  end

  test "connection recovery preserves the document request limit" do
    for reason <- @closures do
      assert {{:error, :document_request_limit}, {1, 0}} =
               perform(:get, "", [{:close_before_headers, reason}, :success], 1)
    end
  end

  test "writes, request bodies and reads outside the document budget do not replay" do
    for {method, body, requests} <- [{:post, "", 2}, {:get, "data", 2}, {:get, "", nil}],
        reason <- @closures do
      assert {{:error, ^reason}, {1, 0}} =
               perform(method, body, [{:close_before_headers, reason}, :success], requests)
    end
  end

  defp perform(method, body, responses, max_requests \\ 2) do
    counts = :atomics.new(2, [])

    result =
      with_mocks [
        {ConnectionPool, [],
         [
           get_conn: fn _uri, opts ->
             assert opts[:public_only]
             assert opts[:tls_opts] == [verify: :verify_peer]
             refute Keyword.has_key?(opts, :conn)
             {:ok, self()}
           end,
           tunnel_ref: fn _conn -> nil end,
           register_stream: fn _conn, _stream -> :ok end,
           finish_stream: fn _conn, _stream -> :ok end,
           cancel_stream: fn _conn, _stream -> :ok end,
           release_conn: fn _conn -> :ok end,
           discard_conn: fn _conn ->
             :atomics.add(counts, 2, 1)
           end
         ]},
        {:gun, [:passthrough],
         [
           request: fn conn, _method, "/collection", headers, _body, %{reply_to: recipient} ->
             assert {"signature", @signature} in headers
             attempt = :atomics.add_get(counts, 1, 1)
             stream = make_ref()
             respond(Enum.fetch!(responses, attempt - 1), recipient, conn, stream)
             stream
           end,
           flush: fn _stream -> :ok end
         ]}
      ] do
        run_budget(max_requests, fn budget ->
          env = %Tesla.Env{
            method: method,
            url: @url,
            headers: [{"signature", @signature}],
            body: body,
            opts: [
              adapter: [public_only: true, tls_opts: [verify: :verify_peer]],
              document_budget: budget
            ]
          }

          Middleware.call(env, [{Tesla.Adapter.Gun, :call, [[]]}], [])
        end)
      end

    {result, {:atomics.get(counts, 1), :atomics.get(counts, 2)}}
  end

  defp run_budget(nil, fun), do: fun.(nil)

  defp run_budget(max_requests, fun) do
    DocumentBudget.run(
      fn budget ->
        assert :ok = DocumentBudget.start(budget, @url)
        assert :ok = DocumentBudget.request(budget, @url)
        fun.(budget)
      end,
      max_requests: max_requests
    )
  end

  defp respond({:close_before_headers, reason}, recipient, conn, stream) do
    send(recipient, {:gun_error, conn, stream, reason})
  end

  defp respond({:close_after_body, reason}, recipient, conn, stream) do
    send(recipient, {:gun_response, conn, stream, :nofin, 200, []})
    send(recipient, {:gun_data, conn, stream, :nofin, "partial"})
    send(recipient, {:gun_error, conn, stream, reason})
  end

  defp respond(:success, recipient, conn, stream) do
    send(recipient, {:gun_response, conn, stream, :fin, 200, []})
  end
end

# end of document_connection_retry_test.exs
