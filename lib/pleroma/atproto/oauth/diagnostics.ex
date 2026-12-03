# Unfathomably BE
# File: atproto/oauth/diagnostics.ex
# Retain finite OAuth failure stages without logging credentials or wire data.
# Owns classification and centralized warning output, not requests or retries.

defmodule Pleroma.ATProto.OAuth.Diagnostics do
  @moduledoc "Secret-free, finite diagnostics for the AT Protocol OAuth client."

  require Logger

  @stages [
    :resource_metadata,
    :server_metadata,
    :authorization,
    :callback,
    :token_exchange,
    :token_refresh
  ]
  @reasons [
    :invalid_content_type,
    :invalid_json,
    :oversized_response,
    :invalid_metadata,
    :unsafe_endpoint,
    :request_expired,
    :issuer_mismatch,
    :invalid_token_type,
    :invalid_token_fields,
    :insufficient_scope,
    :missing_subject,
    :invalid_subject,
    :subject_mismatch,
    :missing_dpop_nonce,
    :invalid_dpop_key,
    :dpop_signing_failed
  ]
  @transport_reasons [:timeout, :nxdomain, :econnrefused, :econnreset, :closed]
  @safe_errors @transport_reasons ++
                 [
                   :missing_dpop_nonce,
                   :invalid_dpop_key,
                   :dpop_signing_failed,
                   :dpop_key_generation_failed
                 ]

  @doc "Only fixed codes and a bounded HTTP status may reach logs."
  def classify(stage, reason) do
    stage = if stage in @stages, do: stage, else: :unknown
    {reason, status} = detail(reason)
    %{stage: stage, reason: reason, status: status}
  end

  def record(stage, reason) do
    event = classify(stage, reason)
    status = if event.status, do: " status=#{event.status}", else: ""

    Logger.warning("ATProto OAuth failure stage=#{event.stage} reason=#{event.reason}#{status}")
    :ok
  end

  @doc "Do not pass opaque HTTP errors containing credentials to callers or jobs."
  def safe_error({:error, reason}) when reason in @safe_errors, do: {:error, reason}
  def safe_error(_error), do: {:error, :oauth_failed}

  defp detail({:error, reason}), do: reason_detail(reason)
  defp detail(reason), do: reason_detail(reason)

  defp reason_detail({:http_status, status}) when is_integer(status) and status in 100..599,
    do: {:http_status, status}

  defp reason_detail({:http_status, _status}), do: {:invalid_response, nil}
  defp reason_detail(reason) when reason in @reasons, do: {reason, nil}
  defp reason_detail(reason) when reason in @transport_reasons, do: {reason, nil}
  defp reason_detail({:tls_alert, _details}), do: {:tls_failure, nil}
  defp reason_detail(_reason), do: {:request_failed, nil}
end

# end of atproto/oauth/diagnostics.ex
