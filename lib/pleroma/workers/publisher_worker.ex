# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: publisher_worker.ex
# Purpose: Deliver queued federation work against current source authority.
# Responsibilities: Bounded delivery, source validity and obsolete public-grant refusal.
# This worker does not restore withdrawn access or choose inbox recipient identity.

defmodule Pleroma.Workers.PublisherWorker do
  alias Pleroma.Activity
  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.Config
  alias Pleroma.HTTP.RetryAfter
  alias Pleroma.Instances
  alias Pleroma.Nostr.MostrCompat
  alias Pleroma.Object
  alias Pleroma.Object.PublicAudienceWithdrawal
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Publisher
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.Federator

  use Pleroma.Workers.WorkerHelper, queue: "federator_outgoing"

  require Pleroma.Constants

  @max_backoff_seconds 24 * 60 * 60
  @delivery_backoff_jitter_seconds 5 * 60
  @terminal_delivery_http_statuses [400, 401, 403, 404, 405, 406, 410, 413, 415, 421, 422, 501]
  # Native row IDs and legacy deletion-source identifiers are short strings.
  # Bound corrupt job inputs without requiring legacy identifiers to be Base62.
  @max_activity_id_bytes 128

  def backoff(%Job{attempt: attempt}) when is_integer(attempt) do
    attempt
    |> Pleroma.Workers.WorkerHelper.sidekiq_backoff(5)
    |> min(@max_backoff_seconds)
  end

  @impl Oban.Worker
  def perform(%Job{} = job) do
    if Pleroma.Federation.enabled?(),
      do: perform_enabled(job),
      else: {:cancel, :federation_disabled}
  end

  defp perform_enabled(%Job{args: %{"op" => "publish", "activity_id" => activity_id} = args}) do
    with {:ok, activity} <- fetch_activity(activity_id, args["activity_data"]),
         {:ok, activity} <- maybe_restore_activity_data(activity, args["activity_data"]),
         {:ok, publish_options} <- publish_options(args) do
      publish_activity(activity, publish_options)
    end
  end

  defp perform_enabled(
         %Job{args: %{"op" => "publish_one", "module" => module_name, "params" => params}} =
           job
       ) do
    with {:ok, module} <- existing_atom(module_name),
         {:ok, params} <- atomize_params(params),
         {:ok, params} <- validate_source_activity(params) do
      case validate_delivery_target(job, params) do
        {:ok, params} -> perform_publish_one(module, params)
        {:cancel, _} = result -> result
        {:snooze, _} = result -> result
      end
    else
      {:cancel, _} = result -> result
    end
  end

  defp perform_enabled(%Job{}), do: {:cancel, :bad_request}

  # A single delivery can spend the full connection and response timeout in
  # the HTTP adapter. The Oban deadline must leave that process enough time to
  # return the connection to Gun's pool instead of killing it while checked out.
  @default_delivery_timeout_ms :timer.seconds(60)
  @default_publish_timeout_ms :timer.minutes(5)

  @impl Oban.Worker
  def timeout(%Job{args: %{"timeout" => timeout}})
      when is_integer(timeout) and timeout > 0,
      do: timeout

  def timeout(%Job{args: %{"op" => "publish"}}) do
    configured_timeout(:publish_timeout_ms, @default_publish_timeout_ms)
  end

  def timeout(_job) do
    configured_timeout(:delivery_timeout_ms, @default_delivery_timeout_ms)
  end

  defp validate_delivery_target(%Job{} = job, %{inbox: inbox} = params)
       when is_binary(inbox) do
    cond do
      MostrCompat.legacy_reference?(inbox) ->
        {:cancel, :native_nostr_required}

      BridgyCompat.legacy_reference?(inbox) and not bridge_retirement_delivery?(params) ->
        {:cancel, :native_atproto_required}

      not current_federation_policy_allows_delivery?(params) ->
        {:cancel, :rejected}

      Instances.dormant?(inbox) ->
        {:cancel, :dormant_instance}

      true ->
        case Instances.delivery_circuit_status(inbox) do
          :failed ->
            {:cancel, :delivery_host_failed}

          {:open, seconds} ->
            snooze_for_delivery_circuit(job, seconds)

          status when status in [:closed, :probe] ->
            case Instances.filter_reachable([inbox]) do
              %{^inbox => nil} ->
                {:ok, params}

              %{^inbox => _unreachable_since} ->
                snooze_for_delivery_backoff(job, inbox, params)

              %{} ->
                {:cancel, :unreachable_instance}
            end
        end
    end
  end

  defp validate_delivery_target(_job, params), do: {:ok, params}

  defp current_federation_policy_allows_delivery?(%{id: activity_id, inbox: inbox})
       when is_binary(activity_id) and is_binary(inbox) do
    case Activity.get_by_ap_id(activity_id) do
      %Activity{} = activity ->
        Publisher.should_federate?(inbox, Visibility.is_public?(activity))

      nil ->
        true
    end
  end

  defp current_federation_policy_allows_delivery?(_params), do: true

  # The migration sends one final Undo(Follow) so the bridge can stop fanout to
  # this instance. All ordinary traffic uses the native AT publisher instead.
  defp bridge_retirement_delivery?(%{json: json}) when is_binary(json) do
    case Jason.decode(json) do
      {:ok, %{"type" => "Undo", "object" => %{"type" => "Follow"}}} -> true
      _ -> false
    end
  end

  defp bridge_retirement_delivery?(_params), do: false

  defp validate_source_activity(%{id: id, json: json} = params)
       when is_binary(id) and id != "" and is_binary(json) do
    case Jason.decode(json) do
      {:ok, data} -> validate_publication_source(params, data)
      _ -> {:cancel, :invalid_activity_data}
    end
  end

  defp validate_source_activity(%{json: _}), do: {:cancel, :invalid_activity_data}
  defp validate_source_activity(params), do: {:ok, params}

  defp validate_publication_source(%{id: id} = params, %{"type" => "Create"} = data) do
    case Activity.get_by_ap_id_with_object(id) do
      %Activity{object: %Object{} = object} -> validate_public_grant(params, data, object)
      %Activity{} -> {:cancel, :object_not_found}
      nil -> {:cancel, :activity_not_found}
    end
  end

  defp validate_publication_source(params, %{"type" => "Update"} = data),
    do: validate_update_grant(params, data)

  defp validate_publication_source(params, %{"type" => "Announce", "object" => object} = data) do
    # A public boost must not turn a later followers-only edit into an embedded
    # public payload. Wrapped group control activities retain their own lifecycle.
    case announced_object_id(object) do
      id when is_binary(id) ->
        case Object.get_by_ap_id(id) do
          %Object{} = current -> validate_announced_grant(params, data, current)
          nil -> validate_announced_activity(params, data, id)
        end

      _ ->
        {:ok, params}
    end
  end

  defp validate_publication_source(params, %{"type" => type})
       when is_binary(type) and type != "",
       do: {:ok, params}

  defp validate_publication_source(_params, _data), do: {:cancel, :invalid_activity_data}

  defp validate_update_grant(params, %{"object" => object} = data) do
    id = publication_object_id(object)

    case Object.get_by_ap_id(id) do
      %Object{} = current ->
        validate_public_grant(params, data, current)

      nil ->
        # Actor-profile Updates have no status object row. Keep their existing
        # path, but only for an actual actor that is updating its own identity.
        validate_actor_update_grant(params, data, id)
    end
  end

  defp validate_update_grant(_params, _data), do: {:cancel, :invalid_activity_data}

  defp publication_object_id(%{"id" => id}) when is_binary(id), do: id
  defp publication_object_id(id) when is_binary(id), do: id
  defp publication_object_id(_object), do: nil

  defp announced_object_id(%{"type" => type, "object" => object})
       when type in ["Create", "Update"],
       do: announced_object_id(object)

  defp announced_object_id(%{"type" => type})
       when type in Pleroma.Constants.activity_types() or type in Pleroma.Constants.actor_types(),
       do: nil

  defp announced_object_id(object), do: publication_object_id(object)

  defp validate_announced_activity(params, data, id) do
    case Activity.get_by_ap_id_with_object(id) do
      %Activity{data: %{"type" => "Create"}, object: %Object{} = current} ->
        validate_announced_grant(params, data, current)

      %Activity{data: %{"type" => "Create"}} ->
        {:cancel, :object_not_found}

      _ ->
        {:ok, params}
    end
  end

  defp validate_announced_grant(params, _data, %Object{data: %{"type" => type}})
       when type in Pleroma.Constants.actor_types(),
       do: {:ok, params}

  defp validate_announced_grant(params, data, %Object{} = current),
    do: validate_public_grant(params, data, current)

  defp validate_actor_update_grant(params, %{"actor" => id}, id) when is_binary(id) do
    case User.get_by_ap_id(id) do
      %User{is_active: true} -> {:ok, params}
      _ -> {:cancel, :actor_not_found}
    end
  end

  defp validate_actor_update_grant(_params, _data, _id),
    do: {:cancel, :object_not_found}

  defp validate_public_grant(_params, _data, %Object{data: %{"type" => "Tombstone"}}),
    do: {:cancel, :object_deleted}

  defp validate_public_grant(params, data, %Object{data: current}) do
    public_payload? = PublicAudienceWithdrawal.public_payload?(data)

    if public_payload? and not PublicAudienceWithdrawal.public?(current),
      do: {:cancel, :public_visibility_withdrawn},
      else: {:ok, params}
  end

  defp perform_publish_one(module, params) do
    case Federator.perform(:publish_one, module, params) do
      {:ok, _response} = result ->
        mark_successful_delivery(params)
        result

      {:error, {:error, reason}}
      when reason in [:invalid_address, :private_network_address] ->
        {:cancel, reason}

      {:error, reason}
      when reason in [:invalid_address, :private_network_address] ->
        {:cancel, reason}

      {:error, %Tesla.Env{status: 429, headers: headers}} ->
        {:snooze, RetryAfter.seconds(headers)}

      {:error, {:http, status}} when status in @terminal_delivery_http_statuses ->
        {:cancel, {:terminal_delivery_http_status, status}}

      {:error, %Tesla.Env{status: status}} when status in @terminal_delivery_http_statuses ->
        {:cancel, {:terminal_delivery_http_status, status}}

      result ->
        result
    end
  end

  defp mark_successful_delivery(%{id: id, json: json})
       when is_binary(id) and is_binary(json) do
    case Jason.decode(json) do
      {:ok, %{"type" => "Create"}} ->
        Activity.mark_federated(id)

      {:ok, %{"type" => "Update", "object" => %{"id" => object_id}}}
      when is_binary(object_id) ->
        Activity.mark_object_federated(object_id)

      {:ok, %{"type" => "Update", "object" => object_id}} when is_binary(object_id) ->
        Activity.mark_object_federated(object_id)

      _ ->
        :ok
    end
  end

  defp mark_successful_delivery(_params), do: :ok

  defp snooze_for_delivery_backoff(%Job{} = job, inbox, params) do
    case Instances.delivery_backoff_seconds(inbox) do
      seconds when seconds > 0 ->
        jitter = delivery_backoff_jitter(job)
        {:snooze, min(seconds + jitter, @max_backoff_seconds + @delivery_backoff_jitter_seconds)}

      _ ->
        {:ok, params}
    end
  end

  defp delivery_backoff_jitter(%Job{id: id}) when is_integer(id) do
    rem(id, @delivery_backoff_jitter_seconds)
  end

  defp delivery_backoff_jitter(_job), do: 0

  defp snooze_for_delivery_circuit(%Job{} = job, seconds) when is_integer(seconds) do
    jitter = delivery_backoff_jitter(job)

    {:snooze,
     min(max(seconds, 1) + jitter, @max_backoff_seconds + @delivery_backoff_jitter_seconds)}
  end

  defp fetch_activity(activity_id, activity_data)
       when is_binary(activity_id) and byte_size(activity_id) > 0 and
              byte_size(activity_id) <= @max_activity_id_bytes do
    with true <- String.valid?(activity_id) do
      case Activity.get_by_id(activity_id) do
        %Activity{} = activity -> {:ok, activity}
        nil -> restore_missing_actor_delete(activity_id, activity_data)
      end
    else
      false -> {:cancel, :invalid_activity_id}
    end
  rescue
    Ecto.Query.CastError -> {:cancel, :invalid_activity_id}
    Ecto.CastError -> {:cancel, :invalid_activity_id}
  end

  defp fetch_activity(_activity_id, _activity_data), do: {:cancel, :invalid_activity_id}

  defp restore_missing_actor_delete(
         activity_id,
         %{
           "id" => id,
           "type" => "Delete",
           "actor" => actor,
           "object" => object
         } = data
       )
       when is_binary(activity_id) and activity_id != "" and is_binary(id) and id != "" and
              is_binary(actor) and actor != "" and actor == object do
    recipients =
      data
      |> Map.take(["to", "cc", "bto", "bcc"])
      |> Map.values()
      |> List.flatten()
      |> Enum.filter(&(is_binary(&1) and &1 != ""))
      |> Enum.uniq()

    {:ok,
     %Activity{
       id: activity_id,
       actor: actor,
       data: data,
       local: true,
       recipients: recipients
     }}
  end

  defp restore_missing_actor_delete(_activity_id, _activity_data),
    do: {:cancel, :activity_not_found}

  defp existing_atom(value) when is_atom(value), do: {:ok, value}

  defp existing_atom(value) when is_binary(value) do
    {:ok, String.to_existing_atom(value)}
  rescue
    ArgumentError -> {:cancel, :unknown_atom}
  end

  defp existing_atom(_), do: {:cancel, :unknown_atom}

  defp atomize_params(params) when is_map(params) do
    {:ok, Map.new(params, fn {key, value} -> {existing_atom!(key), value} end)}
  rescue
    ArgumentError -> {:cancel, :unknown_param}
  end

  defp atomize_params(_), do: {:cancel, :invalid_params}

  defp existing_atom!(key) when is_atom(key), do: key
  defp existing_atom!(key) when is_binary(key), do: String.to_existing_atom(key)
  defp existing_atom!(_), do: raise(ArgumentError, "unknown parameter key")

  defp maybe_restore_activity_data(%Activity{} = activity, %{} = activity_data) do
    if activity_data["id"] == activity.data["id"],
      do: {:ok, %{activity | data: activity_data}},
      else: {:cancel, :invalid_activity_data}
  end

  defp maybe_restore_activity_data(activity, _), do: {:ok, activity}

  # A queued outbox row is not proof that its signing actor still exists. In
  # particular, an actor Delete may outlive the row that originally queued it.
  # Retire undeliverable jobs instead of repeatedly crashing the publisher.
  defp publish_activity(
         %Activity{actor: actor_id, data: %{"id" => id, "actor" => actor_id, "type" => type}} =
           activity,
         options
       )
       when is_binary(actor_id) and actor_id != "" and is_binary(id) and id != "" and
              is_binary(type) and type != "" do
    case User.get_cached_by_ap_id(actor_id) do
      %User{local: true} ->
        # A snapshot is not a permission grant. Check the current object before
        # fanout as well as before each inbox job; never resurrect withdrawn work.
        with {:ok, _params} <- validate_publication_source(%{id: id}, activity.data) do
          Federator.perform(:publish, activity, options)
        end

      %User{local: false} ->
        {:cancel, :remote_actor_cannot_publish}

      _ ->
        {:cancel, :actor_not_found}
    end
  end

  defp publish_activity(_activity, _options), do: {:cancel, :invalid_activity_data}

  defp configured_timeout(key, default) do
    case Config.get([__MODULE__, key], default) do
      timeout when is_integer(timeout) and timeout > 0 -> timeout
      _ -> default
    end
  end

  defp publish_options(%{"delivery_key" => delivery_key})
       when is_binary(delivery_key) and byte_size(delivery_key) > 0 and
              byte_size(delivery_key) <= 256 do
    {:ok, [delivery_key: delivery_key]}
  end

  defp publish_options(%{"delivery_key" => _}), do: {:cancel, :invalid_delivery_key}
  defp publish_options(_), do: {:ok, []}
end

# end of publisher_worker.ex
