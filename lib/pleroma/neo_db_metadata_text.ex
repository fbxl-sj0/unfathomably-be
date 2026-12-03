# Project: Unfathomably
# File: neo_db_metadata_text.ex
# Purpose: Read current and legacy NeoDB text without exposing metadata syntax.
# Responsibilities: Bounded rich-text decoding and localized-label fallback.
# This file does not fetch items, evaluate remote code or rewrite signed objects.

defmodule Pleroma.NeoDBMetadataText do
  @moduledoc """
  Extracts display text at the NeoDB catalogue boundary.

  Old IMDb imports can contain a Markdown map or its string representation;
  localized labels can wrap that map again. Repair presentation when reading
  these records rather than altering cached signatures or user references.
  """

  @maximum_encoded_bytes 16_384
  @maximum_labels 32
  @maximum_depth 4

  @spec first(map(), [String.t()]) :: String.t() | nil
  def first(%{} = item, keys) when is_list(keys) do
    Enum.find_value(keys, &text(item[&1], @maximum_depth))
  end

  def first(_item, _keys), do: nil

  defp text(_value, depth) when depth < 0, do: nil
  defp text(%{"plainText" => value}, _depth) when is_binary(value), do: clean(value)
  defp text(%{"text" => value}, depth), do: text(value, depth - 1)

  defp text(values, depth) when is_list(values) do
    values |> Enum.take(@maximum_labels) |> Enum.find_value(&text(&1, depth - 1))
  end

  defp text(value, depth) when is_binary(value) do
    trimmed = String.trim(value)

    cond do
      trimmed == "" ->
        nil

      String.starts_with?(trimmed, ["{", "["]) ->
        if byte_size(trimmed) <= @maximum_encoded_bytes do
          case Jason.decode(trimmed) do
            {:ok, decoded} when is_map(decoded) or is_list(decoded) -> text(decoded, depth - 1)
            _result -> legacy_text(trimmed)
          end
        end

      true ->
        trimmed
    end
  end

  defp text(_value, _depth), do: nil

  defp clean(value) do
    case String.trim(value) do
      "" -> nil
      text -> text
    end
  end

  # A Python repr is not JSON. Only accept the simple unescaped legacy form;
  # unsupported escapes fall through to another label rather than being shown
  # as raw metadata or evaluated as source code.
  defp legacy_text(value) do
    if String.contains?(value, "'plainText'") do
      case Regex.run(~r/'plainText'\s*:\s*'([^'\\]*)'/, value, capture: :all_but_first) do
        [plain_text] -> clean(plain_text)
        _result -> nil
      end
    else
      clean(value)
    end
  end
end

# end of neo_db_metadata_text.ex
