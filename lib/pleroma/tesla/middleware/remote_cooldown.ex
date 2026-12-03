# Project: Unfathomably remote communications
# File: remote_cooldown.ex
# Purpose: Respect one peer refusal across all public communication paths.
# Responsibilities: Admit requests and record bounded per-origin HTTP 429/503 state.
# Does not retry requests, interpret activity payloads or retain response bodies.
defmodule Pleroma.Tesla.Middleware.RemoteCooldown do
  @moduledoc false
  @behaviour Tesla.Middleware

  alias Pleroma.HTTP.RemoteCooldown

  # This option is part of the local response, rather than an HTTP header
  # supplied by a peer. Preserve status and Retry-After for current callers.
  @cached_response_opt :remote_cooldown_hit

  def cached_response?(%Tesla.Env{status: status, opts: opts}) when status in [429, 503] do
    Keyword.get(opts, @cached_response_opt, false) == true
  end

  def cached_response?(_response), do: false

  @impl Tesla.Middleware
  def call(env, next, _options) do
    case RemoteCooldown.cooldown(env.url) do
      {status, seconds} when seconds > 0 ->
        # Preserve the peer's refusal status for existing callers and their
        # durable retry handling. Do not issue another request during cooldown.
        {:ok,
         %{
           env
           | status: status,
             headers: [{"retry-after", Integer.to_string(seconds)}],
             body: "",
             opts: Keyword.put(env.opts, @cached_response_opt, true)
         }}

      _ ->
        observe(Tesla.run(env, next), env.url)
    end
  end

  defp observe({:ok, %{status: status} = response} = result, request_url)
       when status in [429, 503] do
    url = if is_binary(response.url) and response.url != "", do: response.url, else: request_url
    RemoteCooldown.record_response(url, status, response.headers)
    result
  end

  defp observe(result, _request_url), do: result
end

# end of remote_cooldown.ex
