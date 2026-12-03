# Project: Unfathomably private qualification
# File: qualification-files.ex
# Purpose: Select explicitly owned tests without booting the application.
# Responsibilities: Bounded JSON, manifest identities and filesystem boundaries.
# Does not start databases, evaluate selected tests or modify their source.

defmodule Pleroma.Qualification.Files do
  @moduledoc false

  # Independently bound selection, manifest and source reads. Growing receipts
  # must not permit unlimited reads of caller-supplied files.
  @selection_limit 65_536
  @manifest_limit 1_048_576
  @file_limit 2_097_152
  @total_limit 16_777_216
  @file_count_limit 256

  @spec select(binary(), binary(), binary()) :: [binary()]
  def select(root, foundation, encoded) do
    require_directory(root)

    unless is_binary(encoded) and byte_size(encoded) <= @selection_limit do
      refuse("selection exceeds its byte limit")
    end

    files =
      case JSON.decode(encoded) do
        {:ok, files} when is_list(files) -> files
        _ -> refuse("selection must be a JSON array")
      end

    unless length(files) in 1..@file_count_limit and length(Enum.uniq(files)) == length(files) do
      refuse("selection must contain distinct bounded files")
    end

    pins = foundation |> bounded_read(@manifest_limit) |> manifest_pins()

    Enum.reduce(files, 0, fn relative, total ->
      validate_relative(relative)
      expected = Map.get(pins, relative) || refuse("selected file is not owned")
      target = file_below(root, String.split(relative, "/"))
      body = bounded_read(target, min(@file_limit, @total_limit - total))
      actual = :crypto.hash(:sha256, body) |> Base.encode16(case: :lower)

      unless actual == expected, do: refuse("selected file identity changed")
      total + byte_size(body)
    end)

    files
  end

  # NUL-delimited output goes to Bash mapfile, never shell evaluation.
  # Elixir 1.18+ supplies JSON directly, so no Mix boot is needed here.
  def emit([root, foundation]) do
    files = select(root, foundation, System.fetch_env!("UNFATHOMABLY_QUALIFICATION_FILES"))
    IO.binwrite(Enum.map(files, &[&1, <<0>>]))
  rescue
    _ ->
      IO.puts(:stderr, "private qualification file selection refused")
      System.halt(2)
  end

  def emit(_) do
    IO.puts(:stderr, "private qualification file selection requires root and foundation")
    System.halt(2)
  end

  defp validate_relative(relative) do
    unless is_binary(relative) and
             Regex.match?(~r/\Atest\/[A-Za-z0-9_\/.-]+\.exs\z/, relative) and
             Enum.all?(String.split(relative, "/"), &(&1 not in ["", ".", ".."])) do
      refuse("selected file is not an explicit test script")
    end
  end

  defp manifest_pins(body) do
    body
    |> String.split("\n", trim: true)
    |> Enum.reduce(%{}, fn line, pins ->
      case Regex.run(~r/\A([a-f0-9]{64})  ([^\r\n]+)\z/, line) do
        [_, digest, relative] ->
          if Map.has_key?(pins, relative), do: refuse("manifest contains duplicate owners")
          Map.put(pins, relative, digest)

        _ ->
          refuse("manifest entry is malformed")
      end
    end)
  end

  # lstat rejects indirect ancestors as well as an indirect file. The launcher
  # separately verifies the private root and holds its shared qualification lock.
  defp file_below(root, [leaf]), do: Path.join(root, leaf)

  defp file_below(root, [directory | rest]) do
    next = Path.join(root, directory)
    require_directory(next)
    file_below(next, rest)
  end

  defp require_directory(path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :directory}} -> :ok
      _ -> refuse("selection directory is missing or indirect")
    end
  end

  defp bounded_read(path, limit) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :regular, size: size}} when size <= limit ->
        case File.open(path, [:read, :binary], &IO.binread(&1, limit + 1)) do
          {:ok, :eof} ->
            ""

          {:ok, body} when is_binary(body) and byte_size(body) <= limit ->
            body

          _ ->
            refuse("source read exceeds its bound or failed")
        end

      _ ->
        refuse("source owner is missing, indirect or oversized")
    end
  end

  defp refuse(reason), do: raise(ArgumentError, reason)
end

# end of qualification-files.ex
