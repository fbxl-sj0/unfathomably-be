# Unfathomably local media migration
# File: local_migration.ex
# Purpose: Transfer media through a caller-owned uploader without losing sources.
# Responsibilities: Stream regular leaves, bound workers and verify source cleanup.
# This file does not configure uploaders, rewrite database URLs or manage HA.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Uploaders.LocalMigration do
  @moduledoc false

  alias Pleroma.Uploaders.LocalStore
  require Logger

  # Leave capacity for serving nodes and the NAS. Hashing uses one bounded
  # chunk; result buffers hold only paths, file identity and a SHA-256 digest.
  @workers 2
  @chunk_bytes 64 * 1024
  @timeout 150_000
  # Other uploader integrations may need up to five minutes per transfer.
  @maximum_timeout 300_000
  @quarantine_prefix ".unfathomably-migration-"
  @empty %{migrated: 0, failed: 0, skipped: 0}

  def run(root, upload, options \\ [])

  def run(root, upload, options) when is_binary(root) and is_function(upload, 1) do
    with {:ok, settings} <- settings(options),
         {:ok, root} <- media_root(root),
         :ok <- confirm_replica_deletion(root, settings) do
      entries = entries(root)

      results =
        Task.async_stream(entries, &transfer(&1, root, upload, settings.delete),
          max_concurrency: @workers,
          timeout: settings.timeout,
          on_timeout: :kill_task,
          zip_input_on_exit: true
        )

      counts =
        Enum.reduce(results, @empty, fn result, counts ->
          event = finish(result, root, settings.delete)
          counts = Map.update!(counts, event.status, &(&1 + 1))
          event = Map.put(event, :counts, counts)
          settings.report.(event)
          counts
        end)

      {:ok, counts}
    end
  end

  def run(_root, _upload, _options), do: {:error, :einval}

  defp settings(options) when is_list(options) do
    if Keyword.keyword?(options) do
      delete = Keyword.get(options, :delete, false)
      timeout = Keyword.get(options, :timeout, @timeout)
      report = Keyword.get(options, :report, fn _event -> :ok end)
      allow_replicated_delete = Keyword.get(options, :allow_replicated_delete, false)

      if is_boolean(delete) and is_integer(timeout) and timeout in 1..@maximum_timeout and
           is_function(report, 1) and is_boolean(allow_replicated_delete) and
           (not allow_replicated_delete or delete),
         do:
           {:ok,
            %{
              delete: delete,
              timeout: timeout,
              report: report,
              allow_replicated_delete: allow_replicated_delete
            }},
         else: {:error, :einval}
    else
      {:error, :einval}
    end
  end

  defp settings(_options), do: {:error, :einval}

  defp media_root(root) when root != "" do
    root = Path.expand(root)

    with true <- Path.dirname(root) != root,
         {:ok, %File.Stat{type: :directory} = stat} <- File.stat(root),
         :ok <- reject_filesystem_root_alias(root, stat) do
      {:ok, root}
    else
      {:error, _reason} = error -> error
      _other -> {:error, :einval}
    end
  end

  defp media_root(_root), do: {:error, :einval}

  # An operator-owned symlink is supported, but spelling '/' through a symlink
  # or bind alias must not turn a media migration into a whole-system export.
  # Use directory identity where the filesystem exposes meaningful inode IDs;
  # lexical root rejection above remains necessary on platforms without them.
  defp reject_filesystem_root_alias(root, stat) do
    filesystem_root = root |> Path.split() |> hd()

    case File.stat(filesystem_root) do
      {:ok, %File.Stat{type: :directory} = boundary} ->
        if stat.inode > 0 and boundary.inode > 0 and
             {stat.inode, stat.major_device, stat.minor_device} ==
               {boundary.inode, boundary.major_device, boundary.minor_device},
           do: {:error, :einval},
           else: :ok

      {:error, _reason} = error ->
        error

      _ ->
        {:error, :einval}
    end
  end

  # Removing a local file from a Syncthing root can remove every replica.
  # Default markers are detected without following them. Custom-marker setups
  # still require the operator's coordinated maintenance procedure.
  defp confirm_replica_deletion(root, %{delete: true, allow_replicated_delete: false}) do
    case File.lstat(Path.join(root, ".stfolder")) do
      {:ok, _marker} -> {:error, :replicated_media_delete_requires_confirmation}
      {:error, :enoent} -> :ok
      {:error, _reason} = error -> error
    end
  end

  defp confirm_replica_deletion(_root, _settings), do: :ok

  # Entries are regular leaves, not user IDs or upload directory IDs. UUID
  # directories, flat hashes and modern hash shards share this traversal.
  # Only the configured root may be an operator-owned symlink, not its children.
  defp entries(root), do: Stream.resource(fn -> [{root, ""}] end, &next/1, fn _state -> :ok end)
  defp next([]), do: {:halt, []}

  defp next([{source, relative} | rest]) do
    entry = %{source: source, relative_path: relative}

    if relative != "" and LocalStore.reserved_name?(Path.basename(relative)) do
      {[{:skipped, entry, :reserved}], rest}
    else
      stat = if relative == "", do: File.stat(source), else: File.lstat(source)
      visit(stat, entry, rest)
    end
  end

  defp visit({:ok, %File.Stat{type: :directory}}, entry, rest) do
    case File.ls(entry.source) do
      {:ok, names} ->
        children =
          Enum.map(names, &{Path.join(entry.source, &1), Path.join(entry.relative_path, &1)})

        next(children ++ rest)

      {:error, reason} ->
        {[{:failed, entry, reason}], rest}
    end
  end

  defp visit({:ok, %File.Stat{type: :regular}}, entry, rest), do: {[{:file, entry}], rest}
  defp visit({:ok, _other}, entry, rest), do: {[{:skipped, entry, :non_regular}], rest}
  defp visit({:error, reason}, entry, rest), do: {[{:failed, entry, reason}], rest}

  defp transfer({:file, entry}, root, upload, delete) do
    with {:ok, source} <- LocalStore.existing_file(root, entry.relative_path),
         {:ok, %File.Stat{type: :regular} = stat} <- File.lstat(source),
         {:ok, digest} <- source_digest(source, delete),
         :ok <- call_uploader(upload, entry) do
      {:uploaded, entry, %{stat: stat, digest: digest}}
    else
      {:error, reason} -> {:failed, entry, reason}
      _other -> {:failed, entry, :source_changed}
    end
  end

  defp transfer(other, _root, _upload, _delete), do: other

  defp call_uploader(upload, entry) do
    case upload.(entry) do
      :ok -> :ok
      _other -> {:error, :upload_failed}
    end
  rescue
    error -> {:error, {:callback_exception, error.__struct__}}
  catch
    _kind, _value -> {:error, :callback_failed}
  end

  defp finish({:ok, {:uploaded, entry, snapshot}}, root, true) do
    case consume_source(root, entry, snapshot) do
      :ok -> %{status: :migrated, entry: entry}
      {:error, reason} -> %{status: :failed, entry: entry, reason: reason}
    end
  end

  defp finish({:ok, {:uploaded, entry, _snapshot}}, _root, false),
    do: %{status: :migrated, entry: entry}

  defp finish({:ok, {status, entry, reason}}, _root, _delete) when status in [:failed, :skipped],
    do: %{status: status, entry: entry, reason: reason}

  defp finish({:exit, {input, _reason}}, _root, _delete),
    do: %{status: :failed, entry: elem(input, 1), reason: :worker_failed}

  # Workers never unlink sources. Cleanup runs outside their transfer deadline,
  # after acknowledgement. Atomic rename captures the actual file being removed
  # so a concurrent replacement cannot be deleted following a stale check.
  # A protected directory retains the original filename for crash recovery.
  defp consume_source(root, entry, snapshot) do
    with {:ok, source} <- LocalStore.existing_file(root, entry.relative_path) do
      consume_file(source, snapshot)
    end
  end

  defp consume_file(source, snapshot) do
    directory = quarantine_directory(source)
    quarantine = Path.join(directory, Path.basename(source))

    with :ok <- File.mkdir(directory) do
      case File.rename(source, quarantine) do
        :ok ->
          verify_and_remove(source, quarantine, directory, snapshot)

        {:error, reason} ->
          remove_empty_directory(directory)
          {:error, reason}
      end
    end
  end

  defp quarantine_directory(source) do
    suffix = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
    Path.join(Path.dirname(source), @quarantine_prefix <> suffix)
  end

  defp verify_and_remove(source, quarantine, directory, snapshot) do
    with {:ok, stat} <- File.lstat(quarantine),
         true <- same_file?(stat, snapshot.stat),
         {:ok, digest} <- source_digest(quarantine, true),
         true <- digest == snapshot.digest,
         :ok <- File.rm(quarantine) do
      remove_empty_directory(directory)
      :ok
    else
      _error -> restore_source(source, quarantine, directory)
    end
  end

  defp same_file?(left, right) do
    left.type == :regular and left.inode == right.inode and left.size == right.size and
      left.major_device == right.major_device and left.minor_device == right.minor_device
  end

  # Restoration must never overwrite a newer public file. When its name is
  # occupied, retain the complete private copy and report its recovery location.
  defp restore_source(source, quarantine, directory) do
    case File.ln(quarantine, source) do
      :ok ->
        case File.rm(quarantine) do
          :ok -> remove_empty_directory(directory)
          {:error, _reason} -> :ok
        end

        {:error, :source_changed}

      {:error, _reason} ->
        {:error, {:retained_source, quarantine}}
    end
  end

  defp source_digest(_source, false), do: {:ok, nil}

  defp source_digest(source, true) do
    stream = File.stream!(source, @chunk_bytes, [])
    context = Enum.reduce(stream, :crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    {:ok, :crypto.hash_final(context)}
  rescue
    error in File.Error -> {:error, error.reason}
  end

  defp remove_empty_directory(directory) do
    case File.rmdir(directory) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning("Media migration private directory cleanup failed: #{reason}")
    end
  end
end

# end of local_migration.ex
