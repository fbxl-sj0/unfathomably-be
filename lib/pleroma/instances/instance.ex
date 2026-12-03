# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: lib/pleroma/instances/instance.ex
# Purpose: Persist remote instance metadata, reachability and delivery health.
# Responsibilities: Bound remote probes and coordinate shared health updates.
# This file does not deliver activities or decide federation authorization.

defmodule Pleroma.Instances.Instance do
  @moduledoc "Instance."

  alias Pleroma.Config
  alias Pleroma.Instances
  alias Pleroma.Instances.Cache, as: InstanceCache
  alias Pleroma.Instances.Instance
  alias Pleroma.Maps
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.DeleteWorker
  alias Pleroma.Workers.ReachabilityWorker

  @favicon_refresh_interval_seconds 86_400
  @dormant_probe_interval_seconds 7 * 24 * 60 * 60
  @max_nodeinfo_document_bytes 1_048_576
  # Share one deadline across discovery and the advertised document.
  @nodeinfo_timeout_ms 10_000
  @max_favicon_html_bytes 1_048_576
  @default_delivery_failure_threshold 5
  @default_delivery_backoff_base_seconds 3_600
  @default_delivery_backoff_max_seconds 86_400
  @default_delivery_failed_after_days 7
  # The lease covers one publisher request and coordinates probes through PostgreSQL.
  @default_delivery_probe_lease_seconds 90
  @health_lock_prefix "pleroma:instance-health:"

  use Ecto.Schema

  import Ecto.Query
  import Ecto.Changeset

  require Logger

  schema "instances" do
    field(:host, :string)
    field(:unreachable_since, :naive_datetime_usec)
    field(:favicon, :string)
    field(:favicon_updated_at, :naive_datetime)

    embeds_one :metadata, Pleroma.Instances.Metadata, primary_key: false, on_replace: :update do
      field(:software_name, :string)
      field(:software_version, :string)
      field(:software_repository, :string)
      field(:failure_count, :integer, default: 0)
      field(:last_failure_at, :utc_datetime)
      field(:last_failure_reason, :string)
      field(:last_success_at, :utc_datetime)
      field(:last_status, :string)
      field(:backoff_until, :utc_datetime)
      field(:redirect_target, :string)
      field(:gone_at, :utc_datetime)
      field(:delivery_endpoints, {:array, :map}, default: [])
      field(:delivery_failure_count, :integer, default: 0)
      field(:delivery_down_since, :utc_datetime)
      field(:delivery_failed_at, :utc_datetime)
      field(:delivery_next_after, :utc_datetime)
      field(:delivery_probe_until, :utc_datetime)
    end

    field(:metadata_updated_at, :utc_datetime)

    timestamps()
  end

  defdelegate host(url_or_host), to: Instances

  def changeset(struct, params \\ %{}) do
    struct
    |> cast(params, __schema__(:fields) -- [:metadata])
    |> cast_embed(:metadata, with: &metadata_changeset/2)
    |> validate_required([:host])
    |> unique_constraint(:host)
  end

  def metadata_changeset(struct, params \\ %{}) do
    struct
    |> cast(params, [
      :software_name,
      :software_version,
      :software_repository,
      :failure_count,
      :last_failure_at,
      :last_failure_reason,
      :last_success_at,
      :last_status,
      :backoff_until,
      :redirect_target,
      :gone_at,
      :delivery_endpoints,
      :delivery_failure_count,
      :delivery_down_since,
      :delivery_failed_at,
      :delivery_next_after,
      :delivery_probe_until
    ])
  end

  def filter_reachable([]), do: %{}

  def filter_reachable(urls_or_hosts) when is_list(urls_or_hosts) do
    case InstanceCache.filter_reachable(urls_or_hosts) do
      {:ok, result} ->
        result

      :error ->
        hosts =
          urls_or_hosts
          |> Enum.map(&(&1 && host(&1)))
          |> Enum.filter(&(to_string(&1) != ""))

        unreachable_hosts =
          Repo.all(
            from(i in Instance,
              where: i.host in ^hosts,
              select: {i.host, i.unreachable_since}
            )
          )

        unreachable_since_by_host = Map.new(unreachable_hosts, & &1)

        reachability_datetime_threshold = Instances.reachability_datetime_threshold()

        for entry <- Enum.filter(urls_or_hosts, &is_binary/1) do
          host = host(entry)
          unreachable_since = unreachable_since_by_host[host]

          if !unreachable_since ||
               NaiveDateTime.compare(unreachable_since, reachability_datetime_threshold) == :gt do
            {entry, unreachable_since}
          end
        end
        |> Enum.filter(& &1)
        |> Map.new(& &1)
    end
  end

  def reachable?(url_or_host) when is_binary(url_or_host) do
    case InstanceCache.reachable?(url_or_host) do
      {:ok, reachable?} ->
        reachable?

      :error ->
        reachable_from_database?(url_or_host)
    end
  end

  def reachable?(_), do: true

  defp reachable_from_database?(url_or_host) do
    with host when is_binary(host) <- host(url_or_host) do
      not Repo.exists?(
        from(i in Instance,
          where:
            i.host == ^host and
              i.unreachable_since <= ^Instances.reachability_datetime_threshold()
        )
      )
    else
      _ -> true
    end
  end

  def dormant?(url_or_host) when is_binary(url_or_host) do
    case InstanceCache.dormant?(url_or_host) do
      {:ok, dormant?} ->
        dormant?

      :error ->
        Repo.exists?(
          from(i in Instance,
            where:
              i.host == ^host(url_or_host) and
                i.unreachable_since <= ^Instances.dormant_datetime_threshold()
          )
        )
    end
  end

  def dormant?(_), do: false

  def any_dormant? do
    case InstanceCache.any_dormant?() do
      {:ok, any_dormant?} ->
        any_dormant?

      :error ->
        Repo.exists?(
          from(i in Instance,
            where: i.unreachable_since <= ^Instances.dormant_datetime_threshold()
          )
        )
    end
  end

  def set_reachable(url_or_host) when is_binary(url_or_host) do
    host = host(url_or_host)

    with {:ok, instance} <-
           %Instance{host: host}
           |> changeset(%{unreachable_since: nil})
           |> Repo.insert(on_conflict: {:replace, [:unreachable_since]}, conflict_target: :host) do
      Pleroma.Workers.ReachabilityWorker.delete_jobs_for_host(host)
      InstanceCache.sync(instance)
      {:ok, instance}
    end
  end

  def set_reachable(_), do: {:error, nil}

  def record_success(url_or_host, opts \\ [])

  def record_success(url_or_host, opts) when is_binary(url_or_host) do
    update_instance_health(url_or_host, opts, fn instance, now ->
      %{
        unreachable_since: nil,
        metadata:
          merge_metadata(instance, %{
            failure_count: 0,
            last_success_at: now,
            last_status: metadata_status(opts, "reachable"),
            backoff_until: nil,
            redirect_target: nil,
            gone_at: nil
          })
      }
    end)
  end

  def record_success(_, _), do: {:error, nil}

  def record_failure(url_or_host, reason \\ :failure, opts \\ [])

  def record_failure(url_or_host, reason, opts) when is_binary(url_or_host) do
    update_instance_health(url_or_host, opts, fn instance, now ->
      failure_count = metadata_integer(instance, :failure_count) + 1

      %{
        unreachable_since: instance.unreachable_since || DateTime.to_naive(now),
        metadata:
          merge_metadata(instance, %{
            failure_count: failure_count,
            last_failure_at: now,
            last_failure_reason: metadata_reason(reason, opts),
            last_status: metadata_status(opts, "unreachable"),
            backoff_until: backoff_until(now, failure_count)
          })
      }
    end)
  end

  def record_failure(_, _, _), do: {:error, nil}

  def record_redirect(url_or_host, target, opts \\ [])

  def record_redirect(url_or_host, target, opts)
      when is_binary(url_or_host) and is_binary(target) do
    update_instance_health(url_or_host, opts, fn instance, now ->
      %{
        unreachable_since: nil,
        metadata:
          merge_metadata(instance, %{
            failure_count: 0,
            last_success_at: now,
            last_status: metadata_status(opts, "redirect"),
            backoff_until: nil,
            redirect_target: target,
            gone_at: nil
          })
      }
    end)
  end

  def record_redirect(_, _, _), do: {:error, nil}

  def record_gone(url_or_host, opts \\ [])

  def record_gone(url_or_host, opts) when is_binary(url_or_host) do
    update_instance_health(url_or_host, opts, fn instance, now ->
      failure_count = metadata_integer(instance, :failure_count) + 1

      %{
        metadata:
          merge_metadata(instance, %{
            failure_count: failure_count,
            last_failure_at: now,
            last_failure_reason: metadata_reason(:gone, opts),
            last_status: metadata_status(opts, "gone"),
            gone_at: now,
            backoff_until: backoff_until(now, failure_count)
          })
      }
    end)
  end

  def record_gone(_, _), do: {:error, nil}

  def record_delivery_success(url, opts \\ [])

  def record_delivery_success(url, opts) when is_binary(url) do
    update_delivery_health(url, :success, nil, opts)
  end

  def record_delivery_success(_, _), do: {:error, nil}

  def record_delivery_response(url, status, opts \\ [])

  def record_delivery_response(url, status, opts)
      when is_binary(url) and is_integer(status) and status >= 100 and status < 500 do
    update_instance_health(url, opts, fn instance, _now ->
      if delivery_circuit_active?(instance) do
        %{metadata: merge_metadata(instance, delivery_circuit_reset())}
      else
        :unchanged
      end
    end)
  end

  def record_delivery_response(_, _, _), do: {:error, nil}

  # A signature-verified inbound request proves a peer recovered even when
  # outbound delivery has been suppressed long enough to mark it failed.
  def record_delivery_inbound(url, opts \\ [])

  def record_delivery_inbound(url, opts) when is_binary(url) do
    update_instance_health(url, opts, fn instance, now ->
      if delivery_circuit_failed?(instance, now) do
        %{metadata: merge_metadata(instance, delivery_circuit_reset())}
      else
        :unchanged
      end
    end)
  end

  def record_delivery_inbound(_, _), do: {:error, nil}

  @doc "Clears only the terminal delivery circuit state for an operator-approved retry."
  def reset_delivery_circuit(url_or_host, opts \\ [])

  def reset_delivery_circuit(url_or_host, opts) when is_binary(url_or_host) do
    update_instance_health(url_or_host, opts, fn instance, _now ->
      if delivery_circuit_active?(instance) do
        %{metadata: merge_metadata(instance, delivery_circuit_reset())}
      else
        :unchanged
      end
    end)
  end

  def reset_delivery_circuit(_, _), do: {:error, nil}

  def record_delivery_failure(url, reason \\ :failure, opts \\ [])

  def record_delivery_failure(url, reason, opts) when is_binary(url) do
    result = update_delivery_health(url, :failure, reason, opts)

    # An HTTP response means the host answered. Keep the inbox failure in
    # delivery history without treating an activity-specific rejection as a
    # host outage that suppresses later federation jobs.
    if is_integer(Keyword.get(opts, :status)) do
      case result do
        {:ok, _instance} ->
          update_instance_health(url, opts, fn _instance, _now ->
            %{unreachable_since: nil}
          end)

        _ ->
          result
      end
    else
      result
    end
  end

  def record_delivery_failure(_, _, _), do: {:error, nil}

  def set_unreachable(url_or_host, unreachable_since \\ nil)

  def set_unreachable(url_or_host, unreachable_since) when is_binary(url_or_host) do
    unreachable_since = parse_datetime(unreachable_since) || NaiveDateTime.utc_now()
    host = host(url_or_host)

    with normalized_host when is_binary(normalized_host) <- host do
      existing_record = Repo.get_by(Instance, %{host: normalized_host})
      changes = %{unreachable_since: unreachable_since}

      result =
        cond do
          is_nil(existing_record) ->
            %Instance{}
            |> changeset(Map.put(changes, :host, normalized_host))
            |> insert_unreachable(normalized_host, unreachable_since)

          existing_record.unreachable_since &&
              NaiveDateTime.compare(existing_record.unreachable_since, unreachable_since) != :gt ->
            {:ok, existing_record}

          true ->
            existing_record
            |> changeset(changes)
            |> Repo.update()
        end

      tap_cache_update(result)
    else
      _ -> {:error, nil}
    end
  end

  def set_unreachable(_, _), do: {:error, nil}

  defp insert_unreachable(changeset, host, unreachable_since) do
    case Repo.insert(changeset) do
      {:error, %Ecto.Changeset{} = changeset} = error ->
        if instance_unique_host_error?(changeset) do
          set_unreachable(host, unreachable_since)
        else
          error
        end

      result ->
        result
    end
  rescue
    e in Ecto.ConstraintError ->
      if instance_unique_host_error?(e) do
        set_unreachable(host, unreachable_since)
      else
        reraise e, __STACKTRACE__
      end
  end

  def get_consistently_unreachable do
    consistently_unreachable_instances()
    |> Enum.map(&{&1.host, &1.unreachable_since})
  end

  def scheduled_reachability_hosts do
    dormant_since = Instances.dormant_datetime_threshold()
    probe_due_since = DateTime.add(DateTime.utc_now(), -@dormant_probe_interval_seconds, :second)

    consistently_unreachable_instances()
    |> Enum.reject(&recently_probed_dormant?(&1, dormant_since, probe_due_since))
    |> Enum.map(& &1.host)
  end

  defp consistently_unreachable_instances do
    reachability_datetime_threshold = Instances.reachability_datetime_threshold()

    Instance
    |> where([i], ^reachability_datetime_threshold > i.unreachable_since)
    |> order_by([i], i.unreachable_since)
    |> Repo.all()
    |> Enum.filter(&backoff_due?/1)
  end

  # Allow more time between cron probes when the instance is already dormant,
  # there is no recorded success, and its latest failure was a real probe.
  # A publisher or manually requested recovery still uses the ordinary policy.
  defp recently_probed_dormant?(
         %Instance{
           unreachable_since: %NaiveDateTime{} = unreachable_since,
           metadata: %{
             last_success_at: nil,
             last_failure_reason: "reachability:probe_failed",
             last_failure_at: %DateTime{} = last_failure_at
           }
         },
         dormant_since,
         probe_due_since
       ) do
    NaiveDateTime.compare(unreachable_since, dormant_since) != :gt and
      DateTime.compare(last_failure_at, probe_due_since) == :gt
  end

  defp recently_probed_dormant?(_instance, _dormant_since, _probe_due_since), do: false

  def backoff_due?(%Instance{} = instance) do
    case metadata_value(instance, :backoff_until) do
      %DateTime{} = backoff_until ->
        DateTime.compare(backoff_until, DateTime.utc_now()) != :gt

      _ ->
        true
    end
  end

  def delivery_backoff_seconds(url_or_host) when is_binary(url_or_host) do
    with host when is_binary(host) <- host(url_or_host),
         %Instance{} = instance <- Repo.get_by(Instance, host: host),
         %DateTime{} = backoff_until <- metadata_value(instance, :backoff_until) do
      backoff_until
      |> DateTime.diff(DateTime.utc_now(), :second)
      |> max(0)
    else
      _ -> 0
    end
  end

  def delivery_backoff_seconds(_), do: 0

  @doc """
  Returns whether delivery may proceed, must wait, or can claim the next
  half-open host probe. The probe lease uses the same database lock as health
  updates, so social-a and social-b cannot both claim the same retry window.
  """
  def delivery_circuit_status(url_or_host) when is_binary(url_or_host) do
    case normalize_host(url_or_host) do
      host when is_binary(host) -> claim_delivery_probe(host)
      _ -> :closed
    end
  end

  def delivery_circuit_status(_), do: :closed

  defp parse_datetime(datetime) when is_binary(datetime) do
    case NaiveDateTime.from_iso8601(datetime) do
      {:ok, datetime} -> datetime
      _ -> nil
    end
  end

  defp parse_datetime(datetime), do: datetime

  defp instance_unique_host_error?(%Ecto.Changeset{} = changeset) do
    Enum.any?(changeset.errors, fn
      {:host, {_message, opts}} ->
        Keyword.get(opts, :constraint_name) == "instances_host_index" or
          Keyword.get(opts, :constraint) == :unique

      _ ->
        false
    end)
  end

  defp instance_unique_host_error?(%Ecto.ConstraintError{constraint: "instances_host_index"}),
    do: true

  defp instance_unique_host_error?(_), do: false

  @doc "Captures stored health before a reachability probe performs network I/O."
  def health_observation(url_or_host) do
    with host when is_binary(host) <- normalize_host(url_or_host) do
      {host, raw_health_state(host, false)}
    end
  end

  # Compare stored JSON, not an embed with defaults filled in by Ecto.
  # SQL NULL, JSON null, and missing fields are different observations.
  defp raw_health_state(host, lock?) do
    lock = if lock?, do: " FOR UPDATE", else: ""

    Repo.query!(
      "SELECT id, unreachable_since, metadata::text FROM instances WHERE host = $1" <> lock,
      [host]
    ).rows
  end

  defp insert_health_change(%{data: %{id: nil}} = changeset, observation)
       when not is_nil(observation) do
    # A legacy writer may insert the absent host without the advisory lock.
    # Never apply this probe's precomputed changes to that winning row.
    case Repo.insert(changeset, on_conflict: :nothing, conflict_target: :host) do
      {:ok, %{id: nil}} -> Repo.rollback(:stale_probe)
      result -> result
    end
  end

  defp insert_health_change(changeset, _observation), do: insert_or_update(changeset)

  defp update_instance_health(url_or_host, opts, fun) when is_function(fun, 2) do
    with host when is_binary(host) <- normalize_host(url_or_host) do
      # Health lives in one JSON embed. A stale read can replace another
      # worker's counters or endpoint history, including across HA nodes.
      # A transaction-scoped, namespaced lock also covers first contact,
      # when there is no row to lock. Never perform network I/O here.
      result =
        Repo.transaction(fn ->
          Repo.query!("SELECT pg_advisory_xact_lock(hashtext($1)::bigint)", [
            @health_lock_prefix <> host
          ])

          observation = Keyword.get(opts, :health_observation)

          if observation && observation != {host, raw_health_state(host, true)} do
            Repo.rollback(:stale_probe)
          end

          instance = Repo.get_by(Instance, %{host: host}) || %Instance{host: host}

          case fun.(instance, now()) do
            :unchanged ->
              {:ok, instance}

            changes ->
              instance
              |> changeset(Map.put_new(changes, :host, host))
              |> insert_health_change(observation)
          end
        end)

      case result do
        {:ok, result} ->
          result
          |> tap_cache_update()
          |> tap_log_health_update(host, opts)

        {:error, reason} ->
          {:error, reason}
      end
    else
      _ -> {:error, nil}
    end
  end

  defp update_delivery_health(url, outcome, reason, opts) do
    with endpoint when is_binary(endpoint) <- normalize_endpoint(url) do
      update_instance_health(url, opts, fn instance, now ->
        if outcome == :success and delivery_success_recorded?(instance, endpoint, opts) do
          :unchanged
        else
          endpoint_history =
            instance
            |> metadata_value(:delivery_endpoints)
            |> update_endpoint_history(endpoint, outcome, reason, now, opts)

          host_changes = delivery_host_changes(instance, outcome, reason, now, opts)

          Map.update!(host_changes, :metadata, fn metadata ->
            Map.put(metadata, :delivery_endpoints, endpoint_history)
          end)
        end
      end)
    else
      _ -> {:error, nil}
    end
  end

  defp delivery_host_changes(instance, :success, _reason, now, opts) do
    %{
      unreachable_since: nil,
      metadata:
        merge_metadata(
          instance,
          %{
            failure_count: 0,
            last_success_at: now,
            last_status: metadata_status(opts, "reachable"),
            backoff_until: nil,
            gone_at: nil
          }
          |> Map.merge(delivery_circuit_reset())
        )
    }
  end

  defp delivery_host_changes(instance, :failure, reason, now, opts) do
    failure_count = metadata_integer(instance, :failure_count) + 1

    %{
      unreachable_since: instance.unreachable_since || DateTime.to_naive(now),
      metadata:
        merge_metadata(
          instance,
          %{
            failure_count: failure_count,
            last_failure_at: now,
            last_failure_reason: metadata_reason(reason, opts),
            last_status: metadata_status(opts, "unreachable"),
            backoff_until: backoff_until(now, failure_count)
          }
          |> Map.merge(delivery_circuit_failure_changes(instance, now, opts))
        )
    }
  end

  defp update_endpoint_history(history, endpoint, outcome, reason, now, opts) do
    history = if is_list(history), do: history, else: []
    previous = Enum.find(history, &(Map.get(&1, "url") == endpoint)) || %{}
    failure_count = endpoint_failure_count(previous, outcome)

    entry =
      previous
      |> Map.merge(%{
        "url" => endpoint,
        "failure_count" => failure_count,
        "last_status" => metadata_status(opts, Atom.to_string(outcome))
      })
      |> put_endpoint_outcome(outcome, reason, now, failure_count, opts)

    [entry | Enum.reject(history, &(Map.get(&1, "url") == endpoint))]
    |> Enum.take(32)
  end

  defp endpoint_failure_count(_previous, :success), do: 0

  defp endpoint_failure_count(previous, :failure) do
    case Map.get(previous, "failure_count") do
      count when is_integer(count) and count >= 0 -> count + 1
      _ -> 1
    end
  end

  # A successful delivery is a health transition only when the host or this
  # particular inbox was previously unhealthy. Avoid rewriting the same
  # instance row for every post delivered to an already healthy endpoint.
  defp delivery_success_recorded?(%Instance{unreachable_since: nil} = instance, endpoint, opts) do
    expected_status = metadata_status(opts, "success")

    metadata_integer(instance, :failure_count) == 0 and
      is_nil(metadata_value(instance, :backoff_until)) and
      is_nil(metadata_value(instance, :gone_at)) and
      not delivery_circuit_active?(instance) and
      Enum.any?(metadata_value(instance, :delivery_endpoints) || [], fn entry ->
        Map.get(entry, "url") == endpoint and
          Map.get(entry, "failure_count") == 0 and
          Map.get(entry, "last_status") == expected_status and
          is_nil(Map.get(entry, "backoff_until"))
      end)
  end

  defp delivery_success_recorded?(_instance, _endpoint, _opts), do: false

  defp put_endpoint_outcome(entry, :success, _reason, now, _failure_count, _opts) do
    entry
    |> Map.put("last_success_at", DateTime.to_iso8601(now))
    |> Map.put("backoff_until", nil)
  end

  defp put_endpoint_outcome(entry, :failure, reason, now, failure_count, opts) do
    entry
    |> Map.put("last_failure_at", DateTime.to_iso8601(now))
    |> Map.put("last_failure_reason", metadata_reason(reason, opts))
    |> Map.put("backoff_until", DateTime.to_iso8601(backoff_until(now, failure_count)))
  end

  defp normalize_endpoint(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host} = uri
      when scheme in ["http", "https"] and is_binary(host) ->
        uri
        |> Map.put(:scheme, String.downcase(scheme))
        |> Map.put(:host, String.downcase(host))
        |> Map.put(:query, nil)
        |> Map.put(:fragment, nil)
        |> to_string()

      _ ->
        nil
    end
  rescue
    URI.Error -> nil
  end

  defp insert_or_update(%Ecto.Changeset{data: %Instance{id: nil}} = changeset) do
    case Repo.insert(changeset, on_conflict: :nothing) do
      {:ok, %Instance{id: nil}} ->
        update_conflicting_instance(changeset)

      {:ok, %Instance{} = instance} ->
        {:ok, instance}

      {:error, %Ecto.Changeset{} = changeset} = error ->
        if instance_unique_host_error?(changeset) do
          update_conflicting_instance(changeset)
        else
          error
        end
    end
  end

  defp insert_or_update(changeset), do: Repo.update(changeset)

  defp update_conflicting_instance(conflicting_changeset) do
    host = Ecto.Changeset.get_field(conflicting_changeset, :host)

    case Repo.get_by(Instance, %{host: host}) do
      %Instance{} = instance ->
        instance
        |> changeset(conflicting_changeset.changes)
        |> Repo.update()

      _ ->
        {:error, conflicting_changeset}
    end
  end

  defp tap_log_health_update({:ok, instance} = result, host, opts) do
    if Keyword.get(opts, :log, false) do
      Logger.debug("Recorded instance health for #{host}: #{inspect(instance.metadata)}")
    end

    result
  end

  defp tap_log_health_update(result, _host, _opts), do: result

  defp tap_cache_update({:ok, %Instance{} = instance} = result) do
    InstanceCache.sync(instance)
    result
  end

  defp tap_cache_update(result), do: result

  defp normalize_host(url_or_host) when is_binary(url_or_host) do
    case host(url_or_host) do
      host when is_binary(host) ->
        host
        |> String.trim()
        |> String.downcase()
        |> case do
          "" -> nil
          host -> host
        end

      _ ->
        nil
    end
  end

  defp merge_metadata(%Instance{} = instance, changes) do
    instance
    |> metadata_map()
    |> Map.merge(changes)
  end

  defp metadata_map(%Instance{metadata: nil}), do: %{}
  defp metadata_map(%Instance{metadata: metadata}), do: Map.from_struct(metadata)

  defp metadata_integer(%Instance{} = instance, key) do
    case metadata_value(instance, key) do
      value when is_integer(value) -> value
      _ -> 0
    end
  end

  defp metadata_value(%Instance{metadata: nil}, _key), do: nil
  defp metadata_value(%Instance{metadata: metadata}, key), do: Map.get(metadata, key)

  defp metadata_status(opts, default) do
    opts
    |> Keyword.get(:status, default)
    |> to_string()
  end

  defp metadata_reason(reason, opts) do
    source = Keyword.get(opts, :source)

    [source, reason]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&metadata_reason_part/1)
    |> Enum.join(":")
  end

  defp metadata_reason_part(value) when is_binary(value), do: value
  defp metadata_reason_part(value) when is_atom(value) or is_number(value), do: to_string(value)
  defp metadata_reason_part(value), do: inspect(value)

  defp backoff_until(now, failure_count) do
    base_minutes = reachability_backoff_base_minutes()
    max_minutes = reachability_backoff_max_minutes()

    minutes =
      capped_backoff_minutes(
        base_minutes,
        max_minutes,
        max(failure_count - 1, 0)
      )

    DateTime.add(now, minutes * 60, :second)
  end

  defp claim_delivery_probe(host) do
    result =
      Repo.transaction(fn ->
        Repo.query!("SELECT pg_advisory_xact_lock(hashtext($1)::bigint)", [
          @health_lock_prefix <> host
        ])

        case Repo.get_by(Instance, %{host: host}) do
          nil ->
            :closed

          %Instance{} = instance ->
            now = now()

            case delivery_circuit_decision(instance, now) do
              :mark_failed ->
                instance
                |> changeset(%{
                  metadata:
                    merge_metadata(instance, %{
                      delivery_failed_at: now,
                      delivery_next_after: nil,
                      delivery_probe_until: nil
                    })
                })
                |> Repo.update!()

                Logger.warning("Federation delivery circuit marked host failed host=#{host}")
                :failed

              :probe ->
                instance
                |> changeset(%{
                  metadata:
                    merge_metadata(instance, %{
                      delivery_probe_until:
                        DateTime.add(now, delivery_probe_lease_seconds(), :second)
                    })
                })
                |> Repo.update!()

                :probe

              status ->
                status
            end
        end
      end)

    case result do
      {:ok, status} ->
        status

      {:error, reason} ->
        # Do not let a database error turn a half-open retry into a probe burst.
        Logger.warning(
          "Could not claim federation delivery probe host=#{host} reason=#{inspect(reason)}"
        )

        {:open, delivery_probe_lease_seconds()}
    end
  rescue
    error ->
      Logger.warning(
        "Could not claim federation delivery probe host=#{host} error=#{inspect(error.__struct__)}"
      )

      {:open, delivery_probe_lease_seconds()}
  end

  defp delivery_circuit_decision(instance, now) do
    cond do
      not is_nil(metadata_value(instance, :delivery_failed_at)) ->
        :failed

      delivery_failure_count(instance) < delivery_failure_threshold() ->
        :closed

      delivery_failed_long?(instance, now) ->
        :mark_failed

      match?(%DateTime{}, metadata_value(instance, :delivery_next_after)) and
          DateTime.compare(metadata_value(instance, :delivery_next_after), now) == :gt ->
        {:open, remaining_seconds(metadata_value(instance, :delivery_next_after), now)}

      match?(%DateTime{}, metadata_value(instance, :delivery_probe_until)) and
          DateTime.compare(metadata_value(instance, :delivery_probe_until), now) == :gt ->
        {:open, remaining_seconds(metadata_value(instance, :delivery_probe_until), now)}

      true ->
        :probe
    end
  end

  defp delivery_circuit_failure_changes(instance, now, opts) do
    status = Keyword.get(opts, :status)

    cond do
      not is_nil(metadata_value(instance, :delivery_failed_at)) ->
        %{}

      is_integer(status) and status < 500 ->
        delivery_circuit_reset()

      true ->
        failure_count = delivery_failure_count(instance) + 1

        if failure_count < delivery_failure_threshold() do
          %{delivery_failure_count: failure_count}
        else
          down_since = metadata_value(instance, :delivery_down_since) || now

          if DateTime.diff(now, down_since, :second) >= delivery_failed_after_days() * 86_400 do
            %{
              delivery_failure_count: failure_count,
              delivery_down_since: down_since,
              delivery_failed_at: now,
              delivery_next_after: nil,
              delivery_probe_until: nil
            }
          else
            %{
              delivery_failure_count: failure_count,
              delivery_down_since: down_since,
              delivery_failed_at: nil,
              delivery_next_after:
                DateTime.add(now, delivery_circuit_backoff_seconds(failure_count), :second),
              delivery_probe_until: nil
            }
          end
        end
    end
  end

  defp delivery_circuit_reset do
    %{
      delivery_failure_count: 0,
      delivery_down_since: nil,
      delivery_failed_at: nil,
      delivery_next_after: nil,
      delivery_probe_until: nil
    }
  end

  defp delivery_circuit_active?(instance) do
    delivery_failure_count(instance) > 0 or
      not is_nil(metadata_value(instance, :delivery_down_since)) or
      not is_nil(metadata_value(instance, :delivery_failed_at)) or
      not is_nil(metadata_value(instance, :delivery_next_after)) or
      not is_nil(metadata_value(instance, :delivery_probe_until))
  end

  defp delivery_circuit_failed?(instance, now) do
    not is_nil(metadata_value(instance, :delivery_failed_at)) or
      (delivery_failure_count(instance) >= delivery_failure_threshold() and
         delivery_failed_long?(instance, now))
  end

  defp delivery_failed_long?(instance, now) do
    case metadata_value(instance, :delivery_down_since) do
      %DateTime{} = down_since ->
        DateTime.diff(now, down_since, :second) >= delivery_failed_after_days() * 86_400

      _ ->
        false
    end
  end

  defp delivery_failure_count(instance), do: metadata_integer(instance, :delivery_failure_count)

  defp delivery_failure_threshold do
    Config.get([:instances, :delivery_failure_threshold], @default_delivery_failure_threshold)
    |> normalize_positive_integer(@default_delivery_failure_threshold)
    |> min(100)
  end

  defp delivery_failed_after_days do
    Config.get([:instances, :delivery_failed_after_days], @default_delivery_failed_after_days)
    |> normalize_positive_integer(@default_delivery_failed_after_days)
    |> min(3_650)
  end

  defp delivery_probe_lease_seconds do
    Config.get(
      [:instances, :delivery_probe_lease_seconds],
      @default_delivery_probe_lease_seconds
    )
    |> normalize_positive_integer(@default_delivery_probe_lease_seconds)
    |> min(600)
  end

  defp delivery_circuit_backoff_seconds(failure_count) do
    max_seconds =
      Config.get(
        [:instances, :delivery_backoff_max_seconds],
        @default_delivery_backoff_max_seconds
      )
      |> normalize_positive_integer(@default_delivery_backoff_max_seconds)
      |> min(@default_delivery_backoff_max_seconds)

    excess = max(failure_count - delivery_failure_threshold(), 0)

    capped_backoff_seconds(
      @default_delivery_backoff_base_seconds,
      max_seconds,
      min(excess, 16)
    )
  end

  defp capped_backoff_seconds(seconds, max_seconds, _remaining)
       when seconds >= max_seconds,
       do: max_seconds

  defp capped_backoff_seconds(seconds, _max_seconds, remaining) when remaining <= 0,
    do: seconds

  defp capped_backoff_seconds(seconds, max_seconds, remaining) do
    capped_backoff_seconds(min(seconds * 2, max_seconds), max_seconds, remaining - 1)
  end

  defp remaining_seconds(%DateTime{} = deadline, now),
    do: max(DateTime.diff(deadline, now, :second), 1)

  defp capped_backoff_minutes(minutes, max_minutes, _remaining)
       when minutes >= max_minutes,
       do: max_minutes

  defp capped_backoff_minutes(minutes, _max_minutes, remaining) when remaining <= 0,
    do: minutes

  defp capped_backoff_minutes(minutes, max_minutes, remaining) do
    capped_backoff_minutes(min(minutes * 2, max_minutes), max_minutes, remaining - 1)
  end

  defp reachability_backoff_base_minutes do
    Config.get([:instances, :reachability_backoff_base_minutes], 15)
    |> normalize_positive_integer(15)
  end

  defp reachability_backoff_max_minutes do
    Config.get([:instances, :reachability_backoff_max_minutes], 1_440)
    |> normalize_positive_integer(1_440)
  end

  defp normalize_positive_integer(value, _default) when is_integer(value) and value > 0, do: value

  defp normalize_positive_integer(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} when integer > 0 -> integer
      _ -> default
    end
  end

  defp normalize_positive_integer(_, default), do: default

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)

  def favicon_cache_key(host) when is_binary(host),
    do: "instance_favicon:#{String.downcase(host)}"

  def favicon_status(%URI{host: host}) when is_binary(host) do
    now = NaiveDateTime.utc_now()

    case Repo.get_by(Instance, %{host: host}) do
      %Instance{} = instance ->
        if fresh_favicon?(instance, now),
          do: {:fresh, instance.favicon},
          else: {:stale, instance.favicon}

      nil ->
        {:stale, nil}
    end
  end

  def favicon_status(_instance_uri), do: {:error, :invalid_uri}

  def normalize_favicon_url(url) when is_binary(url) do
    uri = URI.parse(url)

    cond do
      uri.scheme in ["http", "https"] and is_binary(uri.host) and uri.host != "" ->
        URI.to_string(uri)

      uri.scheme in ["http", "https"] and uri.host in [nil, ""] ->
        normalize_favicon_url_with_missing_authority(uri)

      true ->
        nil
    end
  end

  def normalize_favicon_url(_url), do: nil

  # Some remote pages publish absolute favicon links with three slashes after
  # the scheme. Browsers reinterpret the first path component as the host, but
  # URI.merge/2 preserves the malformed URL and MediaProxy cannot sign it.
  defp normalize_favicon_url_with_missing_authority(%URI{path: path, scheme: scheme})
       when is_binary(path) do
    candidate = "#{scheme}://#{String.trim_leading(path, "/")}"
    repaired = URI.parse(candidate)

    if is_binary(repaired.host), do: URI.to_string(repaired), else: nil
  end

  defp normalize_favicon_url_with_missing_authority(_uri), do: nil

  def get_or_update_favicon(%URI{host: host} = instance_uri) do
    existing_record = Repo.get_by(Instance, %{host: host})
    now = NaiveDateTime.utc_now()

    if fresh_favicon?(existing_record, now) do
      existing_record.favicon
    else
      favicon = scrape_favicon(instance_uri)

      if existing_record do
        existing_record
        |> changeset(%{favicon: favicon, favicon_updated_at: now})
        |> Repo.update()
      else
        %Instance{}
        |> changeset(%{host: host, favicon: favicon, favicon_updated_at: now})
        |> insert_or_update()
      end

      favicon
    end
  rescue
    e ->
      Logger.warning("Instance.get_or_update_favicon(\"#{host}\") error: #{inspect(e)}")
      nil
  catch
    :exit, reason ->
      Logger.warning("Instance.get_or_update_favicon(\"#{host}\") exit: #{inspect(reason)}")
      nil
  end

  defp fresh_favicon?(
         %Instance{favicon_updated_at: %NaiveDateTime{} = favicon_updated_at},
         %NaiveDateTime{} = now
       ) do
    NaiveDateTime.diff(now, favicon_updated_at) < @favicon_refresh_interval_seconds
  end

  defp fresh_favicon?(_instance, _now), do: false

  defp scrape_favicon(%URI{} = instance_uri) do
    try do
      with {_, true} <- {:reachable, reachable_from_database?(instance_uri.host)},
           {:ok, %Tesla.Env{body: html}}
           when is_binary(html) and byte_size(html) <= @max_favicon_html_bytes <-
             Pleroma.HTTP.get(to_string(instance_uri), [{"accept", "text/html"}],
               public_only: true,
               pool: :media,
               adapter: [max_body: @max_favicon_html_bytes]
             ),
           {_, [favicon_rel | _]} when is_binary(favicon_rel) <-
             {:parse,
              html |> Floki.parse_document!() |> Floki.attribute("link[rel=icon]", "href")},
           {_, favicon} when is_binary(favicon) <-
             {:merge,
              instance_uri
              |> URI.merge(favicon_rel)
              |> URI.to_string()
              |> normalize_favicon_url()} do
        favicon
      else
        {:reachable, false} ->
          Logger.debug(
            "Instance.scrape_favicon(\"#{to_string(instance_uri)}\") ignored unreachable host"
          )

          nil

        _ ->
          nil
      end
    rescue
      e ->
        Logger.warning(
          "Instance.scrape_favicon(\"#{to_string(instance_uri)}\") error: #{inspect(e)}"
        )

        nil
    catch
      :exit, reason ->
        Logger.warning(
          "Instance.scrape_favicon(\"#{to_string(instance_uri)}\") exit: #{inspect(reason)}"
        )

        nil
    end
  end

  def get_or_update_metadata(%URI{host: host} = instance_uri) do
    # Publisher jobs for one host can begin together. Coalescing the probe
    # prevents each delivery from opening its own NodeInfo connection before
    # the first result reaches the instances table.
    lock = {{__MODULE__, :metadata_refresh, host}, self()}

    :global.trans(lock, fn ->
      existing_record = Repo.get_by(Instance, %{host: host})
      now = NaiveDateTime.utc_now()

      if fresh_metadata?(existing_record, now) do
        existing_record.metadata
      else
        metadata = scrape_metadata(instance_uri)

        # The probe may outlive a delivery failure or recovery. Merge only
        # its software fields into the current row after the network work,
        # never the health snapshot from before that request. Failed probes
        # update the negative-cache timestamp without restoring stale data.
        result =
          update_instance_health(host, [], fn instance, _health_now ->
            changes = %{metadata_updated_at: now}

            if is_map(metadata) do
              Map.put(changes, :metadata, merge_metadata(instance, metadata))
            else
              changes
            end
          end)

        case result do
          {:ok, instance} -> metadata || instance.metadata
          {:error, _reason} -> metadata || existing_metadata(existing_record)
        end
      end
    end)
  end

  defp existing_metadata(%Instance{metadata: metadata}), do: metadata
  defp existing_metadata(_), do: nil

  defp fresh_metadata?(%Instance{metadata: metadata, metadata_updated_at: updated_at}, now)
       when not is_nil(updated_at) do
    age = NaiveDateTime.diff(now, updated_at)

    # Successful metadata is refreshed daily. A failed probe is remembered for
    # six hours so a dead or non-NodeInfo origin cannot be retried by every
    # outgoing delivery, while still recovering automatically the same day.
    refresh_after = if metadata_has_software?(metadata), do: 86_400, else: 21_600

    age < refresh_after
  end

  defp fresh_metadata?(_, _), do: false

  defp metadata_has_software?(metadata) do
    metadata
    |> metadata_software_name()
    |> case do
      name when is_binary(name) -> String.trim(name) != ""
      _ -> false
    end
  end

  defp metadata_software_name(%{} = metadata) do
    Map.get(metadata, :software_name) || Map.get(metadata, "software_name")
  end

  defp metadata_software_name(_), do: nil

  defp get_nodeinfo_uri(well_known) do
    links = Map.get(well_known, "links", [])

    [
      "http://nodeinfo.diaspora.software/ns/schema/2.1",
      "https://nodeinfo.diaspora.software/ns/schema/2.1",
      "http://nodeinfo.diaspora.software/ns/schema/2.0",
      "https://nodeinfo.diaspora.software/ns/schema/2.0"
    ]
    |> Enum.find_value(&nodeinfo_href_for_rel(links, &1))
    |> case do
      href when is_binary(href) ->
        {:ok, href}

      _ ->
        links
        |> Enum.find_value(&nodeinfo_href/1)
        |> case do
          href when is_binary(href) -> {:ok, href}
          _ -> {:error, :no_links}
        end
    end
  end

  defp nodeinfo_href_for_rel(links, rel) do
    links
    |> Enum.find_value(fn
      %{"rel" => ^rel} = link -> nodeinfo_href(link)
      _ -> nil
    end)
  end

  defp nodeinfo_href(%{"href" => href}) when is_binary(href) do
    if String.contains?(String.downcase(href), "nodeinfo") do
      href
    end
  end

  defp nodeinfo_href(_), do: nil

  defp scrape_metadata(%URI{} = instance_uri) do
    try do
      with {_, true} <- {:reachable, reachable_from_database?(instance_uri.host)},
           {:ok, metadata} <- scrape_nodeinfo_metadata(instance_uri) do
        metadata
      else
        {:reachable, false} ->
          Logger.debug(
            "Instance.scrape_metadata(\"#{to_string(instance_uri)}\") ignored unreachable host"
          )

          nil

        _ ->
          nil
      end
    rescue
      e ->
        Logger.warning(
          "Instance.scrape_metadata(\"#{to_string(instance_uri)}\") error: #{inspect(e)}"
        )

        nil
    end
  end

  defp scrape_nodeinfo_metadata(%URI{} = instance_uri) do
    discovery_uri =
      instance_uri
      |> URI.merge("/.well-known/nodeinfo")
      |> to_string()

    Pleroma.HTTP.DocumentBudget.run(
      fn budget ->
        with :ok <- Pleroma.HTTP.DocumentBudget.start(budget, discovery_uri),
             {:ok, %Tesla.Env{body: well_known_body}} <-
               Pleroma.HTTP.RemoteDocument.get(
                 discovery_uri,
                 [{"accept", "application/json"}],
                 document_budget: budget,
                 adapter: [max_body: @max_nodeinfo_document_bytes]
               ),
             {:ok, well_known_json} <- Jason.decode(well_known_body),
             {:ok, nodeinfo_uri} <- get_nodeinfo_uri(well_known_json),
             # Both stages and their redirects share one visited URL set.
             :ok <- Pleroma.HTTP.DocumentBudget.follow(budget, nodeinfo_uri),
             {:ok, %Tesla.Env{body: nodeinfo_body}} <-
               Pleroma.HTTP.RemoteDocument.get(
                 nodeinfo_uri,
                 [{"accept", "application/json"}],
                 document_budget: budget,
                 adapter: [max_body: @max_nodeinfo_document_bytes]
               ),
             {:ok, nodeinfo} <- Jason.decode(nodeinfo_body) do
          # Can extract more metadata from NodeInfo but need to be careful about it's size,
          # can't just dump the entire thing
          software = Map.get(nodeinfo, "software", %{})

          metadata =
            %{
              software_name: software["name"],
              software_version: software["version"]
            }
            |> Maps.put_if_present(:software_repository, software["repository"])

          {:ok, metadata}
        end
      end,
      timeout: @nodeinfo_timeout_ms
    )
  end

  @doc """
  Deletes all users from an instance in a background task, thus also deleting
  all of those users' activities and notifications.
  """
  def delete_users_and_activities(host) when is_binary(host) do
    DeleteWorker.enqueue("delete_instance", %{"host" => host})
  end

  def perform(:delete_instance, host) when is_binary(host) do
    query = User.Query.build(%{nickname: "@#{host}"})

    query
    |> Repo.chunk_stream(100, :batches)
    |> Stream.each(fn users ->
      users
      |> Enum.each(fn user ->
        User.perform(:delete, user)
      end)
    end)
    |> Stream.run()

    ReachabilityWorker.delete_jobs_for_host(host)
    Repo.delete_all(from(i in Instance, where: i.host == ^host))
    InstanceCache.sync(host, nil)

    :ok
  end
end

# end of lib/pleroma/instances/instance.ex
