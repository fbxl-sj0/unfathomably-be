# Unfathomably BE: media_transform.ex
# Adapt modifying upload tools to bounded, confined working copies.
# Owns codec argument compatibility and bounded binary streaming into a private stage.
# AtomicMediaFile owns host replacement; MediaCommand owns process lifetime.

defmodule Pleroma.Helpers.MediaTransform do
  @moduledoc """
  Runs media edits in private scratch, then commits successful bytes atomically.

  The original and driver are read-only grants. Neither the codec nor its
  delegates can write the original, staging file or its host directory.
  Diagnostic output is separate from the resulting image bytes.
  """

  alias Pleroma.Helpers.AtomicMediaFile
  alias Pleroma.Helpers.MediaCommand

  @maximum_bytes 64 * 1024 * 1024
  @scratch_bytes 256 * 1024 * 1024

  # The distribution FFmpeg is identical across the HA nodes. An FFmpeg from
  # PATH may lack the AV1 encoder. The sandbox owns the muxer's output file.
  def avif_preview(path, size, options) when is_integer(size) and size in 1..1600 do
    driver = Application.app_dir(:pleroma, "priv/media_transform.py")
    executable = "/usr/bin/ffmpeg"

    filter =
      "scale='min(iw,#{size})':'min(ih,#{size})':" <>
        "force_original_aspect_ratio=decrease:force_divisible_by=2"

    arguments = [
      "-I",
      driver,
      "--kind",
      "avif",
      "--input",
      path,
      "--tool",
      executable,
      "--",
      "-vf",
      filter,
      "-pix_fmt",
      "yuv420p",
      "-frames:v",
      "1",
      "-an",
      "-map_metadata",
      "-1",
      "-c:v",
      "librav1e",
      "-threads:v",
      "1",
      "-speed",
      "10",
      "-qp",
      "95",
      "-f",
      "avif"
    ]

    MediaCommand.run_readonly("python3", arguments,
      read_paths: [path, driver],
      scratch_bytes: 64 * 1024 * 1024,
      timeout: Keyword.fetch!(options, :timeout),
      max_output_bytes: Keyword.fetch!(options, :max_output_bytes)
    )
  end

  def mogrify(path, operations) when is_list(operations) and length(operations) <= 128 do
    with {:ok, arguments, format} <- mogrify_arguments(operations) do
      # Bound ImageMagick's own caches as well as the containing tmpfs. These
      # limits precede configured operations, matching ordinary CLI ordering.
      limits = [
        "-limit",
        "memory",
        "256MiB",
        "-limit",
        "map",
        "64MiB",
        "-limit",
        "disk",
        "128MiB",
        "-limit",
        "thread",
        "2"
      ]

      run(path, :mogrify, limits ++ arguments, output_format: format)
    end
  rescue
    exception in [ArgumentError, FunctionClauseError, Protocol.UndefinedError] ->
      {:error, {:invalid_mogrify_arguments, Exception.message(exception)}}
  end

  def mogrify(_path, _operations), do: {:error, :invalid_mogrify_arguments}

  def run(path, kind, arguments, options \\ [])

  def run(path, kind, arguments, options)
      when is_binary(path) and kind in [:mogrify, :exiftool] and is_list(arguments) and
             is_list(options) do
    AtomicMediaFile.replace_stream(
      path,
      fn device -> run_codec(path, kind, arguments, options, device) end,
      options
    )
  end

  def run(_path, _kind, _arguments, _options), do: {:error, :invalid_media_transform}

  defp run_codec(path, kind, arguments, options, device) do
    driver = Application.app_dir(:pleroma, "priv/media_transform.py")
    maximum = Keyword.get(options, :max_bytes, @maximum_bytes)
    format = Keyword.get(options, :output_format)

    with true <- File.regular?(driver),
         {:ok, executable, argv0, prefix} <- tool(kind),
         true <- valid_arguments?(prefix ++ arguments),
         true <- valid_format?(format) do
      format_arguments = if format, do: ["--format", format], else: []

      command_arguments =
        [
          "-I",
          driver,
          "--kind",
          Atom.to_string(kind),
          "--input",
          Path.expand(path),
          "--tool",
          executable,
          "--argv0",
          argv0
        ] ++
          format_arguments ++ ["--"] ++ prefix ++ arguments

      case MediaCommand.run_readonly_to_device("python3", command_arguments, device,
             read_paths: [Path.expand(path), driver, executable],
             scratch_bytes: @scratch_bytes,
             timeout: Keyword.get(options, :timeout, 5_000),
             max_output_bytes: maximum
           ) do
        {:ok, :streamed} -> :ok
        {:error, {:command_failed, status, diagnostic}} -> decode_error(diagnostic, status)
        {:error, _} = error -> error
      end
    else
      false -> {:error, :invalid_media_transform}
      {:error, _} = error -> error
    end
  end

  defp decode_error(diagnostic, status) do
    case Jason.decode(diagnostic) do
      {:ok, %{"status" => "error"} = error} ->
        {:error,
         {:media_transform_failed, error["reason"], error["exit_code"] || status,
          String.slice(error["diagnostic"] || "", 0, 16_384)}}

      _other ->
        {:error,
         {:media_transform_failed, "codec_failed", status, bounded_diagnostic(diagnostic)}}
    end
  end

  defp bounded_diagnostic(diagnostic) do
    if String.valid?(diagnostic),
      do: String.slice(diagnostic, 0, 16_384),
      else: "media helper returned non-text diagnostic output"
  end

  defp tool(:exiftool), do: MediaCommand.executable_info("exiftool", [])

  defp tool(:mogrify) do
    config = Application.get_env(:mogrify, :mogrify_command, [])

    if is_list(config) and Keyword.keyword?(config) do
      MediaCommand.executable_info(
        Keyword.get(config, :path) || "mogrify",
        Keyword.get(config, :args, [])
      )
    else
      {:error, :invalid_mogrify_command}
    end
  end

  defp valid_arguments?(arguments) do
    length(arguments) <= 512 and
      Enum.all?(arguments, fn value ->
        is_binary(value) and String.valid?(value) and :binary.match(value, <<0>>) == :nomatch
      end)
  end

  defp valid_format?(nil), do: true

  defp valid_format?(format) when is_binary(format),
    do: Regex.match?(~r/\A[A-Za-z0-9]{1,16}\z/, format)

  defp valid_format?(_format), do: false

  defp mogrify_arguments(operations) do
    arguments = Enum.flat_map(operations, &normalize_operation/1)

    format =
      Enum.reduce(operations, nil, fn
        {action, value}, _previous when action in [:format, "format", "-format"] ->
          to_string(value)

        _operation, previous ->
          previous
      end)

    if valid_arguments?(arguments) and valid_format?(format),
      do: {:ok, arguments, format},
      else: {:error, :invalid_mogrify_arguments}
  end

  # Preserve the installed Mogrify 0.9 argument-vector conventions. In
  # particular annotate's text stays one argument, and morphology is tokenized.
  # No expression is passed to a shell or converted to a dynamically created atom.
  defp normalize_operation({:image_operator, value}), do: String.split(value)

  defp normalize_operation({"annotate", value}),
    do: ["-annotate" | String.split(value, " ", parts: 2)]

  defp normalize_operation({"morphology", value}), do: ["-morphology" | String.split(value)]
  defp normalize_operation({"histogram:" <> value, nil}), do: ["histogram:" <> value]

  defp normalize_operation({action, value}) when action in ["pango", "plasma", "canvas"],
    do: [action <> ":" <> to_string(value)]

  defp normalize_operation({"stdout", value}), do: [to_string(value)]
  defp normalize_operation({:limit, value}), do: ["-limit" | String.split(value)]
  defp normalize_operation({"+" <> action, nil}), do: ["+" <> action]
  defp normalize_operation({"-" <> action, nil}), do: ["-" <> action]
  defp normalize_operation({action, nil}), do: ["-" <> to_string(action)]
  defp normalize_operation({"+" <> action, value}), do: ["+" <> action, to_string(value)]
  defp normalize_operation({"-" <> action, value}), do: ["-" <> action, to_string(value)]
  defp normalize_operation({action, value}), do: ["-" <> to_string(action), to_string(value)]
end

# end of media_transform.ex
