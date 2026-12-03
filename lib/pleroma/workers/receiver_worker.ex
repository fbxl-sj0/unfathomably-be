# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: receiver_worker.ex
# Purpose: Apply verified incoming federation activities from the Oban queue.
# Responsibilities: Classify recoverable delivery failures and bound their retries.
# This file intentionally does not fetch or validate remote objects itself.

defmodule Pleroma.Workers.ReceiverWorker do
  import Ecto.Query, only: [from: 2]

  require Logger

  alias Pleroma.Config
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.BatchedAnnounce
  alias Pleroma.Web.ActivityPub.InboxRecipient
  alias Pleroma.Web.Federation.Churn
  alias Pleroma.Web.Federator
  alias Pleroma.Workers.SignatureRetryWorker
  alias Pleroma.Workers.WorkerHelper

  # Only structured database failures bypass semantic validation cancellation.
  # Oban still owns the configured attempt budget and backoff; no local retry
  # loop or broad "all SQL errors are transient" rule is introduced here.
  @retryable_database_codes [
    :serialization_failure,
    :deadlock_detected,
    :lock_not_available,
    :admin_shutdown,
    :crash_shutdown,
    :cannot_connect_now,
    :too_many_connections,
    :connection_failure
  ]
  @infrastructure_wrapper_limit 8
  @transport_retry_limit 3
  @remote_object_retry_limit 3
  # A just-published same-origin boost can arrive before its object is fetchable.
  @fresh_announce_grace_seconds 10 * 60
  @future_publish_skew_seconds 60
  @native_nostr_retry_limit 3
  @queued_create_retry_seconds 5
  @incomplete_job_states ~w(available scheduled executing retryable suspended)
  @terminal_certificate_errors [:bad_certificate, :certificate_expired, :unknown_ca]
  @terminal_side_effect_errors [
    :no_object_actor,
    :pinned_statuses_limit_reached
  ]
  # DNS resolution can recover; keep its existing bounded Oban retry window.
  @retry_limited_transport_errors [
    :closed,
    :connect_timeout,
    :econnrefused,
    :ehostunreach,
    :handshake_failure,
    :enetunreach,
    :nxdomain,
    :recv_response_timeout,
    :unresolvable_address,
    :timeout,
    :unreachable_host
  ]

  use Pleroma.Workers.WorkerHelper,
    queue: "federator_incoming",
    unique: [
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable, :suspended],
      keys: [:op, :activity_key, :inbox_recipient_id, :inbox_recipient_ap_id]
    ]

  @impl Oban.Worker
  def perform(%Job{} = job) do
    try do
      if Pleroma.Federation.enabled?() do
        with :ok <- InboxRecipient.validate(job.args) do
          perform_enabled(job)
        else
          {:error, reason} -> {:cancel, reason}
        end
      else
        {:cancel, :federation_disabled}
      end
    rescue
      error in Postgrex.Error ->
        case database_data_error_sqlstate(error) do
          {:ok, sqlstate} -> cancel_database_data_error(job, sqlstate)
          :error -> reraise error, __STACKTRACE__
        end
    end
  end

  defp perform_enabled(%Job{args: %{"op" => "incoming_ap_doc", "params" => params} = args} = job)
       when not is_map(params) do
    if signature_retry_job?(args) do
      perform_signature_retry(job)
    else
      process_errors(:missing_incoming_ap_doc_params, job)
    end
  end

  defp perform_enabled(%Job{args: %{"op" => "incoming_ap_doc", "params" => params} = args} = job) do
    if signature_retry_job?(args) do
      perform_signature_retry(job)
    else
      perform_incoming(job, params)
    end
  end

  defp perform_enabled(%Job{args: %{"op" => "incoming_ap_doc"} = args} = job) do
    if signature_retry_job?(args) do
      perform_signature_retry(job)
    else
      process_errors(:missing_incoming_ap_doc_params, job)
    end
  end

  defp perform_enabled(%Job{} = job), do: process_errors(:missing_incoming_ap_doc_params, job)

  defp perform_signature_retry(%Job{args: args} = job) do
    SignatureRetryWorker.perform(%Job{
      job
      | args: Map.put(args, "op", "incoming_failed_signature_ap_doc")
    })
  end

  defp perform_incoming(
         %Job{} = job,
         %{"type" => "Announce", "object" => objects} = params
       )
       when is_list(objects) do
    with {:ok, activities} <- BatchedAnnounce.expand(params) do
      perform_incoming_batch(activities, job)
    else
      error -> process_errors(error, job)
    end
  end

  defp perform_incoming(%Job{} = job, params) do
    with {:ok, res} <- Federator.perform(:incoming_ap_doc, params) do
      {:ok, res}
    else
      e -> process_errors(e, job)
    end
  end

  defp perform_incoming_batch(activities, %Job{} = job) do
    {results, errors} =
      Enum.reduce(activities, {[], []}, fn activity, {results, errors} ->
        result =
          case Federator.perform(:incoming_ap_doc, activity) do
            {:ok, _} = result ->
              result

            error ->
              # Classify against this expanded item, retaining the addressed
              # inbox context and the parent's finite retry budget.
              item_job = %Job{job | args: Map.put(job.args, "params", activity)}
              process_errors(error, item_job)
          end

        case result do
          {:ok, result} -> {[result | results], errors}
          failure -> {results, [failure | errors]}
        end
      end)

    case errors do
      [] ->
        {:ok, Enum.reverse(results)}

      [last_error | _rest] ->
        # A rejected sibling must not cancel an item that still needs retry.
        # Stable per-item IDs make completed siblings normal duplicate deliveries.
        Enum.find(errors, &match?({:error, _}, &1)) || last_error
    end
  end

  defp signature_retry_job?(args) do
    # Older failed-signature jobs used ReceiverWorker and can still exist in
    # long-lived Oban tables after an upgrade. A complete request envelope
    # identifies those jobs. Normal verified deliveries may also preserve
    # selected transport metadata, so one header-related key is not enough to
    # safely redirect an otherwise valid activity into signature recovery.
    Enum.all?(~w(method req_headers request_path query_string), &Map.has_key?(args, &1))
  end

  @impl Oban.Worker
  def timeout(%_{args: %{"timeout" => timeout}}) when is_integer(timeout) and timeout > 0,
    do: timeout

  def timeout(_job), do: configured_timeout()

  @impl Oban.Worker
  def backoff(%Job{
        attempt: attempt,
        args: %{
          "params" => %{"type" => "Announce", "object" => object_id}
        }
      })
      when is_binary(object_id) do
    if pending_incoming_create?(object_id) do
      min(@queued_create_retry_seconds * max(attempt, 1), 30)
    else
      default_backoff(attempt)
    end
  end

  def backoff(%Job{attempt: attempt}) do
    default_backoff(attempt)
  end

  defp default_backoff(attempt) do
    attempt
    |> WorkerHelper.sidekiq_backoff()
    |> max(5 * 60)
    |> min(6 * 60 * 60)
  end

  defp pending_incoming_create?(object_id) do
    worker = inspect(__MODULE__)

    query =
      from(job in Oban.Job,
        where: job.worker == ^worker,
        where: job.state in ^@incomplete_job_states,
        where: fragment("?->>'op' = 'incoming_ap_doc'", job.args),
        where: fragment("?->'params'->>'type' = 'Create'", job.args),
        where:
          fragment(
            "(?->'params'->'object'->>'id' = ? OR ?->'params'->>'object' = ?)",
            job.args,
            ^object_id,
            job.args,
            ^object_id
          )
      )

    Repo.exists?(query)
  end

  defp configured_timeout do
    case Config.get([__MODULE__, :timeout_ms], :timer.seconds(90)) do
      timeout when is_integer(timeout) and timeout > 0 -> timeout
      _ -> :timer.seconds(90)
    end
  end

  defp process_errors({:error, {:transmogrifier, {:error, reason}}}, job),
    do: process_errors({:error, reason}, job)

  defp process_errors({:error, {:transmogrifier, reason}}, job),
    do: process_errors({:error, reason}, job)

  defp process_errors({:error, {:error, _} = error}, job), do: process_errors(error, job)

  defp process_errors(errors, job) do
    case database_data_error_sqlstate(errors, @infrastructure_wrapper_limit) do
      {:ok, sqlstate} ->
        cancel_database_data_error(job, sqlstate)

      :error ->
        if retryable_infrastructure_error?(errors, @infrastructure_wrapper_limit) do
          case errors do
            {:error, _} -> errors
            error -> {:error, error}
          end
        else
          case Churn.mark_deactivated_actor(errors) do
            {:ok, actor_id} ->
              {:cancel, {:remote_actor_deactivated, actor_id}}

            :noop ->
              process_unclassified_errors(errors, job)
          end
        end
    end
  end

  defp database_data_error_sqlstate(%Postgrex.Error{postgres: %{code: code}}, _remaining)
       when is_atom(code) do
    sqlstate = Postgrex.ErrorCode.name_to_code(code)

    if String.starts_with?(sqlstate, "22"),
      do: {:ok, sqlstate},
      else: :error
  rescue
    FunctionClauseError -> :error
  end

  defp database_data_error_sqlstate({stage, reason}, remaining)
       when remaining > 0 and
              stage in [:error, :transmogrifier, :validate, :validate_object, :side_effects],
       do: database_data_error_sqlstate(reason, remaining - 1)

  defp database_data_error_sqlstate(_error, _remaining), do: :error

  defp database_data_error_sqlstate(error),
    do: database_data_error_sqlstate(error, @infrastructure_wrapper_limit)

  defp cancel_database_data_error(%Job{id: job_id}, sqlstate) do
    Logger.warning("Cancelling incoming federation job after PostgreSQL data error",
      sqlstate: sqlstate,
      job_id: job_id
    )

    {:cancel, {:terminal_database_data_error, sqlstate}}
  end

  defp retryable_infrastructure_error?(_error, 0), do: false
  defp retryable_infrastructure_error?(%DBConnection.ConnectionError{}, _remaining), do: true

  defp retryable_infrastructure_error?(%Postgrex.Error{postgres: %{code: code}}, _remaining)
       when code in @retryable_database_codes,
       do: true

  defp retryable_infrastructure_error?({stage, reason}, remaining)
       when stage in [:error, :transmogrifier, :validate, :validate_object, :side_effects],
       do: retryable_infrastructure_error?(reason, remaining - 1)

  defp retryable_infrastructure_error?(_error, _remaining), do: false

  defp process_unclassified_errors(errors, job) do
    cond do
      terminal_certificate_error?(errors) ->
        {:cancel, {:terminal_transport_error, errors}}

      retry_limited_transport_error?(errors) and transport_retries_exhausted?(job) ->
        {:cancel, {:transport_retries_exhausted, errors}}

      terminal_native_nostr_error?(errors) ->
        {:cancel, {:terminal_native_nostr_error, errors}}

      native_nostr_retries_exhausted?(errors, job) ->
        {:cancel, {:native_nostr_retries_exhausted, errors}}

      remote_object_retries_exhausted?(errors, job) ->
        {:cancel, {:remote_object_retries_exhausted, errors}}

      fresh_announce_object_miss?(errors, job) ->
        # The Oban janitor discards terminal HTTP 404 retries. Keep the
        # recoverable reason until this short Announce grace window expires.
        {:error, :remote_object_unavailable}

      true ->
        classify_processing_error(errors)
    end
  end

  defp classify_processing_error({:error, :not_found} = reason) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, reason})
       when reason in [:invalid_address, :private_network_address] do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, :forbidden} = reason) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:user_active, false} = reason}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:validate, {:error, %Ecto.Changeset{} = changeset}}}) do
    process_validation_changeset(changeset)
  end

  defp classify_processing_error({:error, %Ecto.Changeset{} = changeset}) do
    process_validation_changeset(changeset)
  end

  defp classify_processing_error({:error, :origin_containment_failed}) do
    {:cancel, :origin_containment_failed}
  end

  defp classify_processing_error({:error, :invalid_batched_announce}) do
    {:cancel, :invalid_batched_announce}
  end

  defp classify_processing_error({:error, :already_present}) do
    {:ok, :already_present}
  end

  defp classify_processing_error({:error, {:http, status}})
       when status in [400, 401, 403, 404, 405, 406, 410, 421, 501] do
    {:cancel, {:http, status}}
  end

  defp classify_processing_error({:error, {:content_type, _} = reason}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:unsupported_activity_type, _} = reason}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:validate_object, reason}}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:validate, reason}}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:reject, reason}}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:signature, false}) do
    {:cancel, :invalid_signature}
  end

  defp classify_processing_error({:same_actor, false}) do
    {:cancel, :actor_signature_mismatch}
  end

  defp classify_processing_error({:error, reason = "Object has been deleted"}) do
    {:cancel, reason}
  end

  defp classify_processing_error({:error, {:side_effects, {:error, side_effect_error}} = reason})
       when side_effect_error in @terminal_side_effect_errors do
    {:cancel, reason}
  end

  defp classify_processing_error(:missing_incoming_ap_doc_params) do
    {:cancel, :missing_incoming_ap_doc_params}
  end

  defp classify_processing_error(:error) do
    {:cancel, :error}
  end

  defp classify_processing_error({:error, :error}) do
    {:cancel, :error}
  end

  defp classify_processing_error({:error, _} = e) do
    e
  end

  defp classify_processing_error(e) do
    {:error, e}
  end

  defp transport_retries_exhausted?(%Job{attempt: attempt}),
    do: attempt >= @transport_retry_limit

  defp transport_retries_exhausted?(_), do: false

  defp remote_object_retries_exhausted?(
         {:error, :remote_object_unavailable},
         %Job{attempt: attempt}
       ),
       do: attempt >= @remote_object_retry_limit

  defp remote_object_retries_exhausted?(_, _), do: false

  defp fresh_announce_object_miss?(
         error,
         %Job{
           attempt: attempt,
           inserted_at: received_at,
           args: %{
             "params" => %{
               "type" => "Announce",
               "actor" => actor,
               "object" => object,
               "published" => published
             }
           }
         }
       )
       when error in [{:error, :not_found}, {:error, {:http, 404}}] and
              is_integer(attempt) and attempt < @remote_object_retry_limit and
              is_struct(received_at, DateTime) and is_binary(actor) and
              is_binary(object) and is_binary(published) do
    with {:ok, published_at, _offset} <- DateTime.from_iso8601(published),
         true <- same_origin?(actor, object) do
      age = DateTime.diff(received_at, published_at, :second)
      age >= -@future_publish_skew_seconds and age <= @fresh_announce_grace_seconds
    else
      _ -> false
    end
  end

  defp fresh_announce_object_miss?(_, _), do: false

  defp same_origin?(actor, object) do
    actor_uri = URI.parse(actor)
    object_uri = URI.parse(object)

    actor_uri.scheme in ["http", "https"] and
      actor_uri.scheme == object_uri.scheme and
      is_binary(actor_uri.host) and actor_uri.host != "" and
      String.downcase(actor_uri.host) == String.downcase(object_uri.host || "") and
      actor_uri.port == object_uri.port
  rescue
    URI.Error -> false
  end

  defp native_nostr_retries_exhausted?(errors, %Job{attempt: attempt}),
    do: attempt >= @native_nostr_retry_limit and native_nostr_retry_error?(errors)

  defp native_nostr_retries_exhausted?(_, _), do: false

  defp native_nostr_retry_error?(reason)
       when reason in [:native_nostr_not_found, :native_nostr_lookup_failed],
       do: true

  defp native_nostr_retry_error?(reason) when is_tuple(reason),
    do: reason |> Tuple.to_list() |> Enum.any?(&native_nostr_retry_error?/1)

  defp native_nostr_retry_error?(reason) when is_list(reason),
    do: Enum.any?(reason, &native_nostr_retry_error?/1)

  defp native_nostr_retry_error?(_), do: false

  defp terminal_native_nostr_error?(reason)
       when reason in [:native_nostr_disabled, :native_nostr_required],
       do: true

  defp terminal_native_nostr_error?(reason) when is_tuple(reason),
    do: reason |> Tuple.to_list() |> Enum.any?(&terminal_native_nostr_error?/1)

  defp terminal_native_nostr_error?(reason) when is_list(reason),
    do: Enum.any?(reason, &terminal_native_nostr_error?/1)

  defp terminal_native_nostr_error?(_), do: false

  defp retry_limited_transport_error?({:error, reason}),
    do: retry_limited_transport_error?(reason)

  defp retry_limited_transport_error?({:tls_alert, {reason, _}})
       when reason in @retry_limited_transport_errors,
       do: true

  defp retry_limited_transport_error?({_, reason}),
    do: retry_limited_transport_error?(reason)

  defp retry_limited_transport_error?(reason),
    do: reason in @retry_limited_transport_errors

  defp terminal_certificate_error?({:error, reason}), do: terminal_certificate_error?(reason)

  defp terminal_certificate_error?({:tls_alert, {reason, _}})
       when reason in @terminal_certificate_errors,
       do: true

  defp terminal_certificate_error?({reason, _}) when reason in @terminal_certificate_errors,
    do: true

  defp terminal_certificate_error?({_, reason}), do: terminal_certificate_error?(reason)
  defp terminal_certificate_error?(_), do: false

  defp process_validation_changeset(%Ecto.Changeset{} = changeset) do
    if duplicate_like_changeset?(changeset) do
      {:ok, :already_present}
    else
      {:cancel, {:error, changeset}}
    end
  end

  defp duplicate_like_changeset?(%Ecto.Changeset{errors: errors}) do
    MapSet.new(errors) ==
      MapSet.new(
        actor: {"already liked this object", []},
        object: {"already liked by this actor", []}
      )
  end
end

# end of receiver_worker.ex
