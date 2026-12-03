# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: tesla/middleware/connection_pool.ex
# Own pooled request leases and bounded pre-response read recovery, not HTTP
# authorization, certificate policy, or retries after a response body escapes.

defmodule Pleroma.Tesla.Middleware.ConnectionPool do
  @moduledoc """
  Middleware to get/release connections from `Pleroma.Gun.ConnectionPool`
  """

  @behaviour Tesla.Middleware

  alias Pleroma.Gun.ConnectionPool
  alias Pleroma.HTTP.DocumentBudget

  @http2_upgrade_error {:stream_error, :protocol_error,
                        :"The upgrade header is not allowed. (RFC7540 8.1.2.2)"}

  @impl Tesla.Middleware
  def call(%Tesla.Env{opts: opts} = env, next, middleware_opts) do
    if opts[:adapter][:body_as] == :stream do
      {:error, :pooled_streaming_requires_chunks}
    else
      do_call(env, next, middleware_opts)
    end
  end

  defp do_call(%Tesla.Env{url: url, opts: opts} = env, next, middleware_opts) do
    uri = URI.parse(url)

    # Avoid leaking connections when the middleware is called twice
    # with body_as: :chunks. We assume only the middleware can set
    # opts[:adapter][:conn]
    cleanup_previous_request(env)

    case ConnectionPool.get_conn(uri, opts[:adapter]) do
      {:ok, conn_pid} ->
        tunnel = ConnectionPool.tunnel_ref(conn_pid)

        adapter_opts =
          opts[:adapter]
          |> Keyword.drop([:conn, :stream, :tunnel])
          |> Keyword.merge(conn: conn_pid, close_conn: false, tunnel: tunnel)

        opts = Keyword.put(opts, :adapter, adapter_opts)
        env = %{env | opts: opts}
        next = use_pool_adapter(next)

        case Tesla.run(env, next) do
          {:ok, env} ->
            finish_request(env, conn_pid, opts)

          {:error, {:gun_stream_error, {:stream_closed, _detail} = reason}} ->
            maybe_retry_closed_stream(env, next, middleware_opts, reason)

          {:error, {:gun_stream_error, {:goaway, :no_error, _detail} = reason}} ->
            maybe_retry_closed_stream(env, next, middleware_opts, reason)

          {:error, {:gun_stream_error, {:connection_closed_before_headers, reason}}} ->
            retry_closed_connection(env, next, middleware_opts, conn_pid, reason)

          {:error, {:gun_stream_error, @http2_upgrade_error}} ->
            retry_upgrade_error(env, next, middleware_opts)

          {:error, {:gun_stream_error, reason}} ->
            {:error, reason}

          err ->
            ConnectionPool.discard_conn(conn_pid)
            err
        end

      err ->
        err
    end
  end

  defp finish_request(env, conn_pid, opts) do
    if opts[:adapter][:body_as] == :chunks and chunk_client?(env.body) do
      {:ok, env}
    else
      # A following redirect can check out this route before Gun delivers its
      # disconnect event. Never pool a connection the response already closed.
      # Buffered bodies are complete here; streaming leases retain their owner.
      if closing_response?(env.headers),
        do: ConnectionPool.discard_conn(conn_pid),
        else: ConnectionPool.release_conn(conn_pid)

      {_, response} = pop_in(env.opts[:adapter][:conn])
      {:ok, response}
    end
  end

  defp closing_response?(headers) do
    Enum.any?(headers, fn
      {name, value} when is_binary(name) and is_binary(value) ->
        String.downcase(name) == "connection" and
          Enum.any?(String.split(value, ","), &(String.downcase(String.trim(&1)) == "close"))

      _ ->
        false
    end)
  end

  # The adapter has already cancelled this stream and released its checkout.
  # A graceful GOAWAY can retire a connection before it accepts this request.
  # No body has escaped to a streaming caller yet. Retry one empty GET/HEAD on
  # a new stream, not the entire connection: unrelated HTTP/2 streams may still
  # be healthy. Never replay writes, partial streamed bodies, or HTTP failures.
  defp maybe_retry_closed_stream(env, next, middleware_opts, reason) do
    if retryable_read?(env, middleware_opts) do
      retry_pooled_request(env, next, middleware_opts, [])
    else
      {:error, reason}
    end
  end

  # Gun reported that the connection closed before we received headers. A
  # buffered document read can try a new connection within its original
  # request budget. The old connection has already notified its streams.
  defp retry_closed_connection(
         %Tesla.Env{opts: opts} = env,
         next,
         middleware_opts,
         conn_pid,
         reason
       ) do
    if opts[:document_budget] && opts[:adapter][:body_as] in [nil, :plain] &&
         retryable_read?(env, middleware_opts) do
      with :ok <- charge_transport_retry(env) do
        ConnectionPool.discard_conn(conn_pid)
        retry_pooled_request(env, next, middleware_opts, [])
      end
    else
      {:error, reason}
    end
  end

  defp retryable_read?(env, middleware_opts) do
    env.method in [:get, :head] and env.body in [nil, ""] and
      Keyword.get(middleware_opts, :retry_closed_stream, true)
  end

  # Cowlib rejects connection-specific Upgrade on HTTP/2 per RFC 9113.
  # Some peers serve the same representation correctly via HTTP/1.1. Retry
  # only that error on an empty read, with the same address and TLS policy.
  # DocumentBudget's middleware is outside this pool, so charge the extra
  # physical request here without revisiting or resetting the document.
  defp retry_upgrade_error(env, next, middleware_opts) do
    adapter_opts = env.opts[:adapter]
    protocols = Keyword.get(adapter_opts, :protocols, [:http2, :http])

    if env.method in [:get, :head] and env.body in [nil, ""] and
         URI.parse(env.url).scheme == "https" and
         Keyword.get(middleware_opts, :retry_closed_stream, true) do
      with {:ok, http1} <- http1_protocols(protocols),
           :ok <- charge_transport_retry(env) do
        env
        |> retry_pooled_request(next, middleware_opts, protocols: http1)
        |> restore_protocols(adapter_opts)
      end
    else
      {:error, @http2_upgrade_error}
    end
  end

  defp http1_protocols(protocols) when is_list(protocols) do
    case Enum.find(protocols, &http1_protocol?/1) do
      nil -> {:error, @http2_upgrade_error}
      protocol -> {:ok, [protocol]}
    end
  end

  defp http1_protocols(_protocols), do: {:error, @http2_upgrade_error}

  defp http1_protocol?(:http), do: true
  defp http1_protocol?({:http, _options}), do: true
  defp http1_protocol?(_protocol), do: false

  defp charge_transport_retry(%Tesla.Env{url: url, opts: opts}) do
    case opts[:document_budget] do
      nil -> :ok
      budget -> DocumentBudget.request(budget, url)
    end
  end

  # Redirect middleware uses response options for the next hop. Restore the
  # caller's negotiation policy so an unrelated origin can still use HTTP/2.
  defp restore_protocols({:ok, response}, original_opts) do
    adapter_opts =
      case Keyword.fetch(original_opts, :protocols) do
        {:ok, protocols} -> Keyword.put(response.opts[:adapter], :protocols, protocols)
        :error -> Keyword.delete(response.opts[:adapter], :protocols)
      end

    {:ok, put_in(response.opts[:adapter], adapter_opts)}
  end

  defp restore_protocols(error, _original_opts), do: error

  defp retry_pooled_request(env, next, middleware_opts, adapter_overrides) do
    adapter_opts =
      env.opts[:adapter]
      |> Keyword.drop([:conn, :stream, :tunnel])
      |> Keyword.merge(adapter_overrides)

    retry_env = %{env | opts: Keyword.put(env.opts, :adapter, adapter_opts)}
    retry_opts = Keyword.put(middleware_opts, :retry_closed_stream, false)
    do_call(retry_env, next, retry_opts)
  end

  defp cleanup_previous_request(%Tesla.Env{
         body: %{pid: pid, stream: stream},
         opts: opts
       }) do
    if opts[:adapter][:conn], do: ConnectionPool.cancel_stream(pid, stream)
  end

  defp cleanup_previous_request(%Tesla.Env{opts: opts}) do
    conn = opts[:adapter][:conn]
    stream = opts[:adapter][:stream]

    cond do
      conn && stream -> ConnectionPool.cancel_stream(conn, stream)
      conn -> ConnectionPool.release_conn(conn)
      true -> :ok
    end
  end

  defp chunk_client?(%{pid: pid, stream: stream}) when is_pid(pid) and not is_nil(stream),
    do: true

  defp chunk_client?(_body), do: false

  defp use_pool_adapter(next) do
    List.update_at(next, -1, fn
      {Tesla.Adapter.Gun, function, args} -> {Pleroma.HTTP.Adapter.Gun, function, args}
      adapter -> adapter
    end)
  end
end

# end of tesla/middleware/connection_pool.ex
