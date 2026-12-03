# Unfathomably emoji storage
# File: atomic_install.ex
# Purpose: Publish complete emoji files without replacing a concurrent winner.
# Owns temporary file lifetime and no-clobber publication, not HTTP or admission.

defmodule Pleroma.Emoji.AtomicInstall do
  @spec write_new(binary(), Path.t()) ::
          {:ok, :created | :existing} | {:error, File.posix()}
  def write_new(body, path) when is_binary(body) and is_binary(path) and path != "" do
    # Random names are independent of a BE node's VM-local integer sequence.
    # Keep staging beside the destination so the hard link stays on one filesystem.
    token = :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)
    temporary_path = path <> ".tmp-" <> token

    with {:ok, device} <- File.open(temporary_path, [:write, :binary, :exclusive]) do
      try do
        with :ok <- IO.binwrite(device, body),
             :ok <- File.close(device) do
          publish(temporary_path, path)
        end
      after
        # Only an exclusively created file belongs to this writer. Never clean
        # a path for which the exclusive open itself failed.
        _ = File.close(device)
        _ = File.rm(temporary_path)
      end
    end
  end

  def write_new(_body, _path), do: {:error, :einval}

  defp publish(temporary_path, path) do
    # Unlike rename, link creation cannot replace an existing directory entry.
    # This protects against writers outside the worker's Erlang global lock.
    # Do not fall back to an overwriting rename on unsupported filesystems.
    case File.ln(temporary_path, path) do
      :ok ->
        {:ok, :created}

      {:error, :eexist} ->
        case File.lstat(path) do
          {:ok, %File.Stat{type: :regular}} -> {:ok, :existing}
          {:ok, _stat} -> {:error, :eexist}
          {:error, _reason} = error -> error
        end

      {:error, _reason} = error ->
        error
    end
  end
end

# end of atomic_install.ex
