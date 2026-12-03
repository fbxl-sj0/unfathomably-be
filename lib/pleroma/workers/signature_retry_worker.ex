# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: signature_retry_worker.ex
# Purpose: retry inbox authentication with preserved request metadata.
# Responsibilities: signer recovery, origin verification, terminal failures.
# This file does not authorize unsigned content or bypass activity validation.

defmodule Pleroma.Workers.SignatureRetryWorker do
  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.Helpers.UriHelper
  alias Pleroma.Instances
  alias Pleroma.Nostr.MostrCompat
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ForwardedActivityVerifier
  alias Pleroma.Web.ActivityPub.InboxRecipient
  alias Pleroma.Web.ActivityPub.InboxRequestContext
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.Federation.Churn
  alias Pleroma.Web.Federator
  alias Pleroma.Web.Plugs.EnsureHostMatchesPlug
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug
  alias Pleroma.Workers.LegacyNostrUnsubscribeWorker

  require Logger

  use Oban.Worker, queue: :federator_incoming, max_attempts: 5, unique: [period: :infinity]

  @terminal_http_statuses [400, 401, 403, 404, 405, 406, 410, 501]
  @transient_actor_lookup_errors [
    :closed,
    :connect_timeout,
    :econnrefused,
    :ehostunreach,
    :enetunreach,
    :nxdomain,
    :recv_response_timeout,
    :timeout,
    :unreachable_host
  ]
  @forwarded_receipt_types ["Read", "View"]

  @impl true
  def perform(%Job{
        args:
          %{
            "op" => "incoming_failed_signature_ap_doc",
            "method" => method,
            "params" => params,
            "req_headers" => req_headers,
            "request_path" => request_path,
            "query_string" => query_string
          } = args
      })
      when is_binary(method) and is_map(params) and is_list(req_headers) and
             is_binary(request_path) and is_binary(query_string) do
    with :ok <- InboxRecipient.validate(args) do
      cond do
        MostrCompat.legacy_envelope?(params) ->
          cancel_legacy_nostr_retry(params)

        BridgyCompat.legacy_envelope?(params) ->
          {:cancel, :native_atproto_required}

        true ->
          perform_signature_retry(method, params, req_headers, request_path, query_string, args)
      end
    else
      {:error, reason} -> {:cancel, reason}
    end
  end

  def perform(%Job{args: %{"op" => "incoming_failed_signature_ap_doc"} = args}) do
    process_errors(
      :missing_signature_retry_metadata,
      retry_log_context(Map.get(args, "params"), Map.get(args, "request_path"), nil)
    )
  end

  def perform(%Job{args: args}) when is_map(args) do
    process_errors(
      :missing_signature_retry_metadata,
      retry_log_context(Map.get(args, "params"), Map.get(args, "request_path"), nil)
    )
  end

  def perform(%Job{}), do: process_errors(:missing_signature_retry_metadata)

  defp perform_signature_retry(method, params, req_headers, request_path, query_string, args) do
    with {:ok, req_headers} <- normalize_req_headers(req_headers),
         {:ok, body_assigns} <- InboxRequestContext.restore(args, req_headers) do
      conn_data = %Plug.Conn{
        assigns: Map.put(body_assigns, :valid_signature, true),
        method: method,
        params: params,
        req_headers: req_headers,
        request_path: request_path,
        query_string: query_string
      }

      signature_actor_result = signature_actor_id(conn_data)

      actor_id = Utils.get_ap_id(params["actor"])

      with {:signature_actor, {:ok, signature_actor_id}} <-
             {:signature_actor, signature_actor_result},
           {:ok, _public_key} <- Signature.refetch_public_key(conn_data),
           {:signature, true} <- {:signature, validate_signature(conn_data)},
           {:host_header, true} <- {:host_header, validate_host_header(conn_data)},
           {:verified_activity, {:ok, verified_params}} <-
             {:verified_activity, verify_activity_actor(params, actor_id, signature_actor_id)},
           {:ok, %User{} = actor} <- User.get_or_fetch_by_ap_id(actor_id),
           {:same_actor, true} <-
             {:same_actor, validate_same_actor(conn_data, actor_id, signature_actor_id)},
           {:inbox_recipient, {:ok, addressed_params}} <-
             {:inbox_recipient, InboxRecipient.prepare(args, actor, verified_params)},
           {:ok, res} <- Federator.perform(:incoming_ap_doc, addressed_params) do
        maybe_probe_reachability(actor_id)

        {:ok, res}
      else
        {:signature, false} ->
          signature_failure(conn_data, params, request_path, signature_actor_result)

        e ->
          process_errors(e, retry_log_context(params, request_path, signature_actor_result))
      end
    else
      error -> process_errors(error, retry_log_context(params, request_path, nil))
    end
  end

  defp signature_failure(conn_data, params, request_path, signature_actor_result) do
    case Signature.future_valid_signature_delay(conn_data) do
      {:ok, seconds} ->
        {:snooze, seconds}

      :error ->
        process_errors(
          {:signature, false},
          retry_log_context(params, request_path, signature_actor_result)
        )
    end
  end

  defp cancel_legacy_nostr_retry(params) do
    params
    |> Map.get("actor")
    |> Utils.get_ap_id()
    |> LegacyNostrUnsubscribeWorker.enqueue()

    {:cancel, :native_nostr_required}
  end

  @impl true
  def timeout(%_{args: %{"timeout" => timeout}}), do: timeout

  def timeout(_job), do: :timer.seconds(5)

  defp normalize_req_headers(req_headers) do
    req_headers
    |> Enum.reduce_while({:ok, []}, fn
      {key, value}, {:ok, acc} when is_binary(key) and is_binary(value) ->
        {:cont, {:ok, [{key, value} | acc]}}

      [key, value], {:ok, acc} when is_binary(key) and is_binary(value) ->
        {:cont, {:ok, [{key, value} | acc]}}

      _, _ ->
        {:halt, {:error, :invalid_signature_retry_metadata}}
    end)
    |> case do
      {:ok, headers} -> {:ok, Enum.reverse(headers)}
      error -> error
    end
  end

  defp validate_host_header(conn_data) do
    case EnsureHostMatchesPlug.call(conn_data, []) do
      %Plug.Conn{assigns: %{valid_signature: true, valid_host_header: true}} ->
        true

      _ ->
        false
    end
  end

  defp validate_same_actor(conn_data, actor_id, signature_actor_id) do
    if UriHelper.equivalent?(actor_id, signature_actor_id) do
      case MappedSignatureToIdentityPlug.call(conn_data, []) do
        %Plug.Conn{assigns: %{valid_signature: true}} -> true
        _ -> false
      end
    else
      # Cross-actor delivery reaches this branch only after the HTTP signature
      # and canonical origin document have both been authenticated. The normal
      # plug would reject the valid inbox-forwarding arrangement.
      true
    end
  end

  defp verify_activity_actor(params, actor_id, signature_actor_id) do
    cond do
      UriHelper.equivalent?(actor_id, signature_actor_id) ->
        {:ok, params}

      params["type"] in @forwarded_receipt_types ->
        # Read and View are receipt-only activities. Once the transport
        # signature and Host header are authenticated they cannot mutate local
        # content, so inbox forwarding does not require origin refetching.
        {:ok, params}

      true ->
        ForwardedActivityVerifier.verify_and_fetch(params, signature_actor_id)
    end
  end

  defp validate_signature(conn_data) do
    Signature.validate_signature(conn_data)
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp uri_host(uri) when is_binary(uri) do
    uri
    |> URI.parse()
    |> Map.get(:host)
  rescue
    URI.Error -> nil
  end

  defp signature_actor_id(conn_data) do
    Signature.get_actor_id(conn_data)
  rescue
    _ -> {:error, :invalid_signature}
  catch
    _, _ -> {:error, :invalid_signature}
  end

  defp process_errors(errors, context \\ %{})

  defp process_errors({:error, {:error, _} = error}, context), do: process_errors(error, context)

  defp process_errors(
         {:verified_activity, {:error, {:origin_fetch, reason}}},
         context
       ),
       do: process_errors({:error, reason}, context)

  defp process_errors({:verified_activity, {:error, reason}}, context),
    do: process_errors({:forwarded_activity, reason}, context)

  defp process_errors(errors, context) do
    result = signature_retry_result(errors)

    log_signature_retry_rejection(result, context)
    result
  end

  defp retry_log_context(params, request_path, signature_actor_result) when is_map(params) do
    signature_actor =
      case signature_actor_result do
        {:ok, actor} when is_binary(actor) -> actor
        actor when is_binary(actor) -> actor
        _ -> nil
      end

    %{
      activity_id: params["id"],
      payload_actor: Utils.get_ap_id(params["actor"]),
      request_path: request_path,
      signature_actor: signature_actor,
      type: params["type"]
    }
  end

  defp retry_log_context(_params, request_path, signature_actor_result) do
    signature_actor =
      case signature_actor_result do
        {:ok, actor} when is_binary(actor) -> actor
        actor when is_binary(actor) -> actor
        _ -> nil
      end

    %{
      activity_id: nil,
      payload_actor: nil,
      request_path: request_path,
      signature_actor: signature_actor,
      type: nil
    }
  end

  defp log_signature_retry_rejection({:cancel, reason}, context)
       when is_atom(reason) do
    if Churn.logged_signature_retry_reason?(reason) do
      reason
      |> Churn.signature_retry_log_level(context)
      |> log_signature_retry_rejection(reason, context)
    end
  end

  defp log_signature_retry_rejection(_result, _context), do: :ok

  defp log_signature_retry_rejection(level, reason, context) do
    category = Churn.signature_retry_category(reason, context)

    Logger.log(
      level,
      "Failed-signature inbox retry rejected " <>
        "reason=#{inspect(reason)} " <>
        "category=#{inspect(category)} " <>
        "payload_actor=#{inspect(context[:payload_actor])} " <>
        "signature_actor=#{inspect(context[:signature_actor])} " <>
        "activity_id=#{inspect(context[:activity_id])} " <>
        "type=#{inspect(context[:type])} " <>
        "request_path=#{inspect(context[:request_path])}"
    )
  end

  defp maybe_probe_reachability(actor_id) do
    unless Instances.reachable?(actor_id) do
      domain = uri_host(actor_id)
      Oban.insert(Pleroma.Workers.ReachabilityWorker.new(%{"domain" => domain}))
    end
  end

  defp signature_retry_result({:forwarded_activity, reason})
       when reason in [
              :invalid_forwarded_activity,
              :invalid_legacy_signature,
              :invalid_integrity_proof,
              :non_public_activity,
              :origin_mismatch
            ] do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, {:http, status} = reason})
       when status in @terminal_http_statuses do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, {:content_type, _} = reason}) do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, :not_found} = reason) do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, :forbidden} = reason) do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, {:user_active, false} = reason}) do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, {:validate, {:error, _changeset} = reason}}) do
    {:cancel, reason}
  end

  defp signature_retry_result({:error, :already_present}) do
    {:cancel, :already_present}
  end

  defp signature_retry_result({:error, {:reject, _} = reason}) do
    {:cancel, reason}
  end

  defp signature_retry_result({:signature_actor, {:error, reason}} = error) do
    if transient_actor_lookup_error?(reason) do
      {:error, error}
    else
      {:cancel, :invalid_signature}
    end
  end

  defp signature_retry_result({:inbox_recipient, {:error, reason}}) do
    {:cancel, reason}
  end

  defp signature_retry_result({:signature, false}) do
    {:cancel, :invalid_signature}
  end

  defp signature_retry_result({:same_actor, false}) do
    {:cancel, :actor_signature_mismatch}
  end

  defp signature_retry_result({:host_header, false}) do
    {:cancel, :host_header_mismatch}
  end

  defp signature_retry_result({:error, :origin_containment_failed}) do
    {:cancel, :origin_containment_failed}
  end

  defp signature_retry_result({:error, :error}) do
    {:cancel, :opaque_incoming_failure}
  end

  defp signature_retry_result({:error, {:side_effects, {:error, :no_object_actor}} = reason}) do
    {:cancel, reason}
  end

  defp signature_retry_result(:missing_signature_retry_metadata) do
    {:cancel, :missing_signature_retry_metadata}
  end

  defp signature_retry_result({:error, :invalid_inbox_digest_context}) do
    {:cancel, :invalid_inbox_digest_context}
  end

  defp signature_retry_result({:error, :invalid_signature_retry_metadata}) do
    {:cancel, :invalid_signature_retry_metadata}
  end

  # The job cannot authenticate this delivery while the peer certificate is
  # rejected. Preserve the TLS reason and let the transport report the refusal.
  defp signature_retry_result({:error, {:tls_alert, _detail} = reason} = error) do
    if Churn.terminal_transport_error?(reason), do: {:cancel, reason}, else: error
  end

  defp signature_retry_result({:error, _} = e) do
    e
  end

  defp signature_retry_result(e) do
    {:error, e}
  end

  # An unresolvable signing actor is not proof that the signature is bad. Only
  # these bounded fetch failures may be retried; bad keys and 4xx responses
  # still terminate without giving unauthenticated senders a refresh loop.
  defp transient_actor_lookup_error?({:error, reason}),
    do: transient_actor_lookup_error?(reason)

  defp transient_actor_lookup_error?({:http, status})
       when status in [408, 425, 429] or status in 500..599,
       do: true

  defp transient_actor_lookup_error?({:tls_alert, {:handshake_failure, _}}), do: true

  defp transient_actor_lookup_error?(reason),
    do: reason in @transient_actor_lookup_errors
end

# end of signature_retry_worker.ex
