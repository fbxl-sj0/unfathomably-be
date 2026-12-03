# Project: Unfathomably request protection
# File: shared_counter.ex
# Purpose: Atomically increment short-lived rate-limit counters in PostgreSQL.
# Responsibilities: Serialize counter updates across application nodes and cap stored hits.
# Does not contain: Caller identity parsing or HTTP response rendering.
defmodule Pleroma.Web.Plugs.RateLimiter.SharedCounter do
  @moduledoc false

  alias Pleroma.Repo

  @sql """
  INSERT INTO shared_rate_limit_counters (key_hash, hits, expires_at)
  VALUES (
    $1,
    1,
    statement_timestamp() + ($2::bigint * INTERVAL '1 millisecond')
  )
  ON CONFLICT (key_hash) DO UPDATE
  SET hits = CASE
        WHEN shared_rate_limit_counters.expires_at <= statement_timestamp() THEN 1
        ELSE LEAST(shared_rate_limit_counters.hits + 1, $3)
      END,
      expires_at = CASE
        WHEN shared_rate_limit_counters.expires_at <= statement_timestamp()
          THEN statement_timestamp() + ($2::bigint * INTERVAL '1 millisecond')
        ELSE shared_rate_limit_counters.expires_at
      END
  RETURNING hits, expires_at
  """

  @spec increment(binary(), pos_integer(), pos_integer()) ::
          {:ok, pos_integer(), DateTime.t()} | {:error, term()}
  def increment(key_hash, period_ms, limit)
      when is_binary(key_hash) and byte_size(key_hash) == 32 and is_integer(period_ms) and
             period_ms > 0 and is_integer(limit) and limit > 0 do
    case Repo.query(@sql, [key_hash, period_ms, limit + 1]) do
      {:ok, %{rows: [[hits, %DateTime{} = expires_at]]}} -> {:ok, hits, expires_at}
      {:ok, _unexpected} -> {:error, :unexpected_counter_result}
      {:error, reason} -> {:error, reason}
    end
  rescue
    error -> {:error, error}
  end

  def increment(_key_hash, _period_ms, _limit), do: {:error, :invalid_counter_arguments}
end

# End of shared_counter.ex
