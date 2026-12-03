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
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.Tesla.Middleware.ConnectionPool, as: Middleware

  @closed {:stream_closed, "HEADERS received on a closed stream"}
  @goaway {:goaway, :no_error, "The connection is going away."}

  test "completed closing responses retire the route without replaying the request" do
    for headers <- [[{"connection", "close"}], [{"Connection", "keep-alive, Close"}]] do
      assert {1, 0, 1} = pooled_response(headers, "complete", :plain)
    end
  end

  test "completed reusable responses release rather than discard the route" do
    for headers <- [[], [{"connection", "keep-alive"}], [{"x-connection", "close"}]] do
      assert {1, 1, 0} = pooled_response(headers, "complete", :plain)
    end
  end

  test "closing response headers do not retire an unconsumed streaming lease" do
    body = %{pid: self(), stream: make_ref()}
    assert {1, 0, 0} = pooled_response([{"connection", "close"}], body, :chunks)
  end

  test "graceful GOAWAY retries an empty read once, including mixed failures" do
    error = {:error, {:gun_stream_error, @goaway}}

    for method <- [:get, :head] do
      assert {{:ok, %{status: 200}}, 2} = request(method, "", [error, :success])
      assert {{:error, @goaway}, 2} = request(method, "", [error, error, :success])
      assert {{:error, @closed}, 2} = request(method, "", [error, error(), :success])
    end
  end

  test "GOAWAY never replays writes, bodies, or protocol failures" do
    error = {:error, {:gun_stream_error, @goaway}}

    for {method, body} <- [{:post, ""}, {:put, ""}, {:delete, ""}, {:get, "payload"}] do
      assert {{:error, @goaway}, 1} = request(method, body, [error, :success])
    end

    failure = {:goaway, :protocol_error, "invalid frame"}

    assert {{:error, ^failure}, 1} =
             request(:get, "", [{:error, {:gun_stream_error, failure}}, :success])
  end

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

  test "the rejected HTTP/2 Upgrade retries a signed read using HTTP/1.1" do
    for method <- [:get, :head] do
      assert {{:ok, %{status: 200, body: "body", opts: opts}}, 2} =
               request(method, "", [upgrade_error(), :success], retry_protocols: [:http])

      refute Keyword.has_key?(opts[:adapter], :protocols)
    end
  end

  test "HTTP/1.1 negotiation retains explicit protocol options" do
    http1 = {:http, %{keepalive: 12_000}}

    assert {{:ok, %{status: 200, opts: opts}}, 2} =
             request(:get, "", [upgrade_error(), :success],
               protocols: [:http2, http1],
               retry_protocols: [http1]
             )

    assert opts[:adapter][:protocols] == [:http2, http1]
  end

  test "Upgrade recovery shares the one retry limit with stream recovery" do
    assert {{:error, @closed}, 2} =
             request(:get, "", [upgrade_error(), error(), :success], retry_protocols: [:http])

    assert {{:error, {:stream_error, :protocol_error, _}}, 2} =
             request(:get, "", [error(), upgrade_error(), :success])

    assert {{:error, {:stream_error, :protocol_error, _}}, 2} =
             request(:get, "", [upgrade_error(), upgrade_error()], retry_protocols: [:http])
  end

  test "Upgrade recovery preserves HTTP/2-only requests, writes and nonempty bodies" do
    for {method, body, protocols} <- [
          {:get, "", [:http2]},
          {:post, "", [:http2, :http]},
          {:get, "payload", [:http2, :http]}
        ] do
      assert {{:error, {:stream_error, :protocol_error, _}}, 1} =
               request(method, body, [upgrade_error(), :success], protocols: protocols)
    end
  end

  test "the HTTP/1.1 retry stays inside the existing document request budget" do
    url = "https://media.example/image.png"

    assert {{:error, :document_request_limit}, 1} =
             DocumentBudget.run(
               fn budget ->
                 assert :ok = DocumentBudget.start(budget, url)
                 assert :ok = DocumentBudget.request(budget, url)
                 request(:get, "", [upgrade_error(), :success], budget: budget)
               end,
               max_requests: 1
             )
  end

  defp request(method, body, responses, options \\ []) do
    counter = :atomics.new(1, [])
    checkouts = :atomics.new(1, [])

    adapter = [
      pool: :media,
      public_only: true,
      proxy: {:socks5, "localhost", 9050},
      tls_opts: [verify: :verify_peer]
    ]

    adapter =
      if protocols = options[:protocols],
        do: Keyword.put(adapter, :protocols, protocols),
        else: adapter

    headers = [{"signature", "fixture signature"}]

    env = %Tesla.Env{
      method: method,
      url: "https://media.example/image.png",
      body: body,
      headers: headers,
      opts: [adapter: adapter, document_budget: options[:budget]]
    }

    result =
      with_mocks [
        {ConnectionPool, [],
         [
           get_conn: fn _uri, opts ->
             assert opts[:public_only]
             assert opts[:proxy] == adapter[:proxy]
             assert opts[:tls_opts] == adapter[:tls_opts]
             checkout = :atomics.add_get(checkouts, 1, 1)

             assert opts[:protocols] ==
                      if(checkout == 1, do: adapter[:protocols], else: options[:retry_protocols])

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
             assert current.headers == headers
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

  defp pooled_response(headers, body, body_as) do
    counts = :atomics.new(3, [])

    env = %Tesla.Env{
      method: :get,
      url: "http://fixture.example/",
      opts: [adapter: [public_only: true, body_as: body_as]]
    }

    with_mocks [
      {ConnectionPool, [],
       [
         get_conn: fn _uri, _opts -> {:ok, self()} end,
         tunnel_ref: fn _pid -> nil end,
         release_conn: fn _pid ->
           :atomics.add(counts, 2, 1)
           :ok
         end,
         discard_conn: fn _pid ->
           :atomics.add(counts, 3, 1)
           :ok
         end
       ]},
      {Tesla, [:passthrough],
       [
         run: fn current, _next ->
           :atomics.add(counts, 1, 1)
           {:ok, %{current | status: 200, headers: headers, body: body}}
         end
       ]}
    ] do
      assert {:ok, %{body: ^body}} = Middleware.call(env, [{Tesla.Adapter.Gun, :call, [[]]}], [])
    end

    {:atomics.get(counts, 1), :atomics.get(counts, 2), :atomics.get(counts, 3)}
  end

  defp upgrade_error do
    {:error,
     {:gun_stream_error,
      {:stream_error, :protocol_error, :"The upgrade header is not allowed. (RFC7540 8.1.2.2)"}}}
  end

  defp error, do: {:error, {:gun_stream_error, @closed}}
end

# end of closed_stream_retry_test.exs
