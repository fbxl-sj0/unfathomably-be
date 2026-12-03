# Unfathomably BE - user_refresh_worker.ex
# Refreshes remote profiles through bounded background work and dispatches RSS
# sources to RSS ingestion. Does not weaken fetch validation or ingest posts.
# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.UserRefreshWorker do
  @moduledoc """
  Refreshes stale remote actors without blocking request or render paths.
  """

  use Pleroma.Workers.WorkerHelper,
    queue: "background",
    max_attempts: 6,
    unique: [
      # A refresh can remain retryable for nearly an hour. Five minutes lets
      # repeated profile lookups enqueue parallel retries for the same actor.
      period: 90 * 60,
      states: [
        :available,
        :scheduled,
        :executing,
        :retryable,
        :suspended,
        :completed,
        :cancelled,
        :discarded
      ],
      keys: [:op, :ap_id]
    ]

  alias Pleroma.User
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.Federation.Churn
  alias Pleroma.Workers.Cron.RssSourceIngestWorker

  @terminal_http_statuses [400, 401, 403, 404, 405, 406, 410, 501]
  @terminal_refresh_errors [
    :actor_id_conflict,
    :actor_tombstone,
    :forbidden,
    :invalid_address,
    :native_nostr_disabled,
    :native_nostr_lookup_failed,
    :native_nostr_not_found,
    :not_found,
    :object_identifier_mismatch,
    :private_network_address,
    "Object has been deleted"
  ]
  @retryable_transport_errors [
    :connect_timeout,
    :econnrefused,
    :ehostunreach,
    :enetunreach,
    :nxdomain,
    :recv_response_timeout,
    :timeout,
    :unreachable_host,
    :unresolvable_address
  ]
  @certificate_refusals [:bad_certificate, :certificate_expired, :unknown_ca]
  @actor_refresh_timeout_seconds 30

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "refresh", "ap_id" => ap_id}} = job)
      when is_binary(ap_id) and byte_size(ap_id) > 0 do
    case User.get_cached_by_ap_id(ap_id) do
      %User{} = user ->
        if FederatedTarget.rss_source?(user) do
          refresh_rss_source(user)
        else
          maybe_refresh_activitypub_actor(ap_id, user, job)
        end

      nil ->
        maybe_refresh_activitypub_actor(ap_id, nil, job)
    end
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp refresh_rss_source(%User{} = source) do
    if FederatedTarget.followed_rss_source?(source) do
      case RssSourceIngestWorker.schedule_source(source) do
        {:ok, _job} -> :ok
        {:error, reason} -> {:error, {:rss_source_ingest_schedule, reason}}
      end
    else
      :ok
    end
  end

  defp maybe_refresh_activitypub_actor(ap_id, user, job) do
    cond do
      not Pleroma.Federation.enabled?() ->
        {:cancel, :federation_disabled}

      User.automatic_actor_refresh_deferred?(user) ->
        {:cancel, :actor_refresh_deferred}

      true ->
        ap_id
        |> refresh_actor()
        |> record_refresh_failure(user, job)
    end
  end

  # A certificate refusal or a mismatched actor identity ends this job.
  # Persist the cooldown so pruning cannot immediately queue the same request.
  defp record_refresh_failure(
         {:cancel, reason} = result,
         %User{local: false} = user,
         %Job{inserted_at: %DateTime{} = started_at}
       ) do
    if defer_cancelled_refresh?(reason), do: User.record_actor_refresh_failure(user, started_at)

    result
  end

  defp record_refresh_failure(
         {:error, reason} = result,
         %User{local: false} = user,
         %Job{attempt: attempt, max_attempts: max_attempts, inserted_at: %DateTime{} = started_at}
       )
       when is_integer(attempt) and is_integer(max_attempts) and max_attempts > 0 and
              attempt >= max_attempts do
    if defer_exhausted_refresh?(reason),
      do: User.record_actor_refresh_failure(user, started_at)

    result
  end

  defp record_refresh_failure(result, _user, _job), do: result

  defp defer_cancelled_refresh?(:object_identifier_mismatch), do: true

  defp defer_cancelled_refresh?({:tls_alert, {reason, _message}}),
    do: reason in @certificate_refusals

  defp defer_cancelled_refresh?(_reason), do: false

  # A peer that consistently returns a gateway or service-unavailable response
  # gets the same cooldown as an exhausted transport failure. Each attempt
  # still reports the response and follows the ordinary retry schedule.
  defp defer_exhausted_refresh?({:http, status}) when status in [502, 503], do: true
  defp defer_exhausted_refresh?(reason), do: retryable_transport_error?(reason)

  defp refresh_actor(ap_id) do
    case User.fetch_by_ap_id(ap_id) do
      {:ok, %User{}} ->
        :ok

      {:error, reason} when reason in @terminal_refresh_errors ->
        {:cancel, reason}

      {:error, {:http, status} = reason} when status in @terminal_http_statuses ->
        {:cancel, reason}

      {:error, {:content_type, _} = reason} ->
        {:cancel, reason}

      {:error, reason} ->
        if Churn.terminal_transport_error?(reason) and not retryable_transport_error?(reason) do
          {:cancel, reason}
        else
          {:error, reason}
        end

      _ ->
        :ok
    end
  end

  # A resolver or gateway can be unavailable after a host reboot even when
  # the actor is valid. Keep transport failures retryable over a bounded
  # recovery window rather than exhausting the job during a short outage;
  # do not turn transport failures into permanent profile-refresh outcomes.
  # TLS trust failures and private/invalid addresses still cancel unchanged.
  defp retryable_transport_error?({:error, reason}), do: retryable_transport_error?(reason)

  defp retryable_transport_error?({reason, _detail}) when reason in @retryable_transport_errors,
    do: true

  defp retryable_transport_error?({_context, reason}), do: retryable_transport_error?(reason)
  defp retryable_transport_error?(reason), do: reason in @retryable_transport_errors

  @impl Oban.Worker
  def backoff(%Job{id: id, attempt: attempt}) do
    attempt = max(attempt, 1)

    # Actors from one peer can time out together. Spread persisted jobs over
    # the next 30 seconds using their shared Oban IDs, even across nodes.
    jitter_seconds = if is_integer(id), do: :erlang.phash2({id, attempt}, 31), else: 0
    min(1_800, 60 * attempt * attempt + jitter_seconds)
  end

  # Actor refreshes can include redirects and bounded compatibility lookups in
  # addition to the actor document itself. Keep the overall job finite while
  # allowing those individually bounded requests to complete.
  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(@actor_refresh_timeout_seconds)
end

# end of user_refresh_worker.ex
