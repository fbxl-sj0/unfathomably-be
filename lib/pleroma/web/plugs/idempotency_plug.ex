# Project: Unfathomably API request handling
# File: idempotency_plug.ex
# Purpose: Serialize retries and replay responses within their request scope.
# Responsibilities: Key locking, response eligibility, cache scope and replay.
# Controller authorization and write transactions belong to downstream code.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.IdempotencyPlug do
  import Phoenix.Controller, only: [json: 2]
  import Plug.Conn

  @behaviour Plug

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)
  @lock_retry_interval 25
  @lock_wait_timeout :timer.seconds(30)

  # One short RPC round, with a body cap to bound transfer and cache memory.
  @peer_timeout 500
  @maximum_peer_response_bytes 256 * 1024

  @impl true
  def init(opts), do: opts

  # Sending idempotency keys in `GET` and `DELETE` requests has no effect
  # and should be avoided, as these requests are idempotent by definition.

  @impl true
  def call(%{method: method} = conn, _) when method in ["POST", "PUT", "PATCH"] do
    case get_req_header(conn, "idempotency-key") do
      [key] -> process_request(conn, key)
      _ -> conn
    end
  end

  def call(conn, _), do: conn

  def process_request(conn, key) do
    cache_key = scoped_cache_key(conn, key)

    case acquire_lock(cache_key) do
      {:ok, lock} ->
        process_locked_request(conn, key, cache_key, lock)

      {:error, :timeout} ->
        render_error(conn, "An identical request is still being processed", :conflict)
    end
  end

  defp process_locked_request(conn, key, cache_key, lock) do
    case @cachex.get(:idempotency_cache, cache_key) do
      {:ok, nil} ->
        cache_response(conn, key, cache_key, lock)

      {:ok, record} ->
        release_lock(lock)
        send_cached(conn, key, record)

      {atom, message} when atom in [:ignore, :error] ->
        release_lock(lock)
        render_error(conn, message)
    end
  end

  defp cache_response(conn, key, cache_key, lock) do
    register_before_send(conn, fn conn ->
      try do
        if cacheable?(conn), do: store_response(conn, key, cache_key, lock), else: conn
      after
        release_lock(lock)
      end
    end)
  end

  # Response headers are final here. A controller can also opt out explicitly
  # for a response that must not be replayed even when no cache policy is set.
  defp cacheable?(%{private: %{skip_idempotency_cache: true}}), do: false

  defp cacheable?(conn) do
    conn
    |> get_resp_header("cache-control")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.all?(fn directive ->
      directive |> String.trim() |> String.downcase() != "no-store"
    end)
  end

  defp store_response(conn, key, cache_key, {_lock_id, nodes}) do
    request_id = List.first(get_resp_header(conn, "x-request-id")) || ""
    content_type = get_content_type(conn)
    record = {request_id, content_type, conn.status, conn.resp_body}

    case @cachex.put(:idempotency_cache, cache_key, record) do
      {:ok, _} ->
        share_status_response(nodes -- [node()], cache_key, record)

        conn
        |> put_resp_header("idempotency-key", key)
        |> put_resp_header("x-original-request-id", request_id)

      _ ->
        conn
    end
  end

  defp share_status_response([], _cache_key, _record), do: :ok

  defp share_status_response(peers, cache_key, record) do
    if shareable_response?(cache_key, record) do
      # Hold the request lock until connected peers have had a chance to
      # store the completed response. The receiver never acquires that lock.
      :rpc.multicall(peers, __MODULE__, :store_peer_response, [cache_key, record], @peer_timeout)
    end

    :ok
  end

  @doc false
  def store_peer_response(cache_key, record) do
    if shareable_response?(cache_key, record) do
      # A peer can finish an RPC after its caller's deadline. Preserve any
      # response this cache has already recorded for the request.
      @cachex.get_and_update(:idempotency_cache, cache_key, fn
        nil -> {:commit, record}
        existing -> {:ignore, existing}
      end)
    else
      {:error, :unsupported_peer_response}
    end
  end

  defp shareable_response?(
         {{:token, token_id, scopes, owner}, "POST", "/api/v1/statuses", key},
         {request_id, content_type, status, body}
       )
       when not is_nil(token_id) and is_list(scopes) and not is_nil(owner) and is_binary(key) and
              is_binary(request_id) and is_binary(content_type) and status in 200..299 do
    IO.iodata_length(body) <= @maximum_peer_response_bytes
  rescue
    ArgumentError -> false
  end

  defp shareable_response?(_cache_key, _record), do: false

  defp send_cached(conn, key, record) do
    {request_id, content_type, status, body} = record

    conn
    |> put_resp_header("idempotency-key", key)
    |> put_resp_header("idempotent-replayed", "true")
    |> put_resp_header("x-original-request-id", request_id)
    |> put_resp_content_type(content_type)
    |> send_resp(status, body)
    |> halt()
  end

  defp render_error(conn, message, status \\ :unprocessable_entity) do
    conn
    |> put_status(status)
    |> json(%{error: message})
    |> halt()
  end

  defp get_content_type(conn) do
    content_type =
      List.first(get_resp_header(conn, "content-type")) || "application/octet-stream"

    if String.contains?(content_type, ";") do
      content_type
      |> String.split(";")
      |> hd()
    else
      content_type
    end
  end

  defp scoped_cache_key(conn, key) do
    {request_identity(conn), conn.method, conn.request_path, key}
  end

  # Replay runs before controller-specific OAuth checks. Keep cache entries
  # tied to the authenticated credential and the scopes present at that check.
  defp request_identity(%{assigns: %{token: %{id: token_id, scopes: scopes}}} = conn)
       when not is_nil(token_id) and is_list(scopes) do
    {:token, token_id, Enum.sort(scopes), conn.assigns[:user] && conn.assigns.user.id}
  end

  defp request_identity(%{assigns: %{user: %{id: id}}}) when not is_nil(id), do: {:user, id}

  defp request_identity(%{assigns: %{token: %{id: id}}}) when not is_nil(id),
    do: {:token, id}

  defp request_identity(%{remote_ip: remote_ip}), do: {:anonymous, remote_ip}

  defp acquire_lock(cache_key) do
    nodes = Enum.uniq([node() | Node.list()])
    lock_id = {{__MODULE__, cache_key}, self()}
    deadline = System.monotonic_time(:millisecond) + @lock_wait_timeout

    acquire_lock(lock_id, nodes, deadline)
  end

  defp acquire_lock(lock_id, nodes, deadline) do
    if :global.set_lock(lock_id, nodes, 0) do
      {:ok, {lock_id, nodes}}
    else
      if System.monotonic_time(:millisecond) < deadline do
        Process.sleep(@lock_retry_interval)
        acquire_lock(lock_id, nodes, deadline)
      else
        {:error, :timeout}
      end
    end
  end

  defp release_lock({lock_id, nodes}) do
    :global.del_lock(lock_id, nodes)
    :ok
  end
end

# end of idempotency_plug.ex
