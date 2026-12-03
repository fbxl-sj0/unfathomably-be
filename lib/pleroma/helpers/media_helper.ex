# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# Unfathomably media_helper.ex: Fetch bounded preview inputs and transform them
# through confined, deadline-bound media commands. Does not own the
# uploader's durable storage/HA replication policy.

defmodule Pleroma.Helpers.MediaHelper do
  @moduledoc """
  Handles common media-related operations.
  """

  alias Pleroma.Config
  alias Pleroma.Helpers.MediaCommand
  alias Pleroma.HTTP

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)

  # Remote JPEG XL dimensions are untrusted. Bound decoded pixels and preview
  # dimensions before handing the bytes to FFmpeg.
  @max_jxl_pixels 40_000_000
  @max_jxl_preview_dimension 4096
  # Keep the executable search bounded for machines with long PATH values.
  @max_jxl_ffmpeg_path_entries 16
  @jpegxl_ffmpeg_cache_key {__MODULE__, :jpegxl_ffmpeg_executable}

  def missing_dependencies do
    missing =
      Enum.reduce(
        [imagemagick: image_converter(), ffmpeg: System.find_executable("ffmpeg")],
        [],
        fn {sym, executable}, acc ->
          if is_binary(executable) do
            acc
          else
            [sym | acc]
          end
        end
      )

    missing = if MediaCommand.timeout_available?(), do: missing, else: [:media_timeout | missing]

    if MediaCommand.readonly_dependencies_available?(),
      do: missing,
      else: [:media_sandbox | missing]
  end

  def image_resize(url, options) do
    ConcurrentLimiter.limit(__MODULE__, fn -> do_image_resize(url, options) end)
  end

  defp do_image_resize(url, options) do
    with {:ok, args} <- prepare_image_resize_args(options),
         false <- preview_failed?(url),
         executable when is_binary(executable) <- image_converter(),
         {:ok, env} <- HTTP.get(url, [], image_http_client_opts(options)),
         :ok <- validate_input_size(env),
         :ok <- validate_preview_variant(env.body, options) do
      resize_image(env, executable, args, options)
    else
      true ->
        {:error, :cached_failure}

      nil ->
        {:error, {:convert, :command_not_found}}

      {:error, :missing_options} = error ->
        error

      {:error, _} = error ->
        if options[:variant?] == true, do: error, else: cache_media_helper_failure(url, error)
    end
  end

  defp image_http_client_opts(%{variant?: true}),
    do: Keyword.put(http_client_opts(), :public_only, true)

  defp image_http_client_opts(_options), do: http_client_opts()

  # PNG animation is advertised by acTL. Conservatively use the ordinary
  # preview for these files so a responsive request cannot discard animation.
  defp validate_preview_variant(<<137, "PNG", 13, 10, 26, 10, _::binary>> = body, %{
         variant?: true
       }) do
    if :binary.match(body, "acTL") == :nomatch, do: :ok, else: {:error, :animated_png}
  end

  defp validate_preview_variant(_body, _options), do: :ok

  defp resize_image(env, executable, args, options) do
    animated? = animated_webp?(env.body)

    if animated? and options[:still] != true do
      # The preview controller can serve the original through the signed proxy.
      # Animation is a valid representation, so it must not poison the failure cache.
      {:error, :animated_webp}
    else
      arguments = fn input ->
        # ImageMagick accepts a frame selector after the filename. Keep the
        # actual file path separate for the sandbox's read-only mount.
        input_arg = if animated?, do: input <> "[0]", else: input
        List.flatten([imagemagick_limits(), input_arg, args])
      end

      case {options[:avif?], env.body} do
        {true, <<255, 216, 255, _::binary>>} ->
          resize_jpeg_with_avif(env, executable, arguments, options.max_width)

        _ ->
          run_with_input(env, executable, arguments)
      end
    end
  end

  defp resize_jpeg_with_avif(env, executable, args, size) do
    timeout = preview_operation_timeout()
    deadline = System.monotonic_time(:millisecond) + timeout
    # Reserve a quarter of the processing window for the ordinary JPEG
    # resize if the AVIF encoder is unavailable or misses its deadline.
    fallback_ms = div(timeout, 4)

    with_input(env, fn input ->
      budget = deadline - System.monotonic_time(:millisecond) - fallback_ms

      with true <- budget > 0,
           {:ok, <<_length::32, "ftyp", "avif", _::binary>> = body} <-
             Pleroma.Helpers.MediaTransform.avif_preview(input, size,
               timeout: budget,
               max_output_bytes: max_output_bytes()
             ) do
        {:ok, {:avif, body}}
      else
        _ -> run_preview_command(executable, args.(input), input, deadline)
      end
    end)
  end

  # Extended WebP puts its feature byte in the first VP8X chunk. Bit 1
  # signals animation. The fixed ten-byte chunk also holds canvas dimensions.
  defp animated_webp?(
         <<"RIFF", _size::little-32, "WEBP", "VP8X", 10::little-32, flags,
           _canvas_and_reserved::binary-size(9), _rest::binary>>
       ),
       do: Bitwise.band(flags, 0x02) != 0

  defp animated_webp?(_body), do: false

  # ImageMagick 7 provides a native converter entry point. Prefer it over its
  # deprecated convert alias, whose warning must not become binary PNG data.
  # Older installations continue to use their ordinary convert executable.
  defp image_converter,
    do: System.find_executable("magick") || System.find_executable("convert")

  defp prepare_image_resize_args(
         %{max_width: max_width, max_height: max_height, format: "png"} = options
       ) do
    quality = options[:quality] || 85
    resize = Enum.join([max_width, "x", max_height, ">"])

    # Linear-light scaling preserves brightness in small image previews.
    args = [
      "-colorspace",
      "RGB",
      "-resize",
      resize,
      "-colorspace",
      "sRGB",
      "-quality",
      to_string(quality),
      "png:-"
    ]

    {:ok, args}
  end

  defp prepare_image_resize_args(%{max_width: max_width, max_height: max_height} = options) do
    quality = options[:quality] || 85
    resize = Enum.join([max_width, "x", max_height, ">"])

    args = [
      "-interlace",
      "Plane",
      "-colorspace",
      "RGB",
      "-resize",
      resize,
      "-colorspace",
      "sRGB",
      "-quality",
      to_string(quality),
      "jpg:-"
    ]

    {:ok, args}
  end

  defp prepare_image_resize_args(_), do: {:error, :missing_options}

  # Note: video thumbnail is intentionally not resized (always has original dimensions)
  def video_framegrab(url) do
    ConcurrentLimiter.limit(__MODULE__, fn -> do_video_framegrab(url) end)
  end

  defp do_video_framegrab(url) do
    with false <- preview_failed?(url),
         executable when is_binary(executable) <- System.find_executable("ffmpeg"),
         {:ok, env} <- HTTP.get(url, [], http_client_opts()),
         :ok <- validate_input_size(env),
         {:ok, output} <- run_video_preview(env, executable),
         true <- byte_size(output) > 0 do
      {:ok, output}
    else
      true -> {:error, :cached_failure}
      false -> cache_media_helper_failure(url, {:error, :empty_preview})
      nil -> cache_media_helper_failure(url, {:error, {:ffmpeg, :command_not_found}})
      {:error, _} = error -> cache_media_helper_failure(url, error)
    end
  end

  def jpegxl_preview(url, options) when is_binary(url) and is_map(options) do
    with {:ok, preview_options} <- jpegxl_preview_options(options) do
      ConcurrentLimiter.limit(__MODULE__, fn -> do_jpegxl_preview(url, preview_options) end)
    end
  end

  def jpegxl_preview(_url, _options), do: {:error, :invalid_options}

  # The first ffmpeg on PATH may be a custom build without optional libjxl support.
  # Cache the first decoder-capable executable so requests do not repeat this probe.
  defp jpegxl_ffmpeg_executable do
    case :persistent_term.get(@jpegxl_ffmpeg_cache_key, :not_checked) do
      :not_checked ->
        executable = find_jpegxl_ffmpeg()
        :persistent_term.put(@jpegxl_ffmpeg_cache_key, executable || :unavailable)
        executable

      :unavailable ->
        nil

      executable ->
        executable
    end
  end

  defp find_jpegxl_ffmpeg do
    path_delimiter =
      case :os.type() do
        {:win32, _} -> ";"
        _ -> ":"
      end

    path_candidates =
      System.get_env("PATH", "")
      |> String.split(path_delimiter, trim: true)
      |> Enum.take(@max_jxl_ffmpeg_path_entries)
      |> Enum.flat_map(fn directory ->
        ["ffmpeg", "ffmpeg.exe"]
        |> Enum.map(&Path.join(directory, &1))
      end)

    [System.find_executable("ffmpeg") | path_candidates]
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.find(&jpegxl_decoder_supported?/1)
  end

  defp jpegxl_decoder_supported?(executable) do
    if File.regular?(executable) do
      case System.cmd(executable, ["-hide_banner", "-decoders"], stderr_to_stdout: true) do
        {output, 0} ->
          output
          |> String.split("\n")
          |> Enum.any?(&jpegxl_decoder_entry?/1)

        _ ->
          false
      end
    else
      false
    end
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp jpegxl_decoder_entry?(line) do
    case String.split(String.trim(line), ~r/\s+/, parts: 2) do
      [flags, decoders] ->
        decoder = decoders |> String.split(~r/\s+/, parts: 2) |> List.first()
        String.starts_with?(flags, "V") and decoder == "libjxl"

      _ ->
        false
    end
  end

  defp do_jpegxl_preview(url, options) do
    with false <- preview_failed?(url),
         executable when is_binary(executable) <- jpegxl_ffmpeg_executable(),
         {:ok, env} <- HTTP.get(url, [], http_client_opts()),
         :ok <- validate_input_size(env),
         {:ok, output} <- run_jpegxl_preview(env, executable, options),
         true <- byte_size(output) > 0 do
      {:ok, output}
    else
      true -> {:error, :cached_failure}
      false -> cache_media_helper_failure(url, {:error, :empty_preview})
      nil -> cache_media_helper_failure(url, {:error, {:ffmpeg, :jpegxl_decoder_unavailable}})
      {:error, _} = error -> cache_media_helper_failure(url, error)
    end
  end

  defp jpegxl_preview_options(%{max_width: max_width, max_height: max_height} = options)
       when is_integer(max_width) and max_width > 0 and
              max_width <= @max_jxl_preview_dimension and is_integer(max_height) and
              max_height > 0 and max_height <= @max_jxl_preview_dimension do
    quality = Map.get(options, :quality) || 85

    if is_integer(quality) and quality in 1..100 do
      {:ok, %{max_width: max_width, max_height: max_height, quality: quality}}
    else
      {:error, :invalid_options}
    end
  end

  defp jpegxl_preview_options(_options), do: {:error, :invalid_options}

  defp run_jpegxl_preview(env, executable, options) do
    deadline = System.monotonic_time(:millisecond) + preview_operation_timeout()

    with_input(env, fn input ->
      run_preview_command(executable, jpegxl_preview_args(input, options), input, deadline)
    end)
  end

  defp jpegxl_preview_args(input, options) do
    resize =
      "scale=#{options.max_width}:#{options.max_height}:" <>
        "force_original_aspect_ratio=decrease:force_divisible_by=2"

    [
      "-hide_banner",
      "-loglevel",
      "error",
      "-threads",
      "2",
      "-protocol_whitelist",
      "file,pipe",
      "-max_pixels",
      to_string(@max_jxl_pixels),
      "-f",
      "image2pipe",
      "-vcodec",
      "libjxl",
      "-i",
      input,
      "-frames:v",
      "1",
      "-vf",
      resize,
      "-pix_fmt",
      "yuvj420p",
      "-threads",
      "2",
      "-q:v",
      to_string(ffmpeg_jpeg_quality(options.quality)),
      "-f",
      "image2pipe",
      "-vcodec",
      "mjpeg",
      "-"
    ]
  end

  # FFmpeg's MJPEG scale runs from 2 (best) to 31 (smallest quality).
  defp ffmpeg_jpeg_quality(quality), do: 2 + div((100 - quality) * 29, 99)

  defp run_video_preview(env, executable) do
    deadline = System.monotonic_time(:millisecond) + preview_operation_timeout()

    with_input(env, fn input ->
      case run_preview_command(executable, framegrab_args(input, 1), input, deadline) do
        {:ok, <<>>} ->
          # Short clips have no frame after one second. Reuse the same private
          # input and absolute deadline, rather than copying or timing it again.
          run_preview_command(executable, framegrab_args(input, 0), input, deadline)

        result ->
          result
      end
    end)
  end

  defp framegrab_args(input, seek) do
    [
      "-y",
      "-threads",
      "2",
      "-protocol_whitelist",
      "file,pipe",
      # Input seeking happens before thumbnail selection. Output seeking can
      # discard the single selected frame because its original PTS is zero.
      "-ss",
      to_string(seek),
      "-i",
      input,
      "-vf",
      "thumbnail=96",
      "-vframes",
      "1",
      # MJPEG requires full-range YUV on current FFmpeg versions, including
      # when an empty input otherwise leaves encoder negotiation ambiguous.
      "-pix_fmt",
      "yuvj420p",
      "-f",
      "mjpeg",
      "-loglevel",
      "error",
      "-"
    ]
  end

  def preview_failed?(url) when is_binary(url) do
    case @cachex.exists?(:failed_media_helper_cache, url) do
      {:ok, failed?} -> failed?
      _ -> false
    end
  end

  def cache_preview_failure(url) when is_binary(url) do
    @cachex.put(:failed_media_helper_cache, url, true)
    :ok
  end

  defp cache_media_helper_failure(url, error) do
    cache_preview_failure(url)
    error
  end

  defp http_client_opts do
    Config.get([:media_proxy, :proxy_opts, :http], pool: :media)
    |> Keyword.put(:connect_timeout, preview_operation_timeout())
    |> Keyword.put(:recv_timeout, preview_operation_timeout())
    |> Keyword.put(:max_body, max_input_bytes())
  end

  defp validate_input_size(%{status: status}) when is_integer(status) and status not in 200..299,
    do: {:error, {:http_status, status}}

  defp validate_input_size(%{body: body}) when is_binary(body) do
    if byte_size(body) <= max_input_bytes(), do: :ok, else: {:error, :input_too_large}
  end

  defp validate_input_size(_env), do: {:error, :invalid_body}

  defp max_input_bytes do
    positive_config_integer(:max_input_bytes, 25 * 1024 * 1024)
  end

  defp max_output_bytes do
    positive_config_integer(:max_output_bytes, 8 * 1024 * 1024)
  end

  defp positive_config_integer(key, default) do
    case Config.get([:media_preview_proxy, key], default) do
      value when is_integer(value) and value > 0 -> value
      _ -> default
    end
  end

  defp imagemagick_limits do
    [
      "-limit",
      "memory",
      "256MiB",
      "-limit",
      "map",
      "512MiB",
      "-limit",
      "disk",
      "64MiB",
      "-limit",
      "thread",
      "2"
    ]
  end

  defp preview_operation_timeout do
    case Config.get([:media_preview_proxy, :operation_timeout], 2_000) do
      timeout when is_integer(timeout) and timeout > 0 -> min(timeout, 10_000)
      _ -> 2_000
    end
  end

  defp run_with_input(env, executable, args_fun) do
    deadline = System.monotonic_time(:millisecond) + preview_operation_timeout()

    with_input(env, fn input ->
      run_preview_command(executable, args_fun.(input), input, deadline)
    end)
  end

  defp run_preview_command(executable, arguments, input, deadline) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining > 0 do
      # ImageMagick may spill its pixel cache. Private tmpfs bounds total
      # scratch writes without exposing a writable host directory.
      MediaCommand.run_readonly(executable, arguments,
        read_paths: [input],
        scratch_bytes: 64 * 1024 * 1024,
        timeout: remaining,
        max_output_bytes: max_output_bytes()
      )
    else
      {:error, :timeout}
    end
  end

  defp with_input(env, fun) do
    path = Path.join(System.tmp_dir!(), "pleroma-media-preview-input-#{Ecto.UUID.generate()}")
    input = Pleroma.Helpers.QtFastStart.fix(env.body)

    case File.open(path, [:write, :binary, :exclusive]) do
      {:ok, device} ->
        try do
          with :ok <- write_input(device, path, input) do
            # A FIFO can deadlock when ffmpeg fills its output pipe before the
            # caller finishes writing the input. A bounded temporary file lets
            # us drain the port immediately. The file is private to this worker.
            fun.(path)
          end
        after
          File.rm(path)
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp write_input(device, path, input) do
    try do
      with :ok <- File.chmod(path, 0o600), do: IO.binwrite(device, input)
    after
      File.close(device)
    end
  end
end

# End of media_helper.ex
