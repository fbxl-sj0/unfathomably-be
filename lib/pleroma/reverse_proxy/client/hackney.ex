# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably media proxy
# File: reverse_proxy/client/hackney.ex
# Purpose: Adapt Hackney responses to the reverse proxy client contract.
# Responsibilities: Guard destinations, follow checked redirects and release refs.
# Does not construct downstream responses or retry arbitrary request failures.

defmodule Pleroma.ReverseProxy.Client.Hackney do
  @behaviour Pleroma.ReverseProxy.Client

  alias Pleroma.HTTP.Adapter.Hackney, as: ProtectedHackney

  require Logger

  @redirect_statuses [301, 302, 303, 307, 308]
  @max_redirects 6

  @impl true
  def request(method, url, headers, body, opts \\ []) do
    if allowed_url?(url, opts) do
      request_allowed(method, url, headers, body, opts)
    else
      {:error, :private_network_address}
    end
  end

  defp request_allowed(method, url, headers, body, opts) do
    if Keyword.get(opts, :follow_redirect, false) do
      request_follow_redirect(method, url, headers, body, opts, @max_redirects)
    else
      protected_request(method, url, headers, body, opts)
    end
  end

  defp request_checked(method, url, headers, body, opts) do
    if allowed_url?(url, opts) do
      protected_request(method, url, headers, body, opts)
    else
      {:error, :private_network_address}
    end
  end

  defp protected_request(method, url, headers, body, opts) do
    with {:ok, options} <- ProtectedHackney.protect_options(opts) do
      case :hackney.request(method, url, headers, body, options) do
        {:ok, status, response_headers, ref} ->
          {:ok, status, response_headers, build_client(ref, method, status, options)}

        response ->
          response
      end
    end
  end

  defp allowed_url?(url, opts) do
    not Keyword.get(opts, :public_only, false) or Pleroma.HTTP.PublicAddress.public_url?(url)
  end

  @impl true
  def stream_body(%{released: true}), do: :done

  def stream_body(%{ref: ref}), do: stream_body(ref)

  def stream_body(:done), do: :done

  def stream_body(body) when is_binary(body), do: {:ok, body, :done}

  def stream_body(ref) do
    case :hackney.stream_body(ref) do
      :done -> :done
      {:ok, data} -> {:ok, data, ref}
      {:error, error} -> {:error, error}
    end
  end

  @impl true
  def close(%{released: true}), do: :ok

  def close(%{ref: ref}), do: close(ref)

  # Small responses can be returned as buffered bytes rather than an open
  # Hackney request. These and our completed-stream sentinel own no socket.
  def close(ref) when is_binary(ref) or ref == :done, do: :ok

  def close(ref), do: :hackney.close(ref)

  defp build_client(ref, _method, _status, _opts) when is_binary(ref) or ref == :done,
    do: ref

  defp build_client(ref, method, status, opts) do
    client = %{ref: ref}

    if released?(method, status) and pooled?(opts) do
      flush_responses(ref)
      Map.put(client, :released, true)
    else
      client
    end
  end

  defp released?(method, _status) when method in [:head, :HEAD, "head", "HEAD"], do: true
  defp released?(_method, status) when status in [204, 304], do: true
  defp released?(_method, _status), do: false

  # Hackney checks a direct pooled connection back in as soon as it parses the
  # headers of a bodyless response. Proxy tunnels and disabled pools stay owned
  # by this caller until close/1 runs.
  defp pooled?(opts) do
    Keyword.get(opts, :proxy) in [nil, false] and use_pool?(Keyword.get(opts, :pool))
  end

  defp use_pool?(false), do: false
  defp use_pool?(nil), do: Application.get_env(:hackney, :use_default_pool, true)
  defp use_pool?(_pool_name), do: true

  defp flush_responses(ref) do
    receive do
      {:hackney_response, ^ref, _message} -> flush_responses(ref)
    after
      0 -> :ok
    end
  end

  defp request_follow_redirect(method, url, headers, body, opts, redirects_left) do
    opts =
      opts
      |> Keyword.put(:follow_redirect, false)
      |> Keyword.put_new(:path_encode_fun, &URI.encode/1)

    case request_checked(method, url, headers, body, opts) do
      {:ok, status, response_headers, ref} = response
      when status in @redirect_statuses and redirects_left > 0 ->
        case redirect_location(url, response_headers) do
          nil ->
            response

          location ->
            # We transfer ownership only of the final response to the caller.
            # Release each intermediate stream before opening its successor,
            # including when the next URL fails the public-address check.
            close(ref)
            Logger.debug("handling redirect #{url} -> #{location}")
            request_follow_redirect(method, location, headers, body, opts, redirects_left - 1)
        end

      {:ok, status, response_headers, _ref} = response when status in @redirect_statuses ->
        if redirect_location(url, response_headers) do
          Logger.debug("redirect limit was reached while handling #{url}")
        end

        response

      other ->
        other
    end
  end

  defp redirect_location(url, headers) do
    headers
    |> Enum.find_value(fn
      {name, value} when is_binary(name) and is_binary(value) ->
        if String.downcase(name) == "location", do: value

      _ ->
        nil
    end)
    |> case do
      nil -> nil
      location -> URI.merge(url, location) |> URI.to_string()
    end
  end
end

# end of reverse_proxy/client/hackney.ex
