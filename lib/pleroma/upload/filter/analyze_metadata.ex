# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably analyze_metadata.ex: Extract optional upload metadata through
# bounded commands and validated values. Does not reject otherwise valid media
# because a decoder/blurhash failed. Image, audio and video commands are
# confined; optional image derivatives live only in private scratch.

defmodule Pleroma.Upload.Filter.AnalyzeMetadata do
  @moduledoc """
  Extracts metadata about the upload, such as width/height
  """
  require Logger

  alias Pleroma.Helpers.ImageMetadata
  alias Pleroma.Helpers.MediaCommand

  @behaviour Pleroma.Upload.Filter

  @spec filter(Pleroma.Upload.t()) ::
          {:ok, :filtered, Pleroma.Upload.t()} | {:ok, :noop} | {:error, String.t()}
  def filter(%Pleroma.Upload{tempfile: file, content_type: "image" <> _} = upload) do
    case ImageMetadata.read(file) do
      {:ok, metadata} ->
        {:ok, :filtered, struct(upload, metadata)}

      {:error, :image_dimensions_exceeded} ->
        {:error, "Image exceeds the server's pixel or dimension limit"}

      {:error, reason} ->
        Logger.warning("#{__MODULE__}: image metadata failed: #{inspect(reason)}")
        {:ok, :noop}
    end
  end

  def filter(%Pleroma.Upload{tempfile: file, content_type: "video" <> _} = upload) do
    try do
      case media_dimensions(file) do
        {:ok, dimensions} ->
          {:ok, :filtered, struct(upload, dimensions)}

        {:error, reason} ->
          Logger.warning("#{__MODULE__}: video metadata failed: #{inspect(reason)}")
          {:ok, :noop}
      end
    rescue
      exception ->
        Logger.warning("#{__MODULE__}: video metadata failed: #{Exception.message(exception)}")
        {:ok, :noop}
    end
  end

  def filter(%Pleroma.Upload{tempfile: file, content_type: "audio" <> _} = upload) do
    case audio_metadata(file) do
      {:ok, metadata} ->
        {:ok, :filtered, struct(upload, metadata)}

      {:error, reason} ->
        Logger.warning("#{__MODULE__}: audio metadata failed: #{inspect(reason)}")
        {:ok, :noop}
    end
  rescue
    exception ->
      Logger.warning("#{__MODULE__}: audio metadata failed: #{Exception.message(exception)}")
      {:ok, :noop}
  end

  def filter(_), do: {:ok, :noop}

  defp media_dimensions(file) do
    with executable when is_binary(executable) <- System.find_executable("ffprobe"),
         args = [
           "-protocol_whitelist",
           "file,pipe",
           "-v",
           "error",
           "-select_streams",
           "v:0",
           "-show_entries",
           "stream=width,height",
           "-of",
           "json",
           file
         ],
         {:ok, result} <- MediaCommand.run_readonly(executable, args, read_paths: [file]),
         {:ok, %{"streams" => [%{"width" => width, "height" => height} | _]}} <-
           Jason.decode(result),
         true <- is_integer(width) and width > 0 and is_integer(height) and height > 0 do
      {:ok, %{width: width, height: height}}
    else
      nil -> {:error, {:ffprobe, :command_not_found}}
      {:error, _} = error -> error
      _ -> {:error, :invalid_video_metadata}
    end
  end

  defp audio_metadata(file) do
    with executable when is_binary(executable) <- System.find_executable("ffprobe"),
         {:ok, result} <-
           MediaCommand.run_readonly(
             executable,
             [
               "-protocol_whitelist",
               "file,pipe",
               "-v",
               "error",
               "-show_entries",
               "format=duration,bit_rate",
               "-of",
               "json",
               file
             ],
             read_paths: [file]
           ),
         {:ok, %{"format" => format}} <- Jason.decode(result),
         {:ok, %{size: size}} <- File.stat(file),
         {:ok, duration} <- positive_float(format["duration"]),
         bitrate when is_integer(bitrate) and bitrate > 0 <-
           positive_integer(format["bit_rate"]) || round(size * 8 / duration) do
      {:ok,
       %{
         bitrate: bitrate,
         duration: day_time_duration(duration),
         size: size
       }}
    else
      nil -> {:error, {:ffprobe, :command_not_found}}
      {:error, _reason} = error -> error
      other -> {:error, {:invalid_audio_metadata, other}}
    end
  end

  defp positive_float(value) when is_binary(value) do
    case Float.parse(value) do
      {number, ""} when number > 0 -> {:ok, number}
      _result -> {:error, :invalid_duration}
    end
  end

  defp positive_float(_value), do: {:error, :invalid_duration}

  defp positive_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} when number > 0 -> number
      _result -> nil
    end
  end

  defp positive_integer(_value), do: nil

  defp day_time_duration(duration) do
    seconds =
      duration
      |> :erlang.float_to_binary(decimals: 6)
      |> String.trim_trailing("0")
      |> String.trim_trailing(".")

    "PT#{seconds}S"
  end
end

# End of analyze_metadata.ex
