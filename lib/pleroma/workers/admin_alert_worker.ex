# Unfathomably BE
# ----------------
#
# File: workers/admin_alert_worker.ex
#
# Purpose:
#   Deliver urgent instance-health alerts as private chat messages to active
#   local administrators.
#
# Responsibilities:
#   - enforce a persistent per-condition, per-node delivery cooldown
#   - create and reuse a hidden local service actor
#   - render bounded messages from a strict alert allowlist
#   - deliver idempotently to every active local administrator
#
# This file intentionally does NOT ingest arbitrary log messages, contact
# moderators, or federate health details to remote accounts.

defmodule Pleroma.Workers.AdminAlertWorker do
  use Oban.Worker, queue: :background, max_attempts: 5

  require Logger

  alias Pleroma.Config
  alias Pleroma.Notification
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Endpoint

  @default_cooldown_seconds 86_400
  @minimum_cooldown_seconds 3_600
  @maximum_cooldown_seconds 604_800
  @maximum_message_length 2_000
  @sender_nickname "internal.admin_alerts"
  @alert_keys ~w(
    system_memory_available_low
    system_memory_high_watermark
    disk_almost_full
    application_instance_unavailable
    postgres_writer_unavailable
    postgres_writer_not_writable
    postgres_writer_changed
    public_proxy_owner_changed
    public_proxy_fault
  )
  @alert_states ~w(active recovered)

  @spec enqueue(map()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(
        %{
          "alert_key" => alert_key,
          "fingerprint" => fingerprint,
          "node_id" => node_id,
          "state" => state
        } = alert
      )
      when alert_key in @alert_keys and is_binary(fingerprint) and is_binary(node_id) and
             state in @alert_states do
    alert
    |> new(
      unique: [
        period: cooldown_seconds(),
        states: Oban.Job.states(),
        keys: [:fingerprint, :node_id, :state]
      ]
    )
    |> Oban.insert()
  end

  def enqueue(_alert), do: {:error, :invalid_alert}

  @impl Oban.Worker
  def perform(%Job{
        id: job_id,
        args:
          %{
            "alert_key" => alert_key,
            "fingerprint" => fingerprint,
            "node_id" => node_id,
            "state" => state
          } = args
      })
      when alert_key in @alert_keys and is_binary(fingerprint) and is_binary(node_id) and
             state in @alert_states do
    admins = active_local_admins()

    # An undeliverable alert must not provision or repair a service identity.
    # This also avoids unnecessary competing inserts during admin-less startup.
    with [_admin | _rest] <- admins,
         %User{} = sender <- service_actor(),
         :ok <- deliver(admins, sender, render_message(args), job_id, args) do
      Logger.info(
        "Delivered administrator #{state} alert #{alert_key} for #{sanitize(node_id, 160)}"
      )

      :ok
    else
      nil ->
        Logger.error("Could not create the internal administrator alert actor")
        {:error, :alert_actor_unavailable}

      [] ->
        Logger.error("Critical instance alert has no active local administrator recipient")
        {:cancel, :no_active_local_administrators}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def perform(%Job{}), do: {:cancel, :invalid_alert}

  defp active_local_admins do
    User.all_superusers()
    |> Enum.filter(fn user -> user.local and user.is_active and user.is_admin end)
  end

  defp service_actor do
    ap_id = String.trim_trailing(Endpoint.url(), "/") <> "/internal/admin-alerts"
    User.get_or_create_service_actor_by_ap_id(ap_id, @sender_nickname)
  end

  defp deliver(admins, sender, message, job_id, args) do
    failures =
      Enum.reduce(admins, [], fn admin, failures ->
        opts = [
          local: true,
          idempotency_key: idempotency_key(job_id, admin.id, args)
        ]

        case CommonAPI.post_chat_message(sender, admin, message, opts) do
          {:ok, activity} ->
            # Invisible service actors do not pass the ordinary notification
            # filter. Persist only this administrator's private alert, and
            # stream it only on first insertion so job retries stay quiet.
            case Notification.persist_notification(
                   activity,
                   admin,
                   "pleroma:chat_mention",
                   seen: false
                 ) do
              {:created, notification} ->
                Notification.stream(notification)
                failures

              {:existing, _notification} ->
                failures
            end

          failure ->
            Logger.error(
              "Administrator alert delivery failed for user #{admin.id}: #{inspect(failure)}"
            )

            [admin.id | failures]
        end
      end)

    case failures do
      [] -> :ok
      _failures -> {:error, :administrator_alert_delivery_failed}
    end
  end

  defp idempotency_key(job_id, admin_id, args) do
    basis =
      [
        job_id || args["occurred_at"],
        admin_id,
        args["fingerprint"],
        args["node_id"],
        args["state"]
      ]
      |> Enum.map_join(":", &to_string/1)

    :crypto.hash(:sha256, basis)
    |> Base.encode16(case: :lower)
  end

  defp render_message(args) do
    state = args["state"]
    alert_key = args["alert_key"]
    details = args["details"] || %{}

    heading = if state == "active", do: "CRITICAL INSTANCE ALERT", else: "INSTANCE RECOVERY"

    lines = [
      heading,
      "",
      summary(alert_key, state),
      "Node: #{sanitize(args["node_id"], 160)}",
      "Observed: #{sanitize(args["occurred_at"], 80)}"
    ]

    (lines ++ detail_lines(alert_key, details))
    |> Enum.join("\n")
    |> String.slice(0, @maximum_message_length)
  end

  defp summary("system_memory_available_low", "active") do
    "Available system memory has crossed the critical low-memory threshold."
  end

  defp summary("system_memory_available_low", "recovered") do
    "Available system memory has recovered above the configured clear threshold."
  end

  defp summary("system_memory_high_watermark", "active") do
    "The Erlang runtime reported critical system memory pressure."
  end

  defp summary("system_memory_high_watermark", "recovered") do
    "The Erlang runtime cleared its critical system memory alarm."
  end

  defp summary("disk_almost_full", "active") do
    "A filesystem has crossed the critical disk-usage threshold."
  end

  defp summary("disk_almost_full", "recovered") do
    "A filesystem has recovered below the critical disk-usage threshold."
  end

  defp summary("application_instance_unavailable", "active") do
    "An application instance is unavailable beyond the configured HA grace period."
  end

  defp summary("application_instance_unavailable", "recovered") do
    "The unavailable application instance has rejoined the BEAM cluster."
  end

  defp summary("postgres_writer_unavailable", "active") do
    "The application cannot reach the configured PostgreSQL writer."
  end

  defp summary("postgres_writer_unavailable", "recovered") do
    "The configured PostgreSQL writer is reachable again."
  end

  defp summary("postgres_writer_not_writable", "active") do
    "The configured PostgreSQL writer is connected but is not writable."
  end

  defp summary("postgres_writer_not_writable", "recovered") do
    "The configured PostgreSQL writer is writable again."
  end

  defp summary("postgres_writer_changed", "active") do
    "PostgreSQL write authority moved to a different backend."
  end

  defp summary("public_proxy_owner_changed", "active") do
    "Keepalived moved the public proxy VIP to a different proxy instance."
  end

  defp summary("public_proxy_fault", "active") do
    "A public proxy entered the Keepalived FAULT state."
  end

  defp detail_lines("system_memory_available_low", details) do
    []
    |> append_memory_line(details)
    |> append_ratio_line(details, "Available memory", "available_ratio")
    |> append_ratio_line(details, "Alarm threshold", "alarm_threshold")
    |> append_ratio_line(details, "Clear threshold", "clear_threshold")
  end

  defp detail_lines("disk_almost_full", details) do
    case details["mount"] do
      mount when is_binary(mount) -> ["Filesystem: #{sanitize(mount, 160)}"]
      _mount -> []
    end
  end

  defp detail_lines("application_instance_unavailable", details) do
    [
      "Peer: #{sanitize(details["peer"], 255)}",
      "Reason: #{sanitize(details["reason"], 80)}"
    ]
  end

  defp detail_lines("postgres_writer_changed", details) do
    [
      "Previous writer: #{sanitize(details["previous"], 160)}",
      "Current writer: #{sanitize(details["current"], 160)}"
    ]
  end

  defp detail_lines("public_proxy_owner_changed", details) do
    ["Current VIP owner: #{sanitize(details["owner"], 80)}"]
  end

  defp detail_lines("public_proxy_fault", details) do
    ["Proxy: #{sanitize(details["proxy"], 80)}"]
  end

  defp detail_lines(_alert_key, _details), do: []

  defp append_memory_line(
         lines,
         %{"available_bytes" => available, "total_bytes" => total}
       )
       when is_integer(available) and available >= 0 and is_integer(total) and total > 0 do
    lines ++ ["Available memory: #{format_bytes(available)} of #{format_bytes(total)}"]
  end

  defp append_memory_line(lines, _details), do: lines

  defp append_ratio_line(lines, details, label, key) do
    case details[key] do
      ratio when is_number(ratio) and ratio >= 0 and ratio <= 1 ->
        lines ++ ["#{label}: #{Float.round(ratio * 100.0, 1)}%"]

      _ratio ->
        lines
    end
  end

  defp format_bytes(bytes) when bytes >= 1_099_511_627_776 do
    "#{Float.round(bytes / 1_099_511_627_776, 1)} TiB"
  end

  defp format_bytes(bytes) when bytes >= 1_073_741_824 do
    "#{Float.round(bytes / 1_073_741_824, 1)} GiB"
  end

  defp format_bytes(bytes) when bytes >= 1_048_576 do
    "#{Float.round(bytes / 1_048_576, 1)} MiB"
  end

  defp format_bytes(bytes), do: "#{bytes} bytes"

  defp sanitize(value, maximum_length) when is_binary(value) do
    value
    |> String.replace(~r/[\x00-\x1F\x7F]/u, "?")
    |> String.slice(0, maximum_length)
  end

  defp sanitize(_value, _maximum_length), do: "unknown"

  defp cooldown_seconds do
    case Config.get([Pleroma.AdminAlertNotifier, :cooldown_seconds], @default_cooldown_seconds) do
      value when is_integer(value) ->
        value
        |> max(@minimum_cooldown_seconds)
        |> min(@maximum_cooldown_seconds)

      _value ->
        @default_cooldown_seconds
    end
  end
end

# end of workers/admin_alert_worker.ex
