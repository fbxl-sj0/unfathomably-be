# Unfathomably BE
# ----------------
#
# File: admin_alert_notifier.ex
#
# Purpose:
#   Convert a small allowlist of urgent OTP alarms into durable administrator
#   alert jobs.
#
# Responsibilities:
#   - subscribe safely to the Erlang alarm handler
#   - classify only alarms whose details are safe to disclose to administrators
#   - retry failed job insertion after temporary database outages
#   - issue a separately rate-limited recovery notice when an alarm clears
#
# This file intentionally does NOT send messages directly, forward arbitrary
# alarm descriptions, or decide which users are administrators.

defmodule Pleroma.AdminAlertNotifier do
  use GenServer

  require Logger

  alias Pleroma.Config
  alias Pleroma.Workers.AdminAlertWorker

  @default_retry_interval :timer.minutes(5)
  @minimum_retry_interval :timer.seconds(30)
  @maximum_retry_interval :timer.hours(1)

  defmodule Handler do
    @moduledoc false
    @behaviour :gen_event

    @impl true
    def init(owner), do: {:ok, owner}

    @impl true
    def handle_event({:set_alarm, _alarm} = event, owner) do
      send(owner, {:alarm_event, event})
      {:ok, owner}
    end

    def handle_event({:clear_alarm, _alarm_id} = event, owner) do
      send(owner, {:alarm_event, event})
      {:ok, owner}
    end

    def handle_event(_event, owner), do: {:ok, owner}

    @impl true
    def handle_call(_request, owner), do: {:ok, :ok, owner}

    @impl true
    def handle_info(_message, owner), do: {:ok, owner}

    @impl true
    def terminate(_reason, _owner), do: :ok

    @impl true
    def code_change(_old_version, owner, _extra), do: {:ok, owner}
  end

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Submits a supported critical alarm to the notifier without exposing the
  notifier process to callers.

  The alarm still passes through the same allowlist and durable rate limit as
  alarms received from OTP. Unknown alarms are deliberately ignored.
  """
  @spec notify(term(), term()) :: :ok | {:error, :not_running}
  def notify(alarm_id, details \\ []) do
    case Process.whereis(__MODULE__) do
      nil ->
        {:error, :not_running}

      pid ->
        send(pid, {:alarm_event, {:set_alarm, {alarm_id, details}}})
        :ok
    end
  end

  @doc """
  Queues a supported one-shot infrastructure event.

  Unlike an OTP alarm, an event has no recovery transition. This is used for
  authority changes such as a PostgreSQL writer or public proxy VIP moving.
  """
  @spec notify_event(term(), term()) ::
          :ok | {:error, :not_running | :unsupported_event}
  def notify_event(event_id, details \\ %{}) do
    case Process.whereis(__MODULE__) do
      nil ->
        {:error, :not_running}

      _pid ->
        try do
          GenServer.call(__MODULE__, {:notify_event, event_id, details}, 10_000)
        catch
          :exit, _reason -> {:error, :not_running}
        end
    end
  end

  @impl true
  def init(_opts) do
    if Config.get([__MODULE__, :enabled], true) do
      state = %{active: %{}, pending: %{}, retry_ref: nil, handler_installed: false}
      send(self(), :install_handler)
      {:ok, state}
    else
      :ignore
    end
  end

  @impl true
  def handle_info(:install_handler, state) do
    case install_handler() do
      :ok ->
        send(self(), :load_active_alarms)
        {:noreply, %{state | handler_installed: true}}

      {:error, reason} ->
        Logger.warning("Administrator alarm listener is unavailable: #{inspect(reason)}")
        {:noreply, schedule_retry(state)}
    end
  end

  def handle_info(:load_active_alarms, state) do
    state =
      alarm_handler_alarms()
      |> Enum.reduce(state, fn alarm, acc -> process_set_alarm(alarm, acc) end)

    {:noreply, state}
  end

  def handle_info({:alarm_event, {:set_alarm, alarm}}, state) do
    {:noreply, process_set_alarm(alarm, state)}
  end

  def handle_info({:alarm_event, {:clear_alarm, alarm_id}}, state) do
    {:noreply, process_clear_alarm(alarm_id, state)}
  end

  def handle_info(:retry_pending, state) do
    pending = state.pending
    state = %{state | pending: %{}, retry_ref: nil}

    state =
      Enum.reduce(pending, state, fn {_key, alert}, acc -> enqueue_alert(alert, acc) end)

    if state.handler_installed do
      {:noreply, state}
    else
      send(self(), :install_handler)
      {:noreply, state}
    end
  end

  def handle_info({:gen_event_EXIT, Handler, reason}, state) do
    Logger.error("Administrator alarm listener exited: #{inspect(reason)}")
    {:noreply, schedule_retry(%{state | handler_installed: false})}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def handle_call({:notify_event, event_id, details}, _from, state) do
    case alert_from_event(event_id, details) do
      nil -> {:reply, {:error, :unsupported_event}, state}
      alert -> {:reply, :ok, enqueue_alert(alert, state)}
    end
  end

  @impl true
  def terminate(_reason, %{handler_installed: true}) do
    try do
      :gen_event.delete_handler(:alarm_handler, Handler, :shutdown)
    catch
      :exit, _reason -> :ok
    end

    :ok
  end

  def terminate(_reason, _state), do: :ok

  defp install_handler do
    case Process.whereis(:alarm_handler) do
      nil ->
        {:error, :alarm_handler_not_running}

      _pid ->
        try do
          :gen_event.add_sup_handler(:alarm_handler, Handler, self())
        catch
          :exit, reason -> {:error, reason}
        end
    end
  end

  defp alarm_handler_alarms do
    try do
      :alarm_handler.get_alarms()
    catch
      :exit, reason ->
        Logger.warning("Could not read active OTP alarms: #{inspect(reason)}")
        []
    end
  end

  defp process_set_alarm(alarm, state) do
    case alert_from_alarm(alarm) do
      nil ->
        state

      {identity, alert} ->
        if Map.has_key?(state.active, identity) do
          state
        else
          state = %{state | active: Map.put(state.active, identity, alert)}
          enqueue_alert(alert, state)
        end
    end
  end

  defp process_clear_alarm(alarm_id, state) do
    identity = alarm_identity(alarm_id)

    case identity && Map.pop(state.active, identity) do
      nil ->
        state

      {nil, _active} ->
        state

      {alert, active} ->
        state = %{state | active: active}

        if Config.get([__MODULE__, :notify_recovery], true) do
          recovery =
            alert
            |> Map.put("state", "recovered")
            |> Map.put("occurred_at", now())

          enqueue_alert(recovery, state)
        else
          state
        end
    end
  end

  defp enqueue_alert(alert, state) do
    key = pending_key(alert)

    case safe_enqueue(alert) do
      {:ok, _job} ->
        %{state | pending: Map.delete(state.pending, key)}

      {:error, reason} ->
        Logger.error(
          "Could not queue administrator alert #{alert["alert_key"]}: #{inspect(reason)}"
        )

        state
        |> Map.put(:pending, Map.put(state.pending, key, alert))
        |> schedule_retry()
    end
  end

  defp safe_enqueue(alert) do
    AdminAlertWorker.enqueue(alert)
  rescue
    error -> {:error, error}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  defp schedule_retry(%{retry_ref: nil} = state) do
    retry_ref = Process.send_after(self(), :retry_pending, retry_interval())
    %{state | retry_ref: retry_ref}
  end

  defp schedule_retry(state), do: state

  defp pending_key(alert), do: {alert["fingerprint"], alert["node_id"], alert["state"]}

  defp alert_from_alarm({:system_memory_available_low, details}) do
    alert =
      base_alert("system_memory_available_low", "system_memory_available_low")
      |> Map.put("details", memory_details(details))

    {:system_memory_available_low, alert}
  end

  defp alert_from_alarm({:system_memory_high_watermark, _details}) do
    {:system_memory_high_watermark,
     base_alert("system_memory_high_watermark", "system_memory_high_watermark")}
  end

  defp alert_from_alarm({{:disk_almost_full, mount}, _details}) do
    mount = safe_mount(mount)
    fingerprint = "disk_almost_full:" <> mount

    alert =
      base_alert("disk_almost_full", fingerprint)
      |> Map.put("details", %{"mount" => mount})

    {{:disk_almost_full, mount}, alert}
  end

  defp alert_from_alarm({:disk_almost_full, details}) do
    mount = details |> detail(:mount) |> safe_mount()
    fingerprint = "disk_almost_full:" <> mount

    alert =
      base_alert("disk_almost_full", fingerprint)
      |> Map.put("details", %{"mount" => mount})

    {:disk_almost_full, alert}
  end

  defp alert_from_alarm({{:application_instance_unavailable, peer}, details}) do
    peer = safe_label(peer, 255)
    reason = safe_label(detail(details, :reason), 80)

    alert =
      base_alert(
        "application_instance_unavailable",
        "application_instance_unavailable:" <> peer
      )
      |> Map.put("details", %{"peer" => peer, "reason" => reason})

    {{:application_instance_unavailable, peer}, alert}
  end

  defp alert_from_alarm({:postgres_writer_unavailable, _details}) do
    {:postgres_writer_unavailable,
     base_alert("postgres_writer_unavailable", "postgres_writer_unavailable")
     |> Map.put("node_id", "database-cluster")}
  end

  defp alert_from_alarm({:postgres_writer_not_writable, _details}) do
    {:postgres_writer_not_writable,
     base_alert("postgres_writer_not_writable", "postgres_writer_not_writable")
     |> Map.put("node_id", "database-cluster")}
  end

  defp alert_from_alarm(_alarm), do: nil

  defp alarm_identity(:system_memory_available_low), do: :system_memory_available_low
  defp alarm_identity(:system_memory_high_watermark), do: :system_memory_high_watermark
  defp alarm_identity({:disk_almost_full, mount}), do: {:disk_almost_full, safe_mount(mount)}
  defp alarm_identity(:disk_almost_full), do: :disk_almost_full

  defp alarm_identity({:application_instance_unavailable, peer}) do
    {:application_instance_unavailable, safe_label(peer, 255)}
  end

  defp alarm_identity(:postgres_writer_unavailable), do: :postgres_writer_unavailable
  defp alarm_identity(:postgres_writer_not_writable), do: :postgres_writer_not_writable
  defp alarm_identity(_alarm_id), do: nil

  defp alert_from_event(:postgres_writer_changed, details) do
    previous = safe_label(detail(details, :previous), 160)
    current = safe_label(detail(details, :current), 160)

    base_alert(
      "postgres_writer_changed",
      "postgres_writer_changed:" <> fingerprint(previous <> ">" <> current)
    )
    |> Map.put("node_id", "database-cluster")
    |> Map.put("details", %{"previous" => previous, "current" => current})
  end

  defp alert_from_event(:public_proxy_owner_changed, details) do
    owner = safe_label(detail(details, :owner), 80)

    base_alert("public_proxy_owner_changed", "public_proxy_owner_changed:" <> owner)
    |> Map.put("node_id", "proxy-cluster")
    |> Map.put("details", %{"owner" => owner})
  end

  defp alert_from_event(:public_proxy_fault, details) do
    proxy = safe_label(detail(details, :proxy), 80)

    base_alert("public_proxy_fault", "public_proxy_fault:" <> proxy)
    |> Map.put("node_id", "proxy-cluster")
    |> Map.put("details", %{"proxy" => proxy})
  end

  defp alert_from_event(_event_id, _details), do: nil

  defp base_alert(alert_key, fingerprint) do
    %{
      "alert_key" => alert_key,
      "fingerprint" => fingerprint,
      "node_id" => Atom.to_string(node()),
      "state" => "active",
      "occurred_at" => now(),
      "details" => %{}
    }
  end

  defp memory_details(details) do
    [
      available_bytes: detail(details, :available_bytes),
      total_bytes: detail(details, :total_bytes),
      available_ratio: detail(details, :available_ratio),
      alarm_threshold: detail(details, :alarm_threshold),
      clear_threshold: detail(details, :clear_threshold)
    ]
    |> Enum.reduce(%{}, fn
      {_key, nil}, acc ->
        acc

      {key, value}, acc when is_integer(value) or is_float(value) ->
        Map.put(acc, Atom.to_string(key), value)

      {_key, _value}, acc ->
        acc
    end)
  end

  defp detail(details, key) when is_list(details) do
    if Keyword.keyword?(details), do: Keyword.get(details, key), else: nil
  end

  defp detail(details, key) when is_map(details) do
    Map.get(details, key) || Map.get(details, Atom.to_string(key))
  end

  defp detail(_details, _key), do: nil

  defp safe_mount(value) when is_binary(value) do
    value
    |> String.replace(~r/[\x00-\x1F\x7F]/u, "?")
    |> String.slice(0, 160)
    |> case do
      "" -> "unknown"
      mount -> mount
    end
  end

  defp safe_mount(value) when is_list(value) do
    if List.ascii_printable?(value), do: safe_mount(List.to_string(value)), else: "unknown"
  end

  defp safe_mount(_value), do: "unknown"

  defp safe_label(value, maximum_length) when is_atom(value) do
    value
    |> Atom.to_string()
    |> safe_label(maximum_length)
  end

  defp safe_label(value, maximum_length) when is_binary(value) do
    value
    |> String.replace(~r/[^A-Za-z0-9_.:@\/-]/u, "?")
    |> String.slice(0, maximum_length)
    |> case do
      "" -> "unknown"
      label -> label
    end
  end

  defp safe_label(_value, _maximum_length), do: "unknown"

  defp fingerprint(value) do
    :crypto.hash(:sha256, value)
    |> Base.encode16(case: :lower)
  end

  defp retry_interval do
    case Config.get([__MODULE__, :retry_interval], @default_retry_interval) do
      value when is_integer(value) ->
        value
        |> max(@minimum_retry_interval)
        |> min(@maximum_retry_interval)

      _value ->
        @default_retry_interval
    end
  end

  defp now do
    DateTime.utc_now()
    |> DateTime.truncate(:second)
    |> DateTime.to_iso8601()
  end
end

# end of admin_alert_notifier.ex
