# Unfathomably: bounded HTTP/2 stream recovery
#
# File: closed_stream_retry_test.exs
#
# Test pooled read retries and non-replay boundaries without network traffic.
# This file does not exercise a live connection or suppress a failed retry.

defmodule Pleroma.Tesla.Middleware.ClosedStreamRetryTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.Gun.ConnectionPool
  alias Pleroma.Tesla.Middleware.ConnectionPool, as: Middleware

  @closed {:stream_closed, "HEADERS received on a closed stream"}

  test "retries one empty GET and preserves adapter safety options" do
    {result, count} = request(:get, "", [error(), :success])
    assert {:ok, %{status: 200, body: "body"}} = result
    assert count == 2
  end

  test "HEAD receives the same bounded recovery" do
    assert {{:ok, %{status: 200}}, 2} = request(:head, "", [error(), :success])
  end

  test "a second stream failure remains an error" do
    assert {{:error, @closed}, 2} = request(:get, "", [error(), error(), :success])
  end

  test "writes and nonempty request bodies are never replayed" do
    for {method, body} <- [{:post, ""}, {:put, ""}, {:delete, ""}, {:get, "payload"}] do
      assert {{:error, @closed}, 1} = request(method, body, [error(), :success])
    end
  end

  test "HTTP status failures and other transport errors are not retried" do
    assert {{:ok, %{status: 429}}, 1} = request(:get, "", [{:status, 429}, :success])

    assert {{:error, :timeout}, 1} =
             request(:get, "", [{:error, {:gun_stream_error, :timeout}}, :success])
  end

  defp request(method, body, responses) do
    counter = :atomics.new(1, [])
    adapter = [pool: :media, public_only: true, proxy: {:socks5, "localhost", 9050}]

    env = %Tesla.Env{
      method: method,
      url: "https://media.example/image.png",
      body: body,
      opts: [adapter: adapter]
    }

    result =
      with_mocks [
        {ConnectionPool, [],
         [
           get_conn: fn _uri, opts ->
             assert opts[:public_only]
             assert opts[:proxy] == adapter[:proxy]
             refute Keyword.has_key?(opts, :conn)
             {:ok, self()}
           end,
           tunnel_ref: fn _pid -> nil end,
           release_conn: fn _pid -> :ok end,
           discard_conn: fn _pid ->
             flunk("a stream failure must not discard unrelated streams")
           end
         ]},
        {Tesla, [:passthrough],
         [
           run: fn current, _next ->
             index = :atomics.add_get(counter, 1, 1) - 1

             case Enum.at(responses, index) do
               :success -> {:ok, %{current | status: 200, body: "body"}}
               {:status, status} -> {:ok, %{current | status: status}}
               error -> error
             end
           end
         ]}
      ] do
        Middleware.call(env, [{Tesla.Adapter.Gun, :call, [[]]}], [])
      end

    {result, :atomics.get(counter, 1)}
  end

  defp error, do: {:error, {:gun_stream_error, @closed}}
end

# end of closed_stream_retry_test.exs
