# Unfathomably BE
# File: webhook/diagnostics.ex
# Report webhook failure classes without serializing secrets or event data.
# Owns finite log metadata, not signing, transport, configuration or retries.

defmodule Pleroma.Webhook.Diagnostics do
  @moduledoc "Secret-free diagnostics for configured webhook deliveries."

  require Logger

  @events [:"account.created", :"report.created"]
  @transport_reasons [:timeout, :nxdomain, :econnrefused, :econnreset, :closed]

  def record(id, event, failure) do
    id = if is_integer(id) and id > 0, do: id, else: :unknown
    event = if event in @events, do: event, else: :unknown
    {reason, status} = classify(failure)
    status = if status, do: " status=#{status}", else: ""

    Logger.warning("Webhook delivery failed id=#{id} event=#{event} reason=#{reason}#{status}")
    :ok
  end

  defp classify({:ok, %{status: status}}) when is_integer(status) and status in 100..599,
    do: {:http_status, status}

  defp classify({:error, reason}) when reason in @transport_reasons, do: {reason, nil}
  defp classify({:error, {:tls_alert, _details}}), do: {:tls_failure, nil}
  defp classify(:job_enqueue_failed), do: {:job_enqueue_failed, nil}
  defp classify(:concurrency_limited), do: {:concurrency_limited, nil}
  defp classify(:signing_secret_unavailable), do: {:signing_secret_unavailable, nil}
  defp classify(:delivery_exception), do: {:delivery_exception, nil}
  defp classify({:delivery_failure, :throw}), do: {:delivery_throw, nil}
  defp classify({:delivery_failure, :exit}), do: {:delivery_exit, nil}
  defp classify(_failure), do: {:request_failed, nil}
end

# end of webhook/diagnostics.ex
