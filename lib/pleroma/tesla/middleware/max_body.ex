# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: max_body.ex
# Purpose: Enforce adapter max_body limits on buffered HTTP responses.
# Responsibilities: Check declared and delivered response byte counts.
# Does not bound adapter peak memory or take ownership of response streams.

defmodule Pleroma.Tesla.Middleware.MaxBody do
  @moduledoc """
  Enforces the adapter `:max_body` option when a response body is buffered.

  Some adapters return a complete binary before middleware receives it. This
  middleware rejects an oversized Content-Length before handing the response to
  callers and checks the delivered body as a second guard. Streaming responses
  remain owned by their caller, which must enforce a limit while reading.
  """

  @behaviour Tesla.Middleware

  @impl Tesla.Middleware
  def call(%Tesla.Env{opts: opts} = env, next, _middleware_opts) do
    adapter_opts = Keyword.get(opts, :adapter, [])
    limit = if Keyword.keyword?(adapter_opts), do: Keyword.get(adapter_opts, :max_body), else: nil

    case limit do
      value when is_integer(value) and value >= 0 -> run(env, next, value)
      _ -> Tesla.run(env, next)
    end
  end

  defp run(env, next, limit) do
    with {:ok, response} <- Tesla.run(env, next),
         :ok <- check_response(response, limit) do
      {:ok, response}
    end
  end

  defp check_response(%Tesla.Env{body: body} = response, limit) when is_binary(body) do
    with :ok <- check_content_length(response, limit) do
      if byte_size(body) > limit, do: {:error, :body_too_large}, else: :ok
    end
  end

  # The caller owns a stream and its connection lease. Rejecting here could
  # strand that lease because this middleware has no stream handle to cancel.
  defp check_response(_response, _limit), do: :ok

  defp check_content_length(%Tesla.Env{method: :head}, _limit), do: :ok
  defp check_content_length(%Tesla.Env{status: status}, _limit) when status in [204, 304], do: :ok

  defp check_content_length(response, limit) do
    case Tesla.get_header(response, "content-length") do
      value when is_binary(value) ->
        case Integer.parse(value) do
          {length, ""} when length >= 0 and length > limit -> {:error, :body_too_large}
          _ -> :ok
        end

      _ ->
        :ok
    end
  end
end

# end of max_body.ex
