# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably system health: local repository capacity and bounded probes.
# Does not count another HA node as local pool pressure.

defmodule Pleroma.Healthcheck do
  @moduledoc """
  Node-local repository capacity and system health.

  This module does not choose HA primaries or inspect other nodes' pools.
  """

  alias Pleroma.Healthcheck
  alias Pleroma.Repo

  @derive Jason.Encoder
  defstruct pool_size: 0,
            active: 0,
            idle: 0,
            memory_used: 0,
            job_queue_stats: nil,
            healthy: true

  @type t :: %__MODULE__{
          pool_size: non_neg_integer(),
          active: non_neg_integer(),
          idle: non_neg_integer(),
          memory_used: number(),
          job_queue_stats: map() | nil,
          healthy: boolean()
        }

  # A routine health request must not occupy a connection for the normal
  # application query timeout while a failed database is recovering.
  @database_probe_timeout 2_000

  def system_info do
    %Healthcheck{memory_used: Float.round(allocated_memory_bytes() / 1_024 / 1_024, 2)}
    |> assign_db_info()
    |> assign_job_queue_stats()
    |> check_health()
  end

  defp allocated_memory_bytes do
    if Code.ensure_loaded?(:recon_alloc) and function_exported?(:recon_alloc, :memory, 1) do
      apply(:recon_alloc, :memory, [:allocated])
    else
      :erlang.memory(:total)
    end
  end

  defp assign_db_info(healthcheck) do
    with {:ok, %{rows: [[1]]}} <-
           Repo.query("SELECT 1", [], timeout: @database_probe_timeout, queue: false, log: false),
         {:ok, pool_info} <- local_pool_info() do
      Map.merge(healthcheck, pool_info)
    else
      _ -> %{healthcheck | healthy: false}
    end
  rescue
    _error in [DBConnection.ConnectionError, Postgrex.Error, ArgumentError, RuntimeError] ->
      %{healthcheck | healthy: false}
  catch
    :exit, _reason -> %{healthcheck | healthy: false}
  end

  defp local_pool_info do
    metadata = Ecto.Adapter.lookup_meta(Repo.get_dynamic_repo())
    options = Map.fetch!(metadata, :opts)
    size = Keyword.get(options, :pool_size, Keyword.get(Repo.config(), :pool_size))
    {pools, count} = local_pools(metadata)

    if is_integer(size) and size > 0 and count > 0 do
      metrics = Enum.flat_map(pools, &DBConnection.get_connection_metrics(&1, options))

      # Ownership pools may also report checked-out proxy metrics. Only actual
      # pools contribute capacity; adding proxies would count connections twice.
      pool_metrics = Enum.filter(metrics, &match?(%{source: {:pool, _pid}}, &1))
      capacity = size * count

      if pool_metrics != [] and Enum.all?(pool_metrics, &valid_pool_metric?/1) do
        idle = Enum.sum(Enum.map(pool_metrics, & &1.ready_conn_count))

        if idle <= capacity do
          {:ok, %{pool_size: capacity, idle: idle, active: capacity - idle}}
        else
          {:error, :invalid_pool_capacity}
        end
      else
        {:error, :invalid_pool_metrics}
      end
    else
      {:error, :invalid_pool_configuration}
    end
  end

  defp local_pools(%{partition_supervisor: {name, count}})
       when is_integer(count) and count > 0 do
    {Enum.map(1..count, &{:via, PartitionSupervisor, {name, &1}}), count}
  end

  defp local_pools(%{pid: pid}), do: {[pid], 1}

  defp valid_pool_metric?(%{ready_conn_count: ready, checkout_queue_length: waiting}) do
    is_integer(ready) and ready >= 0 and is_integer(waiting) and waiting >= 0
  end

  defp valid_pool_metric?(_metric), do: false

  defp assign_job_queue_stats(healthcheck) do
    %{healthcheck | job_queue_stats: Pleroma.JobQueueMonitor.stats()}
  end

  # These counts belong to this repository instance, not every connection in
  # pg_stat_activity for the shared HA database. `active` means unavailable pool
  # capacity, rather than PostgreSQL's database-wide executing-query count.
  def check_health(%{pool_size: pool_size, active: active} = healthcheck)
      when pool_size <= 0 or active >= pool_size do
    %{healthcheck | healthy: false}
  end

  def check_health(healthcheck), do: healthcheck
end

# end of lib/pleroma/healthcheck.ex
