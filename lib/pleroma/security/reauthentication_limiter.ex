# Project: Unfathomably account security
# File: reauthentication_limiter.ex
# Purpose: Bound expensive sensitive-action proofs across application nodes.
# Responsibilities: Atomic shared budgets, database-clock expiry and bounded cleanup.
# Does not authenticate passwords, store credentials or revoke sessions.

defmodule Pleroma.Security.ReauthenticationLimiter do
  alias Pleroma.Config
  alias Pleroma.Repo

  @timeout 5_000
  @defaults [window_seconds: 60, session_limit: 10, account_limit: 40]

  @doc "Consumes one account and session allowance before expensive credential proof."
  def consume(user_id, session_id) when is_binary(user_id) and not is_nil(session_id) do
    with {:ok, window, session_limit, account_limit} <- limits() do
      # All routes share this namespace. Always lock the account first so two
      # sessions cannot acquire these rows in opposing orders. A denied session
      # rolls back both increments; denied traffic cannot exhaust another device.
      case Repo.transaction(
             fn ->
               charge(key(:account, user_id), window, account_limit)
               charge(key(:session, {user_id, session_id}), window, session_limit)
             end,
             timeout: @timeout
           ) do
        {:ok, :ok} -> :ok
        {:error, {:limited, seconds}} -> {:limited, seconds}
        {:error, _reason} -> {:error, :unavailable}
      end
    end
  rescue
    error in [Postgrex.Error, DBConnection.ConnectionError] ->
      # Keep credential material and SQL details out of security telemetry.
      :telemetry.execute(
        [:pleroma, :security, :reauthentication_limiter, :unavailable],
        %{count: 1},
        %{error_type: error.__struct__}
      )

      {:error, :unavailable}
  end

  def consume(_user_id, _session_id), do: {:error, :invalid_identity}

  defp limits do
    window = Config.get([:reauthentication_limit, :window_seconds], @defaults[:window_seconds])
    session = Config.get([:reauthentication_limit, :session_limit], @defaults[:session_limit])
    account = Config.get([:reauthentication_limit, :account_limit], @defaults[:account_limit])

    if is_integer(window) and window in 1..3_600 and
         is_integer(session) and session in 1..1_000 and
         is_integer(account) and account >= session and account <= 10_000 do
      {:ok, window, session, account}
    else
      {:error, :invalid_configuration}
    end
  end

  defp key(kind, identity) do
    :crypto.hash(:sha256, :erlang.term_to_binary({__MODULE__, kind, identity}))
  end

  defp charge(key, window, limit) do
    # The primary's clock, not either application's clock, owns each fixed
    # window. The row key is stable across windows, bounding retained state to
    # participating accounts/sessions rather than every individual request.
    result =
      Repo.query!(
        """
        INSERT INTO unfathomably_reauthentication_buckets AS bucket (key, attempts, expires_at)
        VALUES ($1, 1, statement_timestamp() + $2::integer * interval '1 second')
        ON CONFLICT (key) DO UPDATE SET
          attempts = CASE WHEN bucket.expires_at <= statement_timestamp()
            THEN 1 ELSE bucket.attempts + 1 END,
          expires_at = CASE WHEN bucket.expires_at <= statement_timestamp()
            THEN EXCLUDED.expires_at ELSE bucket.expires_at END
        WHERE bucket.expires_at <= statement_timestamp() OR bucket.attempts < $3::integer
        RETURNING attempts
        """,
        [key, window, limit],
        timeout: @timeout
      )

    if result.num_rows == 0 do
      %{rows: [[seconds]]} =
        Repo.query!(
          """
          SELECT greatest(1, ceil(extract(epoch FROM expires_at - statement_timestamp())))::integer
          FROM unfathomably_reauthentication_buckets WHERE key = $1
          """,
          [key],
          timeout: @timeout
        )

      Repo.rollback({:limited, seconds})
    end

    :ok
  end

  @doc "Deletes at most one indexed batch of expired counters without waiting on active proofs."
  def cleanup do
    %{num_rows: count} =
      Repo.query!(
        """
        WITH expired AS (
          SELECT key FROM unfathomably_reauthentication_buckets
          WHERE expires_at <= statement_timestamp()
          ORDER BY expires_at, key LIMIT 5000 FOR UPDATE SKIP LOCKED
        )
        DELETE FROM unfathomably_reauthentication_buckets AS bucket
        USING expired WHERE bucket.key = expired.key
        """,
        [],
        timeout: @timeout
      )

    count
  end
end

# end of reauthentication_limiter.ex
