# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2026 Pleroma and Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.ConfigDB.StringConverter do
  @moduledoc """
  Converts serialized ConfigDB strings into their supported Elixir values.

  This module is independent of the ConfigDB schema so custom Ecto types can
  use the conversion rules without creating a compile-time dependency cycle.
  It intentionally does not read or write configuration records.
  """

  @serialized_regex ~r/^~r(?'delimiter'[\/|"'([{<]{1})(?'pattern'.+)[\/|"')\]}>]{1}(?'modifier'[uismxfU]*)/u
  @regex_delimiters ["/", "|", "\"", "'", {"(", ")"}, {"[", "]"}, {"{", "}"}, {"<", ">"}]

  @spec convert(String.t()) :: atom() | Regex.t() | module() | String.t() | nil
  def convert("~r" <> _pattern = regex) do
    with %{"modifier" => modifiers, "pattern" => pattern} <-
           Regex.named_captures(@serialized_regex, regex),
         :ok <- ensure_available_regex_delimiter(pattern, @regex_delimiters),
         {:ok, compiled} <- Regex.compile(pattern, modifiers) do
      compiled
    else
      _ -> nil
    end
  end

  def convert(":" <> atom), do: String.to_atom(atom)

  def convert(value) do
    if module_name?(value) do
      String.to_atom("Elixir." <> value)
    else
      value
    end
  end

  @spec module_name?(String.t()) :: boolean()
  def module_name?(string) do
    Regex.match?(~r/^(Pleroma|Phoenix|Plug|Tesla|Ueberauth|Swoosh)\./, string) or
      string in ["Oban", "Ueberauth", "ExSyslogger", "ConcurrentLimiter"]
  end

  defp ensure_available_regex_delimiter(_pattern, []) do
    raise ArgumentError, "valid delimiter for Regex expression not found"
  end

  defp ensure_available_regex_delimiter(pattern, [{_leading, closing} | delimiters]) do
    if String.contains?(pattern, closing) do
      ensure_available_regex_delimiter(pattern, delimiters)
    else
      :ok
    end
  end

  defp ensure_available_regex_delimiter(pattern, [delimiter | delimiters]) do
    if String.contains?(pattern, delimiter) do
      ensure_available_regex_delimiter(pattern, delimiters)
    else
      :ok
    end
  end
end

# end of lib/pleroma/config_db/string_converter.ex
