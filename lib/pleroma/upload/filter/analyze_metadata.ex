# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Upload.Filter.AnalyzeMetadata do
  @moduledoc """
  Extracts metadata about the upload, such as width/height
  """
  require Logger

  @behaviour Pleroma.Upload.Filter

  @spec filter(Pleroma.Upload.t()) ::
          {:ok, :filtered, Pleroma.Upload.t()} | {:ok, :noop} | {:error, String.t()}
  def filter(%Pleroma.Upload{tempfile: file, content_type: "image" <> _} = upload) do
    try do
      image =
        file
        |> Mogrify.open()
        |> Mogrify.verbose()

      upload =
        upload
        |> Map.put(:width, image.width)
        |> Map.put(:height, image.height)
        |> Map.put(:blurhash, get_blurhash(file))

      {:ok, :filtered, upload}
    rescue
      e in ErlangError ->
        Logger.warning("#{__MODULE__}: #{inspect(e)}")
        {:ok, :noop}
    end
  end

  def filter(%Pleroma.Upload{tempfile: file, content_type: "video" <> _} = upload) do
    try do
      result = media_dimensions(file)

      upload =
        upload
        |> Map.put(:width, result.width)
        |> Map.put(:height, result.height)

      {:ok, :filtered, upload}
    rescue
      e in ErlangError ->
        Logger.warning("#{__MODULE__}: #{inspect(e)}")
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

  defp get_blurhash(file) do
    try do
      with {:ok, blurhash} <- :eblurhash.magick(file) do
        blurhash
      else
        _ -> get_blurhash_with_commands(file)
      end
    rescue
      e in ErlangError ->
        Logger.warning("#{__MODULE__}: blurhash metadata failed: #{inspect(e)}")
        nil
    catch
      kind, reason ->
        Logger.warning("#{__MODULE__}: blurhash metadata failed: #{inspect({kind, reason})}")
        nil
    end
  end

  # eblurhash shells out with POSIX single-quote escaping. That is correct on
  # Unix, but cmd.exe treats those quotes as filename characters. System.cmd/3
  # keeps each filename as a separate argument and also handles paths with
  # spaces on Windows.
  defp get_blurhash_with_commands(file) do
    with convert when is_binary(convert) <-
           System.find_executable("magick") || System.find_executable("convert"),
         identify when is_binary(identify) <- System.find_executable("identify"),
         encoder when is_binary(encoder) <- blurhash_executable() do
      thumbnail =
        Path.join(
          System.tmp_dir!(),
          "unfathomably-blurhash-#{System.unique_integer([:positive])}.gif"
        )

      try do
        with {_output, 0} <-
               System.cmd(convert, [
                 file,
                 "-quantize",
                 "YUV",
                 "+dither",
                 "-colors",
                 "256",
                 "-thumbnail",
                 "20x20",
                 thumbnail
               ]),
             {dimensions, 0} <- System.cmd(identify, ["-format", "%w %h", thumbnail]),
             [width, height] <-
               dimensions |> String.split() |> Enum.map(&String.to_integer/1),
             maximum when maximum > 0 <- max(width, height),
             x_components <- max(round(width * 5 / maximum), 1),
             y_components <- max(round(height * 5 / maximum), 1),
             {blurhash, 0} <-
               System.cmd(encoder, [
                 Integer.to_string(x_components),
                 Integer.to_string(y_components),
                 thumbnail
               ]),
             blurhash when blurhash != "" <- String.trim(blurhash) do
          blurhash
        else
          _ -> nil
        end
      after
        File.rm(thumbnail)
      end
    else
      _ -> nil
    end
  end

  defp blurhash_executable do
    base = :eblurhash |> :code.priv_dir() |> List.to_string() |> Path.join("blurhash")

    [base, base <> ".exe"]
    |> Enum.find(&File.regular?/1)
  end

  defp media_dimensions(file) do
    with executable when is_binary(executable) <- System.find_executable("ffprobe"),
         args = [
           "-v",
           "error",
           "-show_entries",
           "stream=width,height",
           "-of",
           "csv=p=0:s=x",
           file
         ],
         {result, 0} <- System.cmd(executable, args),
         [width, height] <-
           String.split(String.trim(result), "x") |> Enum.map(&String.to_integer(&1)) do
      %{width: width, height: height}
    else
      nil -> {:error, {:ffprobe, :command_not_found}}
      {:error, _} = error -> error
    end
  end

  defp audio_metadata(file) do
    with executable when is_binary(executable) <- System.find_executable("ffprobe"),
         {result, 0} <-
           System.cmd(executable, [
             "-v",
             "error",
             "-show_entries",
             "format=duration,bit_rate",
             "-of",
             "json",
             file
           ]),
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
      {_output, status} when is_integer(status) -> {:error, {:ffprobe, status}}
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
