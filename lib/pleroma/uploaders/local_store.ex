# Unfathomably local media storage
# File: local_store.ex
# Purpose: Publish complete local uploads without exposing partial copies.
# Responsibilities: Confine media paths, stage bounded copies and preserve the
# winning file when concurrent writers publish the same name.
# This file does not select upload backends, replicate media or repair old data.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Uploaders.LocalStore do
  @moduledoc false

  # Bounded chunks keep large video uploads and duplicate comparisons out of
  # the process heap. Staging is on the destination filesystem for atomic links.
  @copy_chunk_bytes 64 * 1024
  @staging_prefix ".unfathomably-upload-"
  @reserved_prefixes [
    @staging_prefix,
    ".unfathomably-migration-",
    ".syncthing.",
    "~syncthing~"
  ]
  # Replica markers, ignore rules and version history are not user media.
  # Migration shares this check, so it must not export or consume them either.
  @reserved_names [".stfolder", ".stignore", ".stversions"]

  def put_file(root, relative_path, source) when is_binary(source) do
    with {:ok, root, parts, destination} <- destination(root, relative_path),
         :ok <- File.mkdir_p(root),
         {:ok, _parent} <- parent_directory(root, parts, true),
         :ok <- regular_file(source) do
      reuse_or_publish(source, destination)
    end
  end

  def put_file(_root, _relative_path, _source), do: {:error, :einval}

  def delete_file(root, relative_path) do
    with {:ok, root, parts, destination} <- destination(root, relative_path),
         :ok <- available_root(root) do
      result =
        with {:ok, _parent} <- parent_directory(root, parts, false),
             :ok <- regular_file(destination) do
          File.rm(destination)
        end

      # Cleanup can retry after another file failed, or race a second worker.
      # Only absence below an available configured root is successful. A missing
      # mount/root must retain metadata and retry, not certify the media gone.
      case result do
        {:error, :enoent} -> :ok
        other -> other
      end
    end
  end

  # Migration shares deletion's parent and leaf checks. This is not an openat
  # lock: the configured tree must remain operator/service-owned.
  def existing_file(root, relative_path) do
    with {:ok, root, parts, destination} <- destination(root, relative_path),
         {:ok, _parent} <- parent_directory(root, parts, false),
         :ok <- regular_file(destination) do
      {:ok, destination}
    end
  end

  def reserved_name?(name) when is_binary(name) do
    name in @reserved_names or Enum.any?(@reserved_prefixes, &String.starts_with?(name, &1))
  end

  def reserved_name?(_name), do: true

  defp available_root(root) do
    case File.stat(root) do
      {:ok, %File.Stat{type: :directory}} -> :ok
      {:ok, _stat} -> {:error, :enotdir}
      {:error, _reason} = error -> error
    end
  end

  defp destination(root, relative_path)
       when is_binary(root) and root != "" and is_binary(relative_path) do
    parts = String.split(relative_path, "/")

    if Path.type(relative_path) == :relative and
         not String.contains?(relative_path, ["\\", <<0>>]) and
         Enum.all?(parts, &valid_part?/1) do
      root = Path.expand(root)
      {:ok, root, parts, Path.join([root | parts])}
    else
      {:error, :einval}
    end
  end

  defp destination(_root, _relative_path), do: {:error, :einval}

  defp valid_part?(part) do
    part not in ["", ".", ".."] and not reserved_name?(part)
  end

  # The configured root may itself be an operator-owned symlink. Below that
  # root, reject symlink directories rather than following them outside media.
  # The directory tree must remain owned by trusted service/operator processes;
  # these pathname checks are not an openat-style sandbox against local users.
  defp parent_directory(root, parts, create?) do
    parts
    |> Enum.drop(-1)
    |> Enum.reduce_while({:ok, root}, fn part, {:ok, parent} ->
      next = Path.join(parent, part)

      case directory(next, create?) do
        :ok -> {:cont, {:ok, next}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp directory(path, create?) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :directory}} ->
        :ok

      {:error, :enoent} when create? ->
        case File.mkdir(path) do
          :ok -> :ok
          {:error, :eexist} -> directory(path, false)
          {:error, _reason} = error -> error
        end

      {:ok, _stat} ->
        {:error, :enotdir}

      {:error, _reason} = error ->
        error
    end
  end

  defp regular_file(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :regular}} -> :ok
      {:ok, %File.Stat{type: :directory}} -> {:error, :eisdir}
      {:ok, %File.Stat{type: :symlink}} -> {:error, :eloop}
      {:ok, _stat} -> {:error, :einval}
      {:error, _reason} = error -> error
    end
  end

  # A verified duplicate must not need another media-sized disk copy. Missing
  # winners still use atomic publication; a disappearing winner gets one retry.
  defp reuse_or_publish(source, destination) do
    result =
      with :ok <- regular_file(destination) do
        compare_existing(source, destination)
      else
        {:error, :enoent} -> stage_and_publish(source, destination)
        {:error, _reason} = error -> error
      end

    retry_vanished_winner(result, source, destination)
  end

  defp retry_vanished_winner({:error, :enoent}, source, destination),
    do: stage_and_publish(source, destination)

  defp retry_vanished_winner(result, _source, _destination), do: result

  defp stage_and_publish(source, destination) do
    suffix = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)
    staging = Path.join(Path.dirname(destination), @staging_prefix <> suffix)

    case File.open(staging, [:write, :binary, :raw, :exclusive]) do
      {:ok, output} ->
        try do
          with :ok <- copy_source(source, output),
               :ok <- :file.sync(output),
               :ok <- File.close(output) do
            publish(staging, destination)
          end
        after
          File.close(output)
          File.rm(staging)
        end

      {:error, _reason} = error ->
        error
    end
  end

  defp copy_source(source, output) do
    case File.open(source, [:read, :binary, :raw]) do
      {:ok, input} ->
        try do
          copy_chunks(input, output)
        after
          File.close(input)
        end

      {:error, _reason} = error ->
        error
    end
  end

  defp copy_chunks(input, output) do
    case :file.read(input, @copy_chunk_bytes) do
      {:ok, chunk} ->
        with :ok <- :file.write(output, chunk), do: copy_chunks(input, output)

      :eof ->
        :ok

      {:error, _reason} = error ->
        error
    end
  end

  # Creating a hard link is atomic and does not replace a competing winner.
  # EEXIST is success only for an identical, complete file, not a partial copy
  # left by an older uploader. Directory metadata durability after power loss
  # is filesystem-dependent; fsync here covers the staged contents only.
  defp publish(staging, destination) do
    case File.ln(staging, destination) do
      :ok -> :ok
      {:error, :eexist} -> compare_existing(staging, destination)
      {:error, _reason} = error -> error
    end
  end

  defp compare_existing(candidate, destination) do
    with :ok <- regular_file(destination),
         {:ok, existing} <- File.open(destination, [:read, :binary, :raw]) do
      try do
        compare_candidate(candidate, existing)
      after
        File.close(existing)
      end
    end
  end

  defp compare_candidate(candidate, existing) do
    case File.open(candidate, [:read, :binary, :raw]) do
      {:ok, input} ->
        try do
          compare_chunks(input, existing)
        after
          File.close(input)
        end

      {:error, _reason} = error ->
        error
    end
  end

  defp compare_chunks(input, existing) do
    case {:file.read(input, @copy_chunk_bytes), :file.read(existing, @copy_chunk_bytes)} do
      {{:ok, chunk}, {:ok, chunk}} -> compare_chunks(input, existing)
      {:eof, :eof} -> :ok
      {{:error, reason}, _right} -> {:error, reason}
      {_left, {:error, reason}} -> {:error, reason}
      _different -> {:error, :eexist}
    end
  end
end

# End of local_store.ex
