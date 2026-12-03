# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: s3.ex
# Purpose: Store and resolve media through the operator-selected S3 bucket.
# Owns legacy key mapping and request dispatch, not avatar or HA policy.
# Local copies are not removed by this adapter.

defmodule Pleroma.Uploaders.S3 do
  @behaviour Pleroma.Uploaders.Uploader
  require Logger

  alias Pleroma.Config
  alias Pleroma.Web.MediaProxy

  # The file name is re-encoded with S3's constraints here to comply with previous
  # links with less strict filenames
  @impl true
  def get_file(file) do
    url =
      [Pleroma.Upload.base_url(__MODULE__), strict_encode(URI.decode(file))]
      |> Path.join()
      |> maybe_proxy_url()

    {:ok, {:url, url}}
  end

  @impl true
  def put_file(%Pleroma.Upload{} = upload) do
    config = Config.get([__MODULE__])
    bucket = Keyword.get(config, :bucket)
    streaming = Keyword.get(config, :streaming_enabled)

    with {:ok, s3_name} <- file_key(upload.path),
         :ok <- regular_source(upload.tempfile),
         {:ok, operation} <- upload_operation(upload, bucket, s3_name, streaming),
         {:ok, _result} <- ex_aws().request(operation) do
      {:ok, file_spec(s3_name)}
    else
      error ->
        Logger.error("#{__MODULE__}: #{inspect(error)}")
        {:error, "S3 Upload failed"}
    end
  end

  defp upload_operation(upload, bucket, s3_name, true) do
    operation =
      upload.tempfile
      |> ExAws.S3.Upload.stream_file()
      |> ExAws.S3.upload(bucket, s3_name,
        acl: :public_read,
        content_type: upload.content_type
      )

    operation =
      if Application.get_env(:tesla, :adapter) == Tesla.Adapter.Gun do
        # Leave one second beyond the upload pool timeout for the S3 retry path.
        timeout = Pleroma.HTTP.AdapterHelper.Gun.pool_timeout(:upload) + 1_000
        %{operation | opts: Keyword.put(operation.opts, :timeout, timeout)}
      else
        operation
      end

    {:ok, operation}
  end

  defp upload_operation(upload, bucket, s3_name, _streaming) do
    with {:ok, bytes} <- File.read(upload.tempfile) do
      {:ok,
       ExAws.S3.put_object(bucket, s3_name, bytes,
         acl: :public_read,
         content_type: upload.content_type
       )}
    end
  end

  defp regular_source(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :regular}} -> :ok
      {:error, _reason} = error -> error
      _other -> {:error, :einval}
    end
  end

  # S3's legacy sanitizer is deliberately retained for existing media URLs.
  # New uploads return the actual stored key. Migration cannot accept a lossy
  # transformation, because original local URLs must remain distinct/readable.
  @impl true
  def supports_migration_path?(path) do
    case file_key(path) do
      {:ok, ^path} -> true
      _other -> false
    end
  end

  defp file_key(path) when is_binary(path) do
    parts = String.split(path, "/")

    if String.valid?(path) and not String.contains?(path, ["\\", <<0>>]) and
         Enum.all?(parts, fn part ->
           part not in ["", ".", ".."] and
             not Pleroma.Uploaders.LocalStore.reserved_name?(part)
         end) do
      key = strict_encode(path)

      # AWS S3 limits an object key to 1,024 UTF-8 bytes, not characters.
      if byte_size(key) in 1..1024, do: {:ok, key}, else: {:error, :einval}
    else
      {:error, :einval}
    end
  end

  defp file_key(_path), do: {:error, :einval}

  @impl true
  def delete_file(file) do
    op =
      [__MODULE__, :bucket]
      |> Config.get()
      |> ExAws.S3.delete_object(file)

    case ex_aws().request(op) do
      {:ok, %{status_code: 204}} -> :ok
      error -> {:error, inspect(error)}
    end
  end

  defp ex_aws do
    Config.get([__MODULE__, :ex_aws_impl]) || ExAws
  end

  defp file_spec(s3_name) do
    if force_media_proxy?() do
      url =
        [Pleroma.Upload.base_url(__MODULE__), s3_name]
        |> Path.join()
        |> MediaProxy.url()

      {:url, url}
    else
      {:file, s3_name}
    end
  end

  defp maybe_proxy_url(url) do
    if force_media_proxy?(), do: MediaProxy.url(url), else: url
  end

  defp force_media_proxy? do
    Config.get([__MODULE__, :force_media_proxy], false)
  end

  @regex Regex.compile!("[^0-9a-zA-Z!.*/'()_-]")
  def strict_encode(name) do
    String.replace(name, @regex, "-")
  end
end

# end of s3.ex
