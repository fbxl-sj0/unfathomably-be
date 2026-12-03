# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: upload.ex
# Purpose: Validate media bytes and hand complete temporary files to the uploader.
# Owns upload limits, filters, metadata and storage URL construction.
# Does not authenticate HTTP requests or select storage from client form fields.

defmodule Pleroma.Upload do
  @moduledoc """
  Manage user uploads

  Options:
  * `:type`: presets for activity type (defaults to Document) and size limits from app configuration
  * `:description`: upload alternative text
  * `:base_url`: override base url
  * `:uploader`: override uploader
  * `:filters`: override filters
  * `:size_limit`: override size limit
  * `:activity_type`: override activity type

  The `%Pleroma.Upload{}` struct: all documented fields are meant to be overwritten in filters:

  * `:id` - the upload id.
  * `:name` - the upload file name.
  * `:path` - the upload path: set at first to `id/name` but can be changed. Keep in mind that the path
    is once created permanent and changing it (especially in uploaders) is probably a bad idea!
  * `:tempfile` - path to the temporary file. Prefer in-place changes on the file rather than changing the
  path as the temporary file is also tracked by `Plug.Upload{}` and automatically deleted once the request is over.
  * `:width` - width of the media in pixels
  * `:height` - height of the media in pixels
  * `:blurhash` - string hash of the image encoded with the blurhash algorithm (https://blurha.sh/)
  * `:size` - media size in bytes
  * `:duration` - audio duration as an XML Schema day-time duration
  * `:bitrate` - audio bitrate in bits per second

  Related behaviors:

  * `Pleroma.Uploaders.Uploader`
  * `Pleroma.Upload.Filter`

  """
  alias Ecto.UUID
  alias Pleroma.Config
  alias Pleroma.Maps
  alias Pleroma.Web.ActivityPub.Utils
  require Logger

  @type source ::
          Plug.Upload.t()
          | (data_uri_string :: String.t())
          | {:from_local, name :: String.t(), id :: String.t(), path :: String.t()}
          | map()

  @type option ::
          {:type, :avatar | :banner | :background}
          | {:description, String.t()}
          | {:activity_type, String.t()}
          | {:size_limit, nil | non_neg_integer()}
          | {:uploader, module()}
          | {:filters, [module()]}

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          tempfile: String.t(),
          content_type: String.t(),
          width: integer(),
          height: integer(),
          blurhash: String.t(),
          size: non_neg_integer(),
          duration: String.t(),
          bitrate: non_neg_integer(),
          description: String.t(),
          path: String.t()
        }
  defstruct [
    :id,
    :name,
    :tempfile,
    :content_type,
    :width,
    :height,
    :blurhash,
    :size,
    :duration,
    :bitrate,
    :description,
    :path
  ]

  defp get_description(upload) do
    case {upload.description, Pleroma.Config.get([Pleroma.Upload, :default_description])} do
      {description, _} when is_binary(description) -> description
      {_, :filename} -> upload.name
      {_, str} when is_binary(str) -> str
      _ -> ""
    end
  end

  @spec store(source, options :: [option()]) :: {:ok, map()} | {:error, any()}
  @doc "Store a file. If using a `Plug.Upload{}` as the source, be sure to use `Majic.Plug` to ensure its content_type and filename is correct."
  def store(upload, opts \\ []) do
    opts = get_opts(opts)

    with {:ok, %__MODULE__{} = upload} <- prepare_upload(upload, opts),
         {:ok, %__MODULE__{} = upload} <- check_image_upload(upload, opts),
         upload = %__MODULE__{upload | path: upload.path || "#{upload.id}/#{upload.name}"},
         {:ok, upload} <- Pleroma.Upload.Filter.filter(opts.filters, upload),
         {:ok, upload} <- verify_filtered_upload(upload, opts),
         description = get_description(upload),
         {_, true} <-
           {:description_limit,
            String.length(description) <= Pleroma.Config.get([:instance, :description_limit])},
         {:ok, url_spec} <- Pleroma.Uploaders.Uploader.put_file(opts.uploader, upload) do
      {:ok,
       %{
         "id" => Utils.generate_object_id(),
         "type" => opts.activity_type,
         "mediaType" => upload.content_type,
         "url" => [
           %{
             "type" => "Link",
             "mediaType" => upload.content_type,
             "href" => url_from_spec(upload, opts.base_url, url_spec)
           }
           |> Maps.put_if_present("width", upload.width)
           |> Maps.put_if_present("height", upload.height)
         ],
         "name" => description
       }
       |> Maps.put_if_present("width", upload.width)
       |> Maps.put_if_present("height", upload.height)
       |> Maps.put_if_present("blurhash", upload.blurhash)
       |> Maps.put_if_present("size", upload.size)
       |> Maps.put_if_present("duration", upload.duration)
       |> Maps.put_if_present("bitrate", upload.bitrate)}
    else
      {:description_limit, _} ->
        {:error, :description_too_long}

      {:error, :invalid_image_type} ->
        {:error, :invalid_image_type}

      {:error, error} ->
        Logger.error(
          "#{__MODULE__} store (using #{inspect(opts.uploader)}) failed: #{inspect(error)}"
        )

        {:error, error}
    end
  end

  def char_unescaped?(char) do
    URI.char_unreserved?(char) or char == ?/
  end

  defp get_opts(opts) do
    uploader = Keyword.get(opts, :uploader, Config.get([__MODULE__, :uploader]))

    {size_limit, activity_type} =
      case Keyword.get(opts, :type) do
        :banner ->
          {Pleroma.Config.get!([:instance, :banner_upload_limit]), "Image"}

        :avatar ->
          {Pleroma.Config.get!([:instance, :avatar_upload_limit]), "Image"}

        :background ->
          {Pleroma.Config.get!([:instance, :background_upload_limit]), "Image"}

        _ ->
          {Pleroma.Config.get!([:instance, :upload_limit]), "Document"}
      end

    %{
      activity_type: Keyword.get(opts, :activity_type, activity_type),
      image_only: Keyword.get(opts, :type) in [:avatar, :banner, :background],
      size_limit: Keyword.get(opts, :size_limit, size_limit),
      uploader: uploader,
      filters: Keyword.get(opts, :filters, Pleroma.Config.get([__MODULE__, :filters])),
      description: Keyword.get(opts, :description),
      base_url: Keyword.get(opts, :base_url, base_url(uploader))
    }
  end

  # Filters can replace or enlarge the file after initial admission. Recheck
  # the final bytes before storage, and serialize their MIME/size rather than
  # stale filter metadata. This does not authorize replacing an existing file.
  defp verify_filtered_upload(%__MODULE__{} = upload, opts) do
    with {:ok, %File.Stat{type: :regular, size: size}} <- File.stat(upload.tempfile),
         :ok <- check_byte_count(size, opts.size_limit),
         {:ok, %{mime_type: content_type}} when is_binary(content_type) <-
           Majic.perform(upload.tempfile, pool: Pleroma.MajicPool) do
      if opts.image_only and not String.starts_with?(content_type, "image/") do
        {:error, :invalid_image_type}
      else
        {:ok, %__MODULE__{upload | content_type: content_type, size: size}}
      end
    else
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_upload}
    end
  end

  defp check_byte_count(size, limit)
       when is_integer(limit) and limit > 0 and size > limit,
       do: {:error, :file_too_large}

  defp check_byte_count(_size, _limit), do: :ok

  defp check_image_upload(%__MODULE__{tempfile: path} = upload, %{image_only: true}) do
    # Upload metadata must describe the bytes, not a client-provided MIME type.
    case Majic.perform(path, pool: Pleroma.MajicPool) do
      {:ok, %{mime_type: "image/" <> _ = content_type}} ->
        {:ok, %__MODULE__{upload | content_type: content_type}}

      {:ok, _} ->
        {:error, :invalid_image_type}

      {:error, _} = error ->
        error

      _ ->
        {:error, :invalid_image_type}
    end
  end

  defp check_image_upload(%__MODULE__{} = upload, _opts), do: {:ok, upload}

  defp prepare_upload(%Plug.Upload{} = file, opts) do
    with :ok <- check_file_size(file.path, opts.size_limit) do
      {:ok,
       %__MODULE__{
         id: UUID.generate(),
         name: file.filename,
         tempfile: file.path,
         content_type: file.content_type,
         description: opts.description
       }}
    end
  end

  defp prepare_upload(%{img: "data:image/" <> image_data}, opts) do
    # The data URI is supplied by the caller. A malformed subtype or Base64
    # payload must fail like an invalid image, not raise before MIME detection.
    with %{"data" => encoded} <-
           Regex.named_captures(~r/\A(?:jpeg|png|gif);base64,(?<data>.*)\z/s, image_data),
         {:ok, data} <- Base.decode64(encoded, ignore: :whitespace),
         :ok <- check_binary_size(data, opts.size_limit),
         {:ok, %{mime_type: content_type}} <-
           Majic.perform({:bytes, data}, pool: Pleroma.MajicPool),
         [ext | _] <- MIME.extensions(content_type),
         {:ok, tmp_path} <- tempfile_for_image(data) do
      hash = Base.encode16(:crypto.hash(:sha256, data), case: :lower)

      {:ok,
       %__MODULE__{
         id: UUID.generate(),
         name: hash <> "." <> ext,
         tempfile: tmp_path,
         content_type: content_type,
         description: opts.description
       }}
    else
      nil -> {:error, :invalid_image_type}
      :error -> {:error, :invalid_image_type}
      [] -> {:error, :invalid_image_type}
      error -> error
    end
  end

  # For Mix.Tasks.MigrateLocalUploads
  defp prepare_upload(%__MODULE__{tempfile: path} = upload, _opts) do
    with {:ok, %{mime_type: content_type}} <- Majic.perform(path, pool: Pleroma.MajicPool) do
      {:ok, %__MODULE__{upload | content_type: content_type}}
    end
  end

  defp check_binary_size(binary, size_limit)
       when is_integer(size_limit) and size_limit > 0 and byte_size(binary) > size_limit do
    {:error, :file_too_large}
  end

  defp check_binary_size(_, _), do: :ok

  defp check_file_size(path, size_limit) when is_integer(size_limit) and size_limit > 0 do
    with {:ok, %{size: size}} <- File.stat(path),
         true <- size <= size_limit do
      :ok
    else
      false -> {:error, :file_too_large}
      error -> error
    end
  end

  defp check_file_size(_, _), do: :ok

  # Creates a tempfile using the Plug.Upload Genserver which cleans them up
  # automatically.
  defp tempfile_for_image(data) do
    with {:ok, tmp_path} <- Plug.Upload.random_file("profile_pics") do
      # File.write closes its descriptor before returning. A unique Plug-owned
      # tempfile must contain every decoded byte before filters or storage run.
      case File.write(tmp_path, data, [:binary]) do
        :ok ->
          {:ok, tmp_path}

        {:error, _} = error ->
          File.rm(tmp_path)
          error
      end
    end
  end

  defp url_from_spec(%__MODULE__{name: name}, base_url, {:file, path}) do
    path =
      URI.encode(path, &char_unescaped?/1) <>
        if Pleroma.Config.get([__MODULE__, :link_name], false) do
          "?name=#{URI.encode(name, &char_unescaped?/1)}"
        else
          ""
        end

    [base_url, path]
    |> Path.join()
  end

  defp url_from_spec(_upload, _base_url, {:url, url}), do: url

  def base_url, do: base_url(Config.get([Pleroma.Upload, :uploader]))

  # Storage migration and trusted callers can choose a different adapter
  # without changing instance configuration. Its URL must follow that adapter.
  def base_url(uploader) do
    upload_base_url = Config.get([Pleroma.Upload, :base_url])
    public_endpoint = Config.get([uploader, :public_endpoint])

    case uploader do
      Pleroma.Uploaders.Local ->
        upload_base_url || Pleroma.Web.Endpoint.url() <> "/media/"

      Pleroma.Uploaders.S3 ->
        bucket = Config.get([Pleroma.Uploaders.S3, :bucket])
        truncated_namespace = Config.get([Pleroma.Uploaders.S3, :truncated_namespace])
        namespace = Config.get([Pleroma.Uploaders.S3, :bucket_namespace])

        bucket_with_namespace =
          cond do
            !is_nil(truncated_namespace) ->
              truncated_namespace

            !is_nil(namespace) ->
              namespace <> ":" <> bucket

            true ->
              bucket
          end

        s3_base_url = public_endpoint || upload_base_url

        cond do
          is_binary(s3_base_url) and is_binary(bucket_with_namespace) ->
            Path.join([s3_base_url, bucket_with_namespace])

          is_binary(s3_base_url) ->
            s3_base_url

          true ->
            Pleroma.Web.Endpoint.url() <> "/media/"
        end

      _ ->
        public_endpoint || upload_base_url || Pleroma.Web.Endpoint.url() <> "/media/"
    end
  end
end

# end of upload.ex
