# Project: Unfathomably request protection
# File: remote_follow_rate_limiter.ex
# Purpose: Bound remote-follow discovery work by trusted caller IP across nodes.
# Responsibilities: Validate caller IP, consult shared counter, return throttle response.
# Does not contain: Other endpoint limits or remote account lookup logic.
defmodule Pleroma.Web.Plugs.RemoteFollowRateLimiter do
  @moduledoc false
  @behaviour Plug

  import Plug.Conn

  alias Pleroma.Config
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Plugs.RateLimiter.SharedCounter

  @default_period_ms 60_000
  @default_limit 10

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    {period_ms, limit} = rate_limit()

    with {:ok, ip} <- trusted_ip(conn),
         {:ok, key_hash} <- caller_key(ip),
         {:ok, hits, expires_at} <- SharedCounter.increment(key_hash, period_ms, limit) do
      respond(conn, hits, expires_at, limit)
    else
      _error -> unavailable(conn)
    end
  end

  defp rate_limit do
    case Config.get([:rate_limit, :remote_follow], {@default_period_ms, @default_limit}) do
      {period_ms, limit}
      when is_integer(period_ms) and period_ms > 0 and is_integer(limit) and limit > 0 ->
        {period_ms, limit}

      _invalid ->
        {@default_period_ms, @default_limit}
    end
  end

  defp trusted_ip(%Plug.Conn{assigns: %{remote_ip_found: true}, remote_ip: ip}) do
    if valid_ip?(ip), do: {:ok, ip}, else: {:error, :invalid_ip}
  end

  defp trusted_ip(_conn), do: {:error, :untrusted_ip}

  defp valid_ip?(ip) when is_tuple(ip) and tuple_size(ip) in [4, 8] do
    max_value = if tuple_size(ip) == 4, do: 255, else: 65_535

    ip
    |> Tuple.to_list()
    |> Enum.all?(fn part -> is_integer(part) and part >= 0 and part <= max_value end)
  end

  defp valid_ip?(_ip), do: false

  defp caller_key(ip) do
    secret = Config.get([Endpoint, :secret_key_base])

    if is_binary(secret) and byte_size(secret) >= 32 do
      ip_text = ip |> :inet.ntoa() |> List.to_string()
      {:ok, :crypto.mac(:hmac, :sha256, secret, "remote-follow-rate-limit:" <> ip_text)}
    else
      {:error, :missing_cluster_secret}
    end
  rescue
    _error -> {:error, :invalid_ip}
  end

  defp respond(conn, hits, expires_at, limit) do
    remaining = max(limit - hits, 0)

    retry_after =
      max(div(DateTime.diff(expires_at, DateTime.utc_now(), :millisecond) + 999, 1000), 1)

    conn =
      conn
      |> put_resp_header("ratelimit-limit", Integer.to_string(limit))
      |> put_resp_header("ratelimit-remaining", Integer.to_string(remaining))
      |> put_resp_header("ratelimit-reset", Integer.to_string(retry_after))
      |> put_resp_header("cache-control", "private, no-store")

    if hits > limit do
      conn
      |> put_resp_header("retry-after", Integer.to_string(retry_after))
      |> send_resp(:too_many_requests, "Throttled")
      |> halt()
    else
      conn
    end
  end

  defp unavailable(conn) do
    conn
    |> put_resp_header("cache-control", "private, no-store")
    |> put_resp_header("retry-after", "1")
    |> send_resp(:service_unavailable, "Remote follow is temporarily unavailable")
    |> halt()
  end
end

# End of remote_follow_rate_limiter.ex
