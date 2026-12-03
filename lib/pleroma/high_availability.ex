# Unfathomably high-availability readiness
#
# This module owns node-local drain state and the load-balancer readiness
# contract. It intentionally does not promote PostgreSQL, replicate media, or
# make fencing decisions; those actions require authority outside the process.

defmodule Pleroma.HighAvailability do
  @moduledoc """
  Reports whether this application node may receive new traffic.

  Liveness only proves that the web process can answer. Readiness additionally
  proves that this node is not drained, PostgreSQL is writable, and the
  configured media topology is safe for the selected deployment mode.
  """

  alias Pleroma.Application, as: PleromaApplication
  alias Pleroma.ClusterHealthMonitor
  alias Pleroma.Config
  alias Pleroma.Repo
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local

  @database_query """
  SELECT (NOT pg_is_in_recovery())
         AND current_setting('transaction_read_only') = 'off'
  """

  @default_timeout 2_000
  # The load balancer allows two seconds. Reserve most of that for database
  # checkout and network latency, while covering a short in-flight cache clear.
  @cache_readiness_budget 250
  @cache_readiness_interval 10
  @default_drain_file "/var/lib/pleroma/node.draining"
  @media_modes [:single_node, :shared, :replicated, :object_storage]

  @spec liveness() :: map()
  def liveness do
    %{
      node_id: node_id(),
      status: "alive",
      version: PleromaApplication.version()
    }
  end

  @spec readiness() :: map()
  def readiness do
    deadline = System.monotonic_time(:millisecond) + timeout()

    checks = %{
      cluster: cluster_check(),
      database: database_check(),
      drain: drain_check(),
      media: media_check()
    }

    # A privacy repair can begin and finish while the probe checks PostgreSQL.
    # Give a healthy node a short window to prove the barrier has cleared.
    # Recheck the drain marker after waiting so a new drain takes effect.
    cache_check = cache_recovery_check(deadline, required_checks_ok?(checks))
    checks = %{checks | drain: drain_check()} |> Map.put(:cache_recovery, cache_check)

    ready = required_checks_ok?(checks)
    degraded = Enum.any?(checks, fn {_name, check} -> check.status == "degraded" end)

    %{
      checks: checks,
      node_id: node_id(),
      ready: ready,
      status: readiness_status(ready, degraded),
      version: PleromaApplication.version()
    }
  end

  @spec ready?() :: boolean()
  def ready?, do: readiness().ready

  @spec drained?() :: boolean()
  def drained?, do: File.exists?(drain_file())

  @spec drain() :: :ok | {:error, term()}
  def drain do
    path = drain_file()

    result =
      if File.exists?(path) do
        :ok
      else
        write_drain_file(path)
      end

    if result == :ok, do: ClusterHealthMonitor.broadcast_local_drain(true)
    result
  end

  @spec undrain() :: :ok | {:error, term()}
  def undrain do
    result =
      case File.rm(drain_file()) do
        :ok -> :ok
        {:error, :enoent} -> :ok
        error -> error
      end

    if result == :ok, do: ClusterHealthMonitor.broadcast_local_drain(false)
    result
  end

  @spec drain_file() :: String.t()
  def drain_file do
    case config(:drain_file, @default_drain_file) do
      path when is_binary(path) and byte_size(path) > 0 -> path
      _ -> @default_drain_file
    end
  end

  @spec node_id() :: String.t()
  def node_id do
    case config(:node_id, nil) do
      value when is_binary(value) and byte_size(value) > 0 -> value
      value when is_atom(value) -> Atom.to_string(value)
      _ -> Atom.to_string(node())
    end
  end

  defp database_check do
    case Repo.query(@database_query, [], timeout: timeout()) do
      {:ok, %{rows: [[true]]}} ->
        check("ok", true)

      {:ok, _result} ->
        check("error", true, "database_not_writable")

      {:error, _reason} ->
        check("error", true, "database_unavailable")
    end
  rescue
    _error -> check("error", true, "database_unavailable")
  catch
    :exit, _reason -> check("error", true, "database_unavailable")
  end

  defp required_checks_ok?(checks) do
    Enum.all?(checks, fn {_name, check} -> check.status == "ok" or not check.required end)
  end

  defp cache_recovery_check(probe_deadline, wait?) do
    deadline = min(probe_deadline, System.monotonic_time(:millisecond) + @cache_readiness_budget)

    if cache_ready?(deadline, wait?),
      do: check("ok", true),
      else: check("error", true, "cache_recovery_pending")
  end

  defp cache_ready?(deadline, wait?) do
    remaining = deadline - System.monotonic_time(:millisecond)

    remaining > 0 and
      (Pleroma.CacheRecovery.ready?(remaining) or retry_cache_readiness(deadline, wait?))
  end

  defp retry_cache_readiness(_deadline, false), do: false

  defp retry_cache_readiness(deadline, true) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining > 0 do
      Process.sleep(min(@cache_readiness_interval, remaining))
      cache_ready?(deadline, true)
    else
      false
    end
  end

  defp drain_check do
    if drained?() do
      check("error", true, "node_drained")
    else
      check("ok", true)
    end
  end

  defp media_check do
    uploader = Config.get([Upload, :uploader])
    mode = media_mode()

    cond do
      uploader == Local and ha_enabled?() and mode == :single_node ->
        check("error", true, "local_media_not_redundant", %{mode: Atom.to_string(mode)})

      uploader == Local ->
        check_local_media(mode)

      ha_enabled?() and mode == :single_node ->
        check("error", true, "media_topology_not_declared", %{mode: Atom.to_string(mode)})

      true ->
        check("ok", true, nil, %{mode: Atom.to_string(mode)})
    end
  end

  defp check_local_media(mode) do
    path = Config.get([Local, :uploads])

    cond do
      not is_binary(path) or path == "" ->
        check("error", true, "media_path_missing", %{mode: Atom.to_string(mode)})

      not File.dir?(path) ->
        check("error", true, "media_path_unavailable", %{mode: Atom.to_string(mode)})

      media_path_writable?(path) ->
        check("ok", true, nil, %{mode: Atom.to_string(mode)})

      true ->
        check("error", true, "media_path_not_writable", %{mode: Atom.to_string(mode)})
    end
  end

  defp media_path_writable?(path) do
    case File.stat(path) do
      {:ok, %File.Stat{type: :directory, access: access}}
      when access in [:write, :read_write] ->
        true

      _ ->
        false
    end
  end

  defp cluster_check do
    expected = positive_integer(config(:expected_nodes, 1), 1)
    connected = length(Node.list()) + 1

    cond do
      not ha_enabled?() or expected == 1 ->
        check("ok", false, nil, %{connected_nodes: connected, expected_nodes: expected})

      not Node.alive?() ->
        check("error", true, "distribution_not_started", %{
          connected_nodes: connected,
          expected_nodes: expected
        })

      connected < expected ->
        check("degraded", false, "cluster_peer_unavailable", %{
          connected_nodes: connected,
          expected_nodes: expected
        })

      true ->
        check("ok", false, nil, %{connected_nodes: connected, expected_nodes: expected})
    end
  end

  defp check(status, required, reason \\ nil, extra \\ %{}) do
    %{status: status, required: required}
    |> maybe_put(:reason, reason)
    |> Map.merge(extra)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp readiness_status(false, _degraded), do: "unready"
  defp readiness_status(true, true), do: "degraded"
  defp readiness_status(true, false), do: "ready"

  defp write_drain_file(path) do
    directory = Path.dirname(path)
    temporary = path <> ".#{System.unique_integer([:positive])}.tmp"
    contents = "node_id=#{node_id()}\ndrained_at=#{DateTime.utc_now() |> DateTime.to_iso8601()}\n"

    with :ok <- File.mkdir_p(directory),
         :ok <- File.write(temporary, contents, [:exclusive]),
         :ok <- File.rename(temporary, path) do
      :ok
    else
      {:error, :eexist} ->
        File.rm(temporary)
        :ok

      error ->
        File.rm(temporary)
        error
    end
  end

  defp media_mode do
    case config(:media_storage, :single_node) do
      mode when mode in @media_modes -> mode
      mode when is_binary(mode) -> normalize_media_mode(mode)
      _ -> :single_node
    end
  end

  defp normalize_media_mode(mode) do
    Enum.find(@media_modes, :single_node, &(Atom.to_string(&1) == mode))
  end

  defp ha_enabled?, do: config(:enabled, false) == true

  defp timeout,
    do: positive_integer(config(:readiness_timeout, @default_timeout), @default_timeout)

  defp positive_integer(value, _default) when is_integer(value) and value > 0, do: value
  defp positive_integer(_value, default), do: default

  defp config(key, default) do
    Config.get([__MODULE__, key], default)
  end
end

# end of lib/pleroma/high_availability.ex
