# Unfathomably BE
# ----------------
#
# File: database_authority_monitor.ex
#
# Purpose:
#   Observe the PostgreSQL endpoint used by the application and report loss,
#   read-only authority, or an unexpected writer change.
#
# Responsibilities:
#   - poll the configured application Repo with a bounded query
#   - persist the last writable server identity on each application node
#   - set recoverable alarms for unavailable or non-writable database service
#   - emit one event when write authority moves between servers
#
# This file intentionally does NOT promote PostgreSQL, change DNS, perform
# fencing, or infer authority from a local standby that the application does
# not use.

defmodule Pleroma.DatabaseAuthorityMonitor do
  use GenServer

  require Logger

  alias Pleroma.AdminAlertNotifier
  alias Pleroma.Config
  alias Pleroma.HighAvailability
  alias Pleroma.Repo

  @identity_query """
  SELECT COALESCE(host(inet_server_addr()), 'local'),
         inet_server_port(),
         NOT pg_is_in_recovery(),
         current_setting('transaction_read_only') = 'off'
  """

  @default_check_interval :timer.seconds(30)
  @default_alarm_grace :timer.minutes(1)
  @default_query_timeout 5_000
  @default_identity_file "/var/lib/pleroma/postgres-writer.identity"
  @default_maintenance_file "/var/lib/pleroma/postgres-failover.maintenance"

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    if enabled?() do
      state = %{
        identity: read_identity(),
        role_alarm: false,
        role_failure_since: nil,
        unavailable_alarm: false,
        unavailable_since: nil
      }

      send(self(), :check)
      {:ok, state}
    else
      :ignore
    end
  end

  @impl true
  def handle_info(:check, state) do
    state =
      case observe_writer() do
        {:ok, identity, writable} ->
          state
          |> clear_unavailable_alarm()
          |> update_role_alarm(writable)
          |> observe_identity(identity, writable)

        {:error, _reason} ->
          update_unavailable_alarm(state)
      end

    Process.send_after(self(), :check, check_interval())
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp observe_writer do
    case Repo.query(@identity_query, [], timeout: query_timeout()) do
      {:ok, %{rows: [[host, port, primary, writable]]}}
      when is_binary(host) and is_integer(port) ->
        {:ok, "#{host}:#{port}", primary and writable}

      {:ok, _result} ->
        {:error, :unexpected_database_identity}

      {:error, reason} ->
        {:error, reason}
    end
  rescue
    error -> {:error, error}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  defp observe_identity(state, _identity, false), do: state

  defp observe_identity(%{identity: nil} = state, identity, true) do
    persist_and_remember(state, identity)
  end

  defp observe_identity(%{identity: identity} = state, identity, true), do: state

  defp observe_identity(state, identity, true) do
    if maintenance?() do
      Logger.info("Recorded planned PostgreSQL writer change to #{identity}")
      persist_and_remember(state, identity)
    else
      case AdminAlertNotifier.notify_event(:postgres_writer_changed, %{
             previous: state.identity,
             current: identity
           }) do
        :ok ->
          Logger.warning("PostgreSQL writer changed from #{state.identity} to #{identity}")
          persist_and_remember(state, identity)

        {:error, reason} ->
          Logger.error("Could not queue PostgreSQL writer-change alert: #{inspect(reason)}")
          state
      end
    end
  end

  defp update_unavailable_alarm(state) do
    now = System.monotonic_time(:millisecond)
    unavailable_since = state.unavailable_since || now
    state = %{state | unavailable_since: unavailable_since}

    if not state.unavailable_alarm and now - unavailable_since >= alarm_grace() do
      :alarm_handler.set_alarm({:postgres_writer_unavailable, []})
      %{state | unavailable_alarm: true}
    else
      state
    end
  end

  defp clear_unavailable_alarm(%{unavailable_alarm: true} = state) do
    :alarm_handler.clear_alarm(:postgres_writer_unavailable)
    %{state | unavailable_alarm: false, unavailable_since: nil}
  end

  defp clear_unavailable_alarm(state), do: %{state | unavailable_since: nil}

  defp update_role_alarm(state, true) do
    if state.role_alarm do
      :alarm_handler.clear_alarm(:postgres_writer_not_writable)
    end

    %{state | role_alarm: false, role_failure_since: nil}
  end

  defp update_role_alarm(state, false) do
    now = System.monotonic_time(:millisecond)
    role_failure_since = state.role_failure_since || now
    state = %{state | role_failure_since: role_failure_since}

    if not state.role_alarm and now - role_failure_since >= alarm_grace() do
      :alarm_handler.set_alarm({:postgres_writer_not_writable, []})
      %{state | role_alarm: true}
    else
      state
    end
  end

  defp persist_and_remember(state, identity) do
    case write_identity(identity) do
      :ok ->
        %{state | identity: identity}

      {:error, reason} ->
        Logger.error("Could not persist PostgreSQL writer identity: #{inspect(reason)}")
        %{state | identity: identity}
    end
  end

  defp read_identity do
    case File.read(identity_file()) do
      {:ok, identity} ->
        identity = String.trim(identity)
        if valid_identity?(identity), do: identity, else: nil

      {:error, _reason} ->
        nil
    end
  end

  defp write_identity(identity) do
    path = identity_file()
    directory = Path.dirname(path)
    temporary = path <> ".#{System.unique_integer([:positive])}.tmp"

    with true <- valid_identity?(identity),
         :ok <- File.mkdir_p(directory),
         :ok <- File.write(temporary, identity <> "\n", [:exclusive]),
         :ok <- File.chmod(temporary, 0o600),
         :ok <- File.rename(temporary, path) do
      :ok
    else
      false ->
        {:error, :invalid_identity}

      error ->
        File.rm(temporary)
        error
    end
  end

  defp valid_identity?(identity) do
    is_binary(identity) and byte_size(identity) in 3..160 and
      Regex.match?(~r/^[A-Za-z0-9_.:\[\]-]+$/, identity)
  end

  defp maintenance?, do: File.exists?(maintenance_file())

  defp enabled? do
    Config.get(
      [__MODULE__, :enabled],
      Config.get([HighAvailability, :enabled], false)
    )
  end

  defp identity_file, do: path_config(:identity_file, @default_identity_file)
  defp maintenance_file, do: path_config(:maintenance_file, @default_maintenance_file)

  defp path_config(key, default) do
    case Config.get([__MODULE__, key], default) do
      path when is_binary(path) and byte_size(path) > 0 -> path
      _path -> default
    end
  end

  defp check_interval, do: positive_config(:check_interval, @default_check_interval, 5_000)
  defp alarm_grace, do: positive_config(:alarm_grace, @default_alarm_grace, 10_000)
  defp query_timeout, do: positive_config(:query_timeout, @default_query_timeout, 500)

  defp positive_config(key, default, minimum) do
    case Config.get([__MODULE__, key], default) do
      value when is_integer(value) and value >= minimum -> value
      _value -> default
    end
  end
end

# end of database_authority_monitor.ex
