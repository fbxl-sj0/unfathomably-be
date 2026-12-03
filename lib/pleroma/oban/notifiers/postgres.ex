# Project: Unfathomably queue diagnostics
# File: lib/pleroma/oban/notifiers/postgres.ex
# Purpose: Observe SQL subscription failures without replacing Oban's queue engine.
# Responsibilities: Preserve synchronous callbacks and report bounded SQLSTATEs.
# Does not log SQL, change delivery guarantees, retry queries or own the Repo.

defmodule Pleroma.Oban.Notifiers.Postgres do
  @moduledoc """
  Instrument the locked Oban PostgreSQL notifier's subscription result boundary.

  Oban's listener calls are synchronous. Successful connected operations reply
  after Postgrex finishes the query; disconnected registration is replayed on
  reconnect. Keep that contract and the upstream nonthrowing result behavior.
  SQL errors must nevertheless be observable instead of silently disappearing.

  The application stops Oban before Repo. Within Oban, queue watchmen drain
  active work before producers stop, and the notifier stops last. Its dedicated
  PostgreSQL connection releases subscriptions when the process closes.
  """

  @behaviour Oban.Notifier

  alias Oban.Notifiers.Postgres, as: Upstream
  alias Postgrex.SimpleConnection

  require Logger

  @impl Oban.Notifier
  def start_link(opts) do
    name = Keyword.fetch!(opts, :name)
    conf = Keyword.fetch!(opts, :conf)

    connection_opts =
      conf
      |> Oban.Repo.config()
      |> Keyword.put(:name, name)
      |> Keyword.put_new(:auto_reconnect, true)
      |> Keyword.put_new(:sync_connect, false)

    SimpleConnection.start_link(__MODULE__, struct!(Upstream, conf: conf), connection_opts)
  end

  @impl Oban.Notifier
  defdelegate listen(server, channels), to: Upstream

  @impl Oban.Notifier
  defdelegate unlisten(server, channels), to: Upstream

  # notify/3 serves both the wire callback and the public notifier callback.
  @impl true
  defdelegate notify(server_or_channel, channel_or_payload, payload_or_state), to: Upstream

  # As in upstream, declare only Oban.Notifier: notify/3 also serves
  # SimpleConnection, whose argument contract differs from the public callback.
  defdelegate init(state), to: Upstream

  defdelegate handle_connect(state), to: Upstream

  defdelegate handle_disconnect(state), to: Upstream

  defdelegate handle_call(message, from, state), to: Upstream

  defdelegate handle_info(message, state), to: Upstream

  def handle_result(%Postgrex.Error{} = error, state) do
    code = sqlstate(error)

    Logger.warning("Oban PostgreSQL subscription command failed (SQLSTATE #{code})")

    :telemetry.execute(
      [:pleroma, :oban, :notifier, :query, :exception],
      %{count: 1},
      %{sqlstate: code, pending_call: not is_nil(state.from)}
    )

    Upstream.handle_result(error, state)
  end

  def handle_result(result, state), do: Upstream.handle_result(result, state)

  # SQLSTATE is exactly five characters. Never include the SQL, server detail,
  # credentials or notification payload in logs or telemetry metadata.
  defp sqlstate(%Postgrex.Error{postgres: %{pg_code: code}}) when is_binary(code) do
    if Regex.match?(~r/\A[0-9A-Z]{5}\z/, code), do: code, else: "unknown"
  end

  defp sqlstate(_error), do: "unknown"
end

# end of lib/pleroma/oban/notifiers/postgres.ex
