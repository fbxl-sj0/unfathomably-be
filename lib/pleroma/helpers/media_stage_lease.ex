# Unfathomably BE: media_stage_lease.ex
# Record and reclaim exact atomic-transform staging files after worker death.
# Owns private leases, process identity checks and bounded orphan cleanup.
# Does not walk upload/media trees, execute tools or manage durable storage.

defmodule Pleroma.Helpers.MediaStageLease do
  @moduledoc false

  require Logger

  # A commit normally takes milliseconds. The grace period also protects
  # recovery from clock corrections and delayed filesystem metadata updates.
  @minimum_age 3_600
  @maximum_entries 4_096
  @maximum_retired 512
  @maximum_record_bytes 8_192

  def reserve(original, options \\ []) do
    with {:ok, owner} <- owner_identity(),
         registry <- registry(options, owner),
         :ok <- prepare_registry(registry, owner["uid"]),
         {:ok, entries} <- File.ls(registry),
         true <- length(entries) < @maximum_entries,
         :ok <- plain_directories(Path.dirname(Path.expand(original))) do
      identifier = Ecto.UUID.generate()
      stage = Path.join(Path.dirname(Path.expand(original)), ".uf-transform-" <> identifier)
      ticket = Path.join(registry, identifier <> ".json")

      record = %{
        "version" => 1,
        "stage" => stage,
        "created_at" => System.system_time(:second),
        "owner" => Map.put(owner, "beam_pid", self() |> :erlang.pid_to_list() |> List.to_string())
      }

      case write_ticket(ticket, Jason.encode!(record)) do
        :ok -> {:ok, %{stage: stage, ticket: ticket}}
        {:error, _} = error -> error
      end
    else
      false -> {:error, :media_stage_registry_full}
      {:error, _} = error -> error
    end
  end

  def release(%{ticket: ticket}), do: File.rm(ticket)

  # Oban's cron job is cluster-wide, but these files are node-local. Ask each
  # connected BE to reclaim its own leases instead of relying on job placement.
  def cleanup_cluster(nodes \\ [node() | Node.list()])
      when is_list(nodes) and length(nodes) <= 32 do
    Enum.reduce(Enum.uniq(nodes), 0, fn target, total ->
      try do
        count =
          if target == node(),
            do: __MODULE__.cleanup(),
            else: :erpc.call(target, __MODULE__, :cleanup, [], 5_000)

        if is_integer(count) and count >= 0,
          do: total + count,
          else: raise("Invalid media staging cleanup result")
      catch
        kind, reason ->
          Logger.warning(
            "Media staging cleanup failed on #{inspect(target)}: #{inspect({kind, reason})}"
          )

          total
      end
    end)
  end

  def cleanup(options \\ []) do
    with {:ok, owner} <- owner_identity(),
         directory <- registry(options, owner),
         :ok <- secure_registry(directory, owner["uid"]),
         {:ok, entries} <- File.ls(directory) do
      cutoff = Keyword.get(options, :now, System.system_time(:second)) - @minimum_age

      counts =
        entries
        |> Enum.take(@maximum_entries)
        |> Enum.reduce_while(%{files: 0, retired: 0, errors: 0}, fn name, counts ->
          if counts.retired >= @maximum_retired do
            {:halt, counts}
          else
            result = reclaim(directory, name, owner, cutoff)
            {:cont, add_result(counts, result)}
          end
        end)

      if counts.errors > 0 or length(entries) > @maximum_entries do
        Logger.warning(
          "Media staging cleanup deferred unsafe or unreadable leases: " <>
            "errors=#{counts.errors} entries=#{length(entries)}"
        )
      end

      counts.files
    else
      {:error, :enoent} -> 0
      {:error, reason} -> raise "Media staging cleanup unavailable: #{inspect(reason)}"
    end
  end

  defp add_result(counts, {:retired, files}),
    do: %{counts | files: counts.files + files, retired: counts.retired + 1}

  defp add_result(counts, :keep), do: counts
  defp add_result(counts, {:error, _}), do: %{counts | errors: counts.errors + 1}

  defp registry(options, owner) do
    Keyword.get(
      options,
      :registry,
      Path.join(System.tmp_dir!(), "unfathomably-media-stage-#{owner["uid"]}")
    )
    |> Path.expand()
  end

  defp prepare_registry(directory, uid) do
    case File.mkdir(directory) do
      :ok ->
        with :ok <- File.chmod(directory, 0o700), do: secure_registry(directory, uid)

      {:error, :eexist} ->
        secure_registry(directory, uid)

      {:error, _} = error ->
        error
    end
  end

  defp secure_registry(directory, uid) do
    with :ok <- plain_directories(directory),
         {:ok, info} <- File.lstat(directory),
         true <-
           info.type == :directory and info.uid == uid and
             Bitwise.band(info.mode, 0o777) == 0o700 do
      :ok
    else
      false -> {:error, :unsafe_media_stage_registry}
      {:error, _} = error -> error
    end
  end

  # No symlink component may redirect a stale lease into another directory.
  # This is not a lock against hostile processes running as the service uid.
  defp plain_directories(directory) do
    with {:ok, %{type: :directory}} <- File.lstat(directory) do
      parent = Path.dirname(directory)
      if parent == directory, do: :ok, else: plain_directories(parent)
    else
      {:ok, _} -> {:error, :unsafe_media_stage_directory}
      {:error, _} = error -> error
    end
  end

  defp write_ticket(ticket, body) do
    case File.open(ticket, [:write, :binary, :exclusive]) do
      {:ok, device} ->
        result =
          try do
            with :ok <- File.chmod(ticket, 0o600),
                 :ok <- IO.binwrite(device, body),
                 do: :file.sync(device)
          after
            File.close(device)
          end

        if result != :ok, do: File.rm(ticket)
        result

      {:error, _} = error ->
        error
    end
  end

  defp owner_identity do
    case :os.type() do
      {:unix, :linux} ->
        with {:ok, info} <- File.stat("/proc/self"),
             {:ok, boot} <- File.read("/proc/sys/kernel/random/boot_id"),
             {:ok, start} <- process_start(System.pid()) do
          {:ok,
           %{
             "uid" => info.uid,
             "os_pid" => System.pid(),
             "boot" => String.trim(boot),
             "start" => start
           }}
        end

      _ ->
        {:error, :media_stage_identity_unavailable}
    end
  end

  defp process_start(pid) do
    with true <- is_binary(pid) and Regex.match?(~r/\A[0-9]{1,20}\z/, pid),
         {:ok, contents} <- File.read("/proc/#{pid}/stat"),
         true <- byte_size(contents) <= @maximum_record_bytes,
         [_, fields] <- Regex.run(~r/\A[0-9]+ \(.*\) \S (.*)\z/s, String.trim(contents)),
         start when is_binary(start) <- fields |> String.split() |> Enum.at(18),
         true <- Regex.match?(~r/\A[0-9]{1,20}\z/, start) do
      {:ok, start}
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_process_identity}
    end
  end

  defp reclaim(directory, name, owner, cutoff) do
    ticket = Path.join(directory, name)

    with true <- String.ends_with?(name, ".json"),
         {:ok, identifier} <- Ecto.UUID.cast(Path.rootname(name)),
         true <- name == identifier <> ".json",
         {:ok, info} <- File.lstat(ticket, time: :posix),
         true <- private_record?(info, owner["uid"]),
         true <- info.mtime <= cutoff,
         {:ok, body} <- File.read(ticket),
         true <- byte_size(body) <= @maximum_record_bytes,
         {:ok, %{"version" => 1, "stage" => stage, "owner" => recorded, "created_at" => created}} <-
           Jason.decode(body),
         true <-
           is_binary(stage) and Path.type(stage) == :absolute and
             Path.basename(stage) == ".uf-transform-" <> identifier and
             Path.expand(stage) == stage and is_integer(created) and created <= cutoff,
         {:ok, true} <- owner_dead(recorded, owner),
         {:ok, removed} <- remove_stage(stage, owner["uid"], cutoff),
         true <- same_ticket?(ticket, info),
         :ok <- File.rm(ticket) do
      {:retired, removed}
    else
      false -> :keep
      {:ok, false} -> :keep
      {:error, :enoent} -> :keep
      {:error, _} = error -> error
      _ -> {:error, :invalid_media_stage_lease}
    end
  end

  defp private_record?(info, uid),
    do:
      info.type == :regular and info.uid == uid and info.links == 1 and
        info.size <= @maximum_record_bytes and Bitwise.band(info.mode, 0o777) == 0o600

  defp same_ticket?(ticket, before) do
    case File.lstat(ticket, time: :posix) do
      {:ok, after_read} -> Map.drop(before, [:atime]) == Map.drop(after_read, [:atime])
      _ -> false
    end
  end

  defp owner_dead(
         %{"uid" => uid, "boot" => boot, "os_pid" => pid, "start" => start, "beam_pid" => beam},
         current
       )
       when is_integer(uid) and is_binary(boot) and is_binary(start) and is_binary(beam) do
    cond do
      uid != current["uid"] -> {:error, :foreign_media_stage_owner}
      boot != current["boot"] -> {:ok, true}
      true -> process_owner_dead(pid, start, beam, current)
    end
  end

  defp owner_dead(_recorded, _current), do: {:error, :invalid_media_stage_owner}

  defp process_owner_dead(pid, start, beam, current) do
    current_pid = current["os_pid"]

    case process_start(pid) do
      {:error, :enoent} -> {:ok, true}
      {:ok, actual} when actual != start -> {:ok, true}
      {:ok, _actual} when pid == current_pid -> local_worker_dead(beam)
      {:ok, _actual} -> {:ok, false}
      {:error, _} = error -> error
    end
  end

  defp local_worker_dead(encoded) do
    # Parse only a small local PID identifier, never an external-term payload
    # that could allocate atoms or decompress attacker-controlled structures.
    with true <- byte_size(encoded) <= 64 and String.valid?(encoded),
         true <- Regex.match?(~r/\A<0\.[0-9]{1,12}\.[0-9]{1,12}>\z/, encoded),
         pid <- encoded |> String.to_charlist() |> :erlang.list_to_pid(),
         true <- node(pid) == node() do
      {:ok, not Process.alive?(pid)}
    else
      _ -> {:error, :invalid_media_stage_worker}
    end
  rescue
    ArgumentError -> {:error, :invalid_media_stage_worker}
  end

  defp remove_stage(stage, uid, cutoff) do
    case File.lstat(stage, time: :posix) do
      {:error, :enoent} -> {:ok, 0}
      {:ok, info} -> remove_regular_stage(stage, info, uid, cutoff)
      {:error, _} = error -> error
    end
  end

  defp remove_regular_stage(stage, info, uid, cutoff) do
    with true <- info.type == :regular and info.uid == uid and info.links == 1,
         true <- info.mtime <= cutoff,
         :ok <- plain_directories(Path.dirname(stage)),
         {:ok, ^info} <- File.lstat(stage, time: :posix),
         :ok <- File.rm(stage) do
      {:ok, 1}
    else
      _ -> {:error, :unsafe_media_stage_candidate}
    end
  end
end

# end of media_stage_lease.ex
