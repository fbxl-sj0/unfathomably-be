# Unfathomably BE: image_metadata.ex
# Extract optional dimensions and blurhash through a confined command driver.
# Owns trusted tool discovery and result validation, not upload authorization,
# image mutation, shell evaluation or host temporary-file management.

defmodule Pleroma.Helpers.ImageMetadata do
  @moduledoc false

  require Logger

  alias Pleroma.Helpers.MediaCommand

  @base83 "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~"

  def read(path) when is_binary(path) do
    driver = Application.app_dir(:pleroma, "priv/media_image.py")

    with {:ok, identify} <- configured_tool(:identify_command, "identify"),
         true <- File.regular?(driver) do
      tools = %{
        "identify" => identify,
        "convert" => optional_converter(),
        "encoder" => optional_encoder()
      }

      grants =
        [Path.expand(path), driver] ++
          for {_kind, tool} <- tools, is_map(tool), do: tool["path"]

      with {:ok, packet} <-
             MediaCommand.run_readonly(
               "python3",
               ["-I", driver, Path.expand(path), Jason.encode!(tools)],
               read_paths: Enum.uniq(grants),
               scratch_bytes: 64 * 1024 * 1024,
               timeout: 5_000,
               max_output_bytes: 64 * 1024
             ) do
        decode(packet)
      end
    else
      false -> {:error, :image_driver_unavailable}
      {:error, _} = error -> error
    end
  rescue
    exception in [ArgumentError, ErlangError] ->
      {:error, {:image_metadata_failed, Exception.message(exception)}}
  end

  def read(_path), do: {:error, :invalid_image_path}

  defp decode(packet) do
    with {:ok, %{"width" => width, "height" => height, "blurhash" => blurhash} = metadata} <-
           Jason.decode(packet),
         true <- is_integer(width) and width > 0 and is_integer(height) and height > 0,
         true <- is_nil(blurhash) or valid_blurhash?(blurhash) do
      if is_binary(metadata["blurhash_error"]) do
        Logger.warning(
          "#{__MODULE__}: optional blurhash failed: #{String.slice(metadata["blurhash_error"], 0, 80)}"
        )
      end

      {:ok, %{width: width, height: height, blurhash: blurhash}}
    else
      {:ok, %{"error" => "image_dimensions_exceeded"}} ->
        {:error, :image_dimensions_exceeded}

      {:ok, %{"error" => "image_metadata_failed", "detail" => detail}} when is_binary(detail) ->
        {:error, {:image_metadata_failed, String.slice(detail, 0, 1024)}}

      _ ->
        {:error, :invalid_image_metadata}
    end
  end

  # A non-empty diagnostic is not a blurhash. Its size flag determines the
  # exact encoded length; values above 80 do not describe valid components.
  defp valid_blurhash?(hash) when is_binary(hash) and byte_size(hash) in 6..166 do
    alphabet = :binary.bin_to_list(@base83)
    bytes = :binary.bin_to_list(hash)
    flag = Enum.find_index(alphabet, &(&1 == hd(bytes)))

    is_integer(flag) and flag <= 80 and
      Enum.all?(bytes, &(&1 in alphabet)) and
      byte_size(hash) == 4 + 2 * (rem(flag, 9) + 1) * (div(flag, 9) + 1)
  end

  defp valid_blurhash?(_hash), do: false

  defp configured_tool(key, default) do
    config = Application.get_env(:mogrify, key, [])

    if is_list(config) and Keyword.keyword?(config) do
      tool(Keyword.get(config, :path) || default, Keyword.get(config, :args, []))
    else
      {:error, :invalid_image_command}
    end
  end

  defp optional_converter do
    default = System.find_executable("magick") || "convert"

    case configured_tool(:convert_command, default) do
      {:ok, tool} -> tool
      _ -> nil
    end
  end

  defp optional_encoder do
    case :code.priv_dir(:eblurhash) do
      directory when is_list(directory) ->
        base = Path.join(List.to_string(directory), "blurhash")

        case Enum.find([base, base <> ".exe"], &File.regular?/1) do
          nil ->
            nil

          path ->
            case tool(path, []) do
              {:ok, tool} -> tool
              _ -> nil
            end
        end

      _ ->
        nil
    end
  end

  defp tool(command, prefix) do
    with {:ok, path, argv0, prefix} <- MediaCommand.executable_info(command, prefix) do
      {:ok, %{"path" => path, "argv0" => argv0, "prefix" => prefix}}
    end
  end
end

# end of image_metadata.ex
