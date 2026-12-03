# Unfathomably remote request admission
# File: remote_cooldown.ex
# Purpose: Respect remote HTTP 429 and 503 responses across public requests.
# Responsibilities: Keep bounded origin cooldowns and preserve complete HTTP results.
# Does not select providers, change federation documents, or schedule retries.

defmodule Pleroma.HTTP.RemoteCooldown do
  alias Pleroma.HTTP.RetryAfter

  @state_key {__MODULE__, :origins}
  @cooldown_statuses [429, 503]
  @maximum_cooldown_seconds 3_600
  @maximum_header_bytes 128
  # Retain only refusing origins, with a fixed bound on node-local state.
  @maximum_origins 128

  # Search tasks exit after returning a page. Their refusal state must outlive
  # the task, so use one small node-local persistent term rather than task-owned
  # ETS. Update it only for refusals, under a local global lock. Already-started
  # requests can finish, but a late success must not erase a newer refusal.
  def request(url, fetch) when is_function(fetch, 0) do
    if remaining_seconds(url) > 0 do
      {:error, :provider_rate_limited}
    else
      case fetch.() do
        {:ok, %{status: status} = response} = result when status in @cooldown_statuses ->
          record_response(url, status, Map.get(response, :headers, []))
          result

        result ->
          result
      end
    end
  end

  def remaining_seconds(url, now \\ System.monotonic_time(:millisecond)) do
    case cooldown(url, now) do
      {_status, seconds} -> seconds
      nil -> 0
    end
  end

  def cooldown(url, now \\ System.monotonic_time(:millisecond))

  def cooldown(url, now) when is_integer(now) do
    case origin(url) do
      nil ->
        nil

      key ->
        state = :persistent_term.get(@state_key, %{})

        case Map.get(state, key) do
          %{expires_at: expires_at, status: status}
          when is_integer(expires_at) and status in @cooldown_statuses and expires_at > now ->
            {status, seconds_until(expires_at, now)}

          # Accept the previous in-memory representation while a release is
          # being replaced in a long-lived VM.
          expires_at when is_integer(expires_at) and expires_at > now ->
            {429, seconds_until(expires_at, now)}

          _ ->
            nil
        end
    end
  end

  def cooldown(_url, _now), do: nil

  def record(
        url,
        headers,
        now \\ System.monotonic_time(:millisecond),
        utc_now \\ DateTime.utc_now()
      ) do
    case origin(url) do
      nil ->
        :ignored

      key ->
        record_origin(key, 429, response_cooldown_seconds(headers, utc_now), now)
    end
  end

  def record_response(
        url,
        status,
        headers,
        now \\ System.monotonic_time(:millisecond),
        utc_now \\ DateTime.utc_now()
      )

  def record_response(url, status, headers, now, %DateTime{} = utc_now)
      when status in @cooldown_statuses and is_integer(now) do
    case origin(url) do
      nil ->
        :ignored

      key ->
        record_origin(key, status, response_cooldown_seconds(headers, utc_now), now)
    end
  end

  def record_response(_url, _status, _headers, _now, _utc_now), do: :ignored

  defp record_origin(key, status, seconds, now) do
    :global.trans(
      {@state_key, self()},
      fn ->
        state =
          @state_key
          |> :persistent_term.get(%{})
          |> Enum.filter(fn {_key, entry} -> entry_expiration(entry) > now end)
          |> Map.new()

        if Map.has_key?(state, key) or map_size(state) < @maximum_origins do
          expires_at = now + seconds * 1_000
          existing = Map.get(state, key)

          entry =
            if entry_expiration(existing) >= expires_at do
              existing
            else
              %{expires_at: expires_at, status: status}
            end

          :persistent_term.put(@state_key, Map.put(state, key, entry))
          :ok
        else
          :full
        end
      end,
      [node()]
    )
  end

  defp response_cooldown_seconds(headers, utc_now) when is_list(headers) do
    case header_value(headers, "retry-after") do
      value when is_binary(value) ->
        RetryAfter.seconds(headers, utc_now)

      nil ->
        case header_value(headers, "x-ratelimit-reset") do
          value when is_binary(value) ->
            parse_reset_seconds(value, utc_now)

          nil ->
            RetryAfter.seconds([], utc_now)
        end
    end
    |> min(@maximum_cooldown_seconds)
  end

  defp response_cooldown_seconds(_headers, utc_now), do: RetryAfter.seconds([], utc_now)

  defp header_value(headers, expected_name) do
    headers
    |> Enum.take(64)
    |> Enum.find_value(fn
      {name, value}
      when is_binary(name) and is_binary(value) and byte_size(name) <= @maximum_header_bytes and
             byte_size(value) <= @maximum_header_bytes ->
        if String.valid?(name) and String.downcase(name) == expected_name, do: value

      _ ->
        nil
    end)
  end

  defp parse_reset_seconds(value, %DateTime{} = utc_now)
       when byte_size(value) <= @maximum_header_bytes do
    if Regex.match?(~r/\A[0-9]+\z/, value) do
      reset_at = String.to_integer(value)
      now = DateTime.to_unix(utc_now)
      reset_at |> Kernel.-(now) |> bounded_cooldown_seconds()
    else
      RetryAfter.seconds([], utc_now)
    end
  rescue
    ArgumentError -> RetryAfter.seconds([], utc_now)
  end

  defp parse_reset_seconds(_value, utc_now), do: RetryAfter.seconds([], utc_now)

  defp bounded_cooldown_seconds(seconds) do
    seconds |> max(1) |> min(@maximum_cooldown_seconds)
  end

  defp seconds_until(expires_at, now), do: div(max(expires_at - now, 0) + 999, 1_000)

  defp entry_expiration(%{expires_at: expires_at}) when is_integer(expires_at), do: expires_at
  defp entry_expiration(expires_at) when is_integer(expires_at), do: expires_at
  defp entry_expiration(_entry), do: 0

  defp origin(url) when is_binary(url) and byte_size(url) <= 4_096 do
    with {:ok, %URI{scheme: scheme, host: host, port: port, userinfo: nil}} <- URI.new(url),
         true <- scheme in ["http", "https"],
         true <- is_binary(host) and host != "" and byte_size(host) <= 255 do
      {scheme, String.downcase(host), port || URI.default_port(scheme)}
    else
      _ -> nil
    end
  end

  defp origin(_url), do: nil
end

# end of remote_cooldown.ex
