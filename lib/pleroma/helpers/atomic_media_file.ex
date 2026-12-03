# Unfathomably BE: atomic_media_file.ex
# Validate and atomically replace a worker-owned temporary upload.
# Owns original-file checks, permissions and same-filesystem commit/cleanup.
# Does not execute codecs, publish media or manage shared durable storage.

defmodule Pleroma.Helpers.AtomicMediaFile do
  @moduledoc """
  Commits successful media transforms without exposing originals to decoders.

  The upload worker must exclusively own its temporary file. Identity and hash
  checks detect incidental changes; they are not a lock against a hostile local
  process with the same uid. Codecs must run separately with read-only grants.
  """

  alias Pleroma.Helpers.MediaStageLease

  @maximum_bytes 64 * 1024 * 1024
  @hash_chunk_bytes 64 * 1024

  @spec replace_stream(
          String.t(),
          (IO.device() -> :ok | {:ok, term()} | {:error, term()}),
          keyword()
        ) ::
          :ok | {:error, term()}
  def replace_stream(path, transform, options \\ [])

  def replace_stream(path, transform, options)
      when is_binary(path) and is_function(transform, 1) and is_list(options) do
    maximum = Keyword.get(options, :max_bytes, @maximum_bytes)
    smaller = Keyword.get(options, :only_smaller, false)

    with true <- Keyword.keyword?(options),
         true <- is_integer(maximum) and maximum > 0 and maximum <= @maximum_bytes,
         true <- is_boolean(smaller),
         {:ok, original} <- File.lstat(path, time: :posix),
         :ok <- validate_original(original, maximum),
         {:ok, digest} <- hash_file(path, maximum),
         {:ok, lease} <- MediaStageLease.reserve(path) do
      try do
        commit_stream_reserved(path, transform, original, digest, maximum, smaller, lease.stage)
      after
        MediaStageLease.release(lease)
      end
    else
      false -> {:error, :invalid_transform_options}
      {:error, _} = error -> error
    end
  rescue
    exception ->
      {:error, {:transform_exception, String.slice(Exception.message(exception), 0, 512)}}
  end

  def replace_stream(_path, _transform, _options), do: {:error, :invalid_transform_options}

  @spec replace(String.t(), (-> {:ok, binary()} | {:error, term()}), keyword()) ::
          :ok | {:error, term()}
  def replace(path, transform, options \\ [])

  def replace(path, transform, options)
      when is_binary(path) and is_function(transform, 0) and is_list(options) do
    maximum = Keyword.get(options, :max_bytes, @maximum_bytes)
    smaller = Keyword.get(options, :only_smaller, false)

    with true <- Keyword.keyword?(options),
         true <- is_integer(maximum) and maximum > 0 and maximum <= @maximum_bytes,
         true <- is_boolean(smaller),
         {:ok, original} <- File.lstat(path, time: :posix),
         :ok <- validate_original(original, maximum),
         {:ok, digest} <- hash_file(path, maximum),
         {:ok, output} <- invoke(transform),
         :ok <- validate_output(output, maximum),
         :ok <- unchanged(path, original, digest, maximum) do
      if smaller and byte_size(output) >= original.size do
        :ok
      else
        commit(path, output, original, digest, maximum)
      end
    else
      false -> {:error, :invalid_transform_options}
      {:error, _} = error -> error
    end
  rescue
    exception ->
      {:error, {:transform_exception, String.slice(Exception.message(exception), 0, 512)}}
  end

  def replace(_path, _transform, _options), do: {:error, :invalid_transform_options}

  defp validate_original(%File.Stat{type: :regular, size: size}, maximum)
       when size <= maximum,
       do: :ok

  defp validate_original(%File.Stat{type: :regular}, _maximum),
    do: {:error, :transform_input_too_large}

  defp validate_original(_stat, _maximum), do: {:error, :invalid_transform_input}

  defp validate_output(output, maximum) when is_binary(output) and byte_size(output) > 0 do
    if byte_size(output) <= maximum, do: :ok, else: {:error, :transform_output_too_large}
  end

  defp validate_output(_output, _maximum), do: {:error, :invalid_transform_output}

  defp invoke(transform) do
    case transform.() do
      {:ok, _output} = result -> result
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_transform_result}
    end
  end

  defp unchanged(path, original, digest, maximum) do
    with {:ok, current} <- File.lstat(path, time: :posix),
         true <- same_identity?(original, current),
         {:ok, current_digest} <- hash_file(path, maximum),
         true <- digest == current_digest do
      :ok
    else
      _other -> {:error, :transform_input_changed}
    end
  end

  defp same_identity?(left, right) do
    right.type == :regular and
      {left.inode, left.major_device, left.minor_device, left.size, left.mtime, left.ctime,
       left.uid, left.gid, left.mode} ==
        {right.inode, right.major_device, right.minor_device, right.size, right.mtime,
         right.ctime, right.uid, right.gid, right.mode}
  end

  defp hash_file(path, maximum) do
    case File.open(path, [:read, :binary]) do
      {:ok, device} ->
        try do
          hash_chunks(device, :crypto.hash_init(:sha256), 0, maximum)
        after
          File.close(device)
        end

      {:error, _} = error ->
        error
    end
  end

  defp hash_chunks(device, state, bytes, maximum) do
    case IO.binread(device, @hash_chunk_bytes) do
      :eof ->
        {:ok, :crypto.hash_final(state)}

      {:error, _} = error ->
        error

      data when byte_size(data) + bytes <= maximum ->
        hash_chunks(device, :crypto.hash_update(state, data), bytes + byte_size(data), maximum)

      _other ->
        {:error, :transform_input_too_large}
    end
  end

  defp commit(path, output, original, digest, maximum) do
    # The sibling name keeps rename on one filesystem. The decoder never sees
    # this staging file or a writable host directory. No second full backup is
    # needed: the original is left in place until this final atomic operation.
    with {:ok, lease} <- MediaStageLease.reserve(path) do
      try do
        commit_reserved(path, output, original, digest, maximum, lease.stage)
      after
        MediaStageLease.release(lease)
      end
    end
  end

  defp commit_reserved(path, output, original, digest, maximum, stage) do
    case File.open(stage, [:write, :binary, :exclusive]) do
      {:ok, device} ->
        try do
          with :ok <- write_candidate(device, stage, output),
               :ok <- preserve_owner(stage, original),
               :ok <- File.chmod(stage, Bitwise.band(original.mode, 0o777)),
               :ok <- unchanged(path, original, digest, maximum),
               :ok <- File.rename(stage, path) do
            :ok
          end
        after
          File.close(device)
          File.rm(stage)
        end

      {:error, _} = error ->
        error
    end
  end

  defp write_candidate(device, stage, output) do
    with :ok <- File.chmod(stage, 0o600),
         :ok <- IO.binwrite(device, output),
         :ok <- :file.sync(device),
         do: :ok
  end

  defp commit_stream_reserved(path, transform, original, digest, maximum, smaller, stage) do
    case File.open(stage, [:write, :binary, :exclusive]) do
      {:ok, device} ->
        try do
          with :ok <- File.chmod(stage, 0o600),
               :ok <- invoke_stream(transform, device),
               :ok <- :file.sync(device),
               {:ok, output} <- File.stat(stage),
               :ok <- validate_stream_output(output, maximum) do
            if smaller and output.size >= original.size do
              :ok
            else
              with :ok <- preserve_owner(stage, original),
                   :ok <- File.chmod(stage, Bitwise.band(original.mode, 0o777)),
                   :ok <- unchanged(path, original, digest, maximum),
                   :ok <- File.rename(stage, path) do
                :ok
              end
            end
          end
        after
          File.close(device)
          File.rm(stage)
        end

      {:error, _} = error ->
        error
    end
  end

  defp invoke_stream(transform, device) do
    case transform.(device) do
      :ok -> :ok
      {:ok, _result} -> :ok
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_transform_result}
    end
  end

  defp validate_stream_output(%File.Stat{type: :regular, size: size}, maximum)
       when size > 0 and size <= maximum,
       do: :ok

  defp validate_stream_output(%File.Stat{size: size}, maximum) when size > maximum,
    do: {:error, :transform_output_too_large}

  defp validate_stream_output(_stat, _maximum), do: {:error, :invalid_transform_output}

  defp preserve_owner(stage, original) do
    with {:ok, current} <- File.stat(stage),
         :ok <- if(current.uid == original.uid, do: :ok, else: File.chown(stage, original.uid)),
         :ok <- if(current.gid == original.gid, do: :ok, else: File.chgrp(stage, original.gid)),
         do: :ok
  end
end

# end of atomic_media_file.ex
