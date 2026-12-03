# Project: Unfathomably public HTTP transport
# File: finch.ex
# Purpose: Dial admitted addresses with origin- and trust-isolated Finch pools.
# Responsibilities: Numeric direct connections, proxy capability routing, streams.
# Does not weaken proxy policy, resolve actors or implement another HTTP client.
defmodule Pleroma.HTTP.Adapter.Finch do
  alias Pleroma.HTTP.Adapter.FinchPools
  alias Pleroma.HTTP.Adapter.Hackney
  alias Pleroma.HTTP.PublicRequest
  alias Tesla.Multipart

  def call(env, options) do
    options = Tesla.Adapter.opts([], env, options)

    with {:ok, plan} <- PublicRequest.prepare(env, options) do
      if plan.proxy in [false, nil] do
        direct(env, options, plan)
      else
        proxy(env, options)
      end
    end
  end

  defp direct(env, options, plan) do
    with {:ok, address} <- :inet.parse_address(String.to_charlist(plan.dial_host)) do
      ipv6 = tuple_size(address) == 8

      transport =
        if plan.uri.scheme == "https", do: Keyword.delete(plan.tls_options, :insecure), else: []

      transport =
        Keyword.merge(transport,
          inet6: ipv6,
          inet4: not ipv6,
          timeout: Keyword.get(options, :connect_timeout, 5_000)
        )

      connection = [hostname: plan.hostname, transport_opts: transport]

      pool_options = [
        size: 5,
        count: 1,
        protocols: Keyword.get(options, :protocols, [:http1, :http2]),
        conn_opts: connection
      ]

      profile = {plan.uri.scheme, plan.hostname, plan.uri.port, pool_options}
      tag = {__MODULE__, :crypto.hash(:sha256, :erlang.term_to_binary(profile))}
      uri = %{plan.uri | host: plan.dial_host, authority: nil, userinfo: nil}
      dial_url = URI.to_string(uri)
      pool = Finch.Pool.new(dial_url, tag: tag)
      name = Keyword.get(options, :name, MyFinch)

      with {:ok, lease, pool_tag} <- FinchPools.acquire(name, pool, pool_options) do
        invoke_direct(env, options, plan, dial_url, pool_tag, lease)
      end
    else
      {:error, :einval} -> {:error, :invalid_public_address}
      error -> error
    end
  end

  defp invoke_direct(env, options, plan, dial_url, tag, lease) do
    # A public request cannot replace the admitted TCP destination with a Unix
    # socket or a caller-supplied pool tag. Trusted requests keep stock Finch.
    options = options |> Keyword.delete(:unix_socket) |> Keyword.put(:pool_tag, tag)

    request = %{
      env
      | url: dial_url,
        headers: plan.headers,
        opts: Keyword.put(env.opts, :adapter, options)
    }

    streaming = options[:response] == :stream

    try do
      case call_ready(request, options, tag) do
        {:ok, response} when streaming ->
          body =
            Stream.transform(
              response.body,
              fn -> lease end,
              fn chunk, state -> {[chunk], state} end,
              &FinchPools.release/1
            )

          {:ok, %{response | url: env.url, body: body}}

        {:ok, response} ->
          FinchPools.release(lease)
          {:ok, %{response | url: env.url}}

        error ->
          FinchPools.release(lease)
          error
      end
    rescue
      error ->
        FinchPools.release(lease)
        reraise error, __STACKTRACE__
    catch
      kind, reason ->
        FinchPools.release(lease)
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  defp call_ready(request, options, tag) do
    name = Keyword.get(options, :name, MyFinch)
    pool = Finch.Pool.new(request.url, tag: tag)
    timeout = Keyword.get(options, :pool_timeout, 5_000)

    # Dynamically started HTTP/2 pools register after connecting. Finch's
    # default HTTP/1 pool configuration cannot establish their readiness.
    # Wait before dispatch, never retry a request that may have been sent.
    timeout = if timeout == :infinity, do: 5_000, else: timeout

    if is_integer(timeout) and timeout >= 0 do
      deadline = System.monotonic_time(:millisecond) + min(timeout, 5_000)

      with :ok <- await_pool(name, pool, deadline) do
        request_with_body_limit(request, options)
      end
    else
      {:error, :invalid_pool_timeout}
    end
  end

  defp request_with_body_limit(request, options) do
    case {Keyword.get(options, :response), Keyword.get(options, :max_body)} do
      {response, limit} when response != :stream and is_integer(limit) and limit >= 0 ->
        streamed_options = Keyword.put(options, :response, :stream)

        case Tesla.Adapter.Finch.call(request, streamed_options) do
          {:ok, response} ->
            with {:ok, body} <- collect_bounded_body(response.body, limit) do
              {:ok, %{response | body: body}}
            end

          error ->
            error
        end

      _ ->
        Tesla.Adapter.Finch.call(request, options)
    end
  end

  defp collect_bounded_body(body, maximum_bytes) do
    body
    |> Enum.reduce_while({:ok, 0, []}, fn
      chunk, {:ok, size, chunks} when is_binary(chunk) ->
        next_size = size + byte_size(chunk)

        if next_size <= maximum_bytes do
          {:cont, {:ok, next_size, [chunk | chunks]}}
        else
          {:halt, {:error, :body_too_large}}
        end

      _chunk, _state ->
        {:halt, {:error, :invalid_response_body}}
    end)
    |> case do
      {:ok, _size, chunks} -> {:ok, chunks |> Enum.reverse() |> IO.iodata_to_binary()}
      error -> error
    end
  end

  defp await_pool(name, pool, deadline) do
    case Finch.find_pool(name, pool) do
      {:ok, _pid} ->
        :ok

      :error ->
        remaining = deadline - System.monotonic_time(:millisecond)

        if remaining > 0 do
          Process.sleep(min(remaining, 10))
          await_pool(name, pool, deadline)
        else
          {:error, Finch.Error.exception(:pool_not_available)}
        end
    end
  end

  defp proxy(env, options) do
    # Mint's forward proxy cannot pin its origin and it has no SOCKS route.
    # Use the already guarded proxy transport, never a direct fallback. Keep
    # this explicit boundary so proxy and Tor semantics do not drift by adapter.
    options = options |> Keyword.put(:public_only, true) |> proxy_timeout()

    if options[:response] == :stream do
      options = options |> Keyword.put(:with_body, false) |> Keyword.put(:async, :once)

      with {:ok, options} <- Hackney.protect_options(options) do
        # Tesla's synchronous Hackney adapter drains the reference eagerly.
        # Keep only the small request-body conversion here; the shared final
        # guard still owns the actual destination, proxy and TLS admission.
        case raw_proxy_request(env, options) do
          {:ok, reference} -> open_proxy_stream(env, reference, options)
          {:error, _reason} = error -> error
        end
      end
    else
      Hackney.call(env, options)
    end
  end

  defp open_proxy_stream(env, reference, options) do
    timeout = Keyword.get(options, :recv_timeout, 15_000)

    deadline =
      if timeout == :infinity, do: :infinity, else: System.monotonic_time(:millisecond) + timeout

    case proxy_headers(reference, %{status: nil, headers: nil}, deadline) do
      {:ok, status, headers} ->
        headers =
          Enum.map(headers, fn {key, value} ->
            {String.downcase(to_string(key)), to_string(value)}
          end)

        {:ok, %{env | status: status, headers: headers, body: proxy_stream(reference, timeout)}}

      {:error, _reason} = error ->
        :hackney.close(reference)
        error
    end
  end

  defp proxy_headers(_reference, %{status: status, headers: headers}, _deadline)
       when is_integer(status) and is_list(headers), do: {:ok, status, headers}

  defp proxy_headers(reference, state, deadline) do
    remaining =
      if deadline == :infinity,
        do: :infinity,
        else: max(0, deadline - System.monotonic_time(:millisecond))

    receive do
      {:hackney_response, ^reference, {:status, status, _reason}} ->
        proxy_headers(reference, %{state | status: status}, deadline)

      {:hackney_response, ^reference, {:headers, headers}} ->
        proxy_headers(reference, %{state | headers: headers}, deadline)

      {:hackney_response, ^reference, {:error, reason}} ->
        {:error, reason}

      {:hackney_response, ^reference, :done} ->
        {:error, :incomplete_proxy_response}
    after
      remaining -> {:error, :timeout}
    end
  end

  defp raw_proxy_request(%{body: %Multipart{} = multipart} = env, options) do
    raw_proxy_request(
      %{
        env
        | body: Multipart.body(multipart),
          headers: env.headers ++ Multipart.headers(multipart)
      },
      options
    )
  end

  defp raw_proxy_request(%{body: %Stream{}} = env, options), do: upload_stream(env, options)

  defp raw_proxy_request(%{body: body} = env, options) when is_function(body),
    do: upload_stream(env, options)

  defp raw_proxy_request(env, options) do
    :hackney.request(env.method, Tesla.build_url(env), env.headers, env.body || ~c"", options)
  end

  defp upload_stream(env, options) do
    with {:ok, reference} <-
           :hackney.request(env.method, Tesla.build_url(env), env.headers, :stream, options) do
      try do
        sent =
          Enum.reduce_while(env.body, :ok, fn chunk, _state ->
            case :hackney.send_body(reference, chunk) do
              :ok -> {:cont, :ok}
              error -> {:halt, error}
            end
          end)

        with :ok <- sent,
             :ok <- :hackney.finish_send_body(reference),
             {:ok, _reference} = response <- :hackney.start_response(reference) do
          response
        else
          error ->
            :hackney.close(reference)
            error
        end
      rescue
        error ->
          :hackney.close(reference)
          reraise error, __STACKTRACE__
      catch
        kind, reason ->
          :hackney.close(reference)
          :erlang.raise(kind, reason, __STACKTRACE__)
      end
    end
  end

  defp proxy_timeout(options) do
    case Keyword.get(options, :receive_timeout) do
      timeout when is_integer(timeout) and timeout > 0 ->
        Keyword.put_new(options, :recv_timeout, timeout)

      :infinity ->
        Keyword.put_new(options, :recv_timeout, :infinity)

      _ ->
        options
    end
  end

  defp proxy_stream(reference, timeout) do
    Stream.resource(fn -> reference end, &proxy_chunk(&1, timeout), &:hackney.close/1)
  end

  defp proxy_chunk(reference, timeout) do
    :hackney.stream_next(reference)

    receive do
      {:hackney_response, ^reference, chunk} when is_binary(chunk) -> {[chunk], reference}
      {:hackney_response, ^reference, :done} -> {:halt, reference}
      {:hackney_response, ^reference, {:trailers, _headers}} -> proxy_chunk(reference, timeout)
      {:hackney_response, ^reference, {:error, reason}} -> raise Tesla.Error, reason: reason
    after
      timeout -> raise Tesla.Error, reason: :timeout
    end
  end
end

# end of finch.ex
