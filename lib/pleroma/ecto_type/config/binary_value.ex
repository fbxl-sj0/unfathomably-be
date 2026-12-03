# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: binary_value.ex
# Purpose: Convert ConfigDB values at the SQL storage boundary.
# Responsibilities: Legacy terms and authenticated encrypted envelopes.
# Does not choose keys from persisted configuration or log values.

defmodule Pleroma.EctoType.Config.BinaryValue do
  use Ecto.Type

  alias Pleroma.ConfigDB.Encryption

  @maximum_term_bytes 8 * 1024 * 1024

  def type, do: :term

  # sobelow_skip ["Misc.BinToTerm"]
  def cast(value) when is_binary(value) do
    if String.valid?(value) do
      {:ok, value}
    else
      decode_binary(value)
    end
  end

  def cast(value), do: {:ok, value}

  # sobelow_skip ["Misc.BinToTerm"]
  def load(value) when is_binary(value) do
    with {:ok, plaintext} <- Encryption.unwrap(value), do: decode_binary(plaintext)
  end

  def dump(value) do
    value |> :erlang.term_to_binary() |> Encryption.wrap()
  end

  # sobelow_skip ["Misc.BinToTerm"]
  # Compressed ETF advertises its expanded size before the zlib payload.
  # Bound the allocation before asking the runtime to decode it.
  defp decode_binary(<<131, 80, expanded_size::unsigned-big-32, _payload::binary>>)
       when expanded_size > @maximum_term_bytes, do: :error

  defp decode_binary(value) when byte_size(value) > @maximum_term_bytes, do: :error

  defp decode_binary(value) do
    {:ok, :erlang.binary_to_term(value, [:safe])}
  rescue
    ArgumentError ->
      # Older ConfigDB rows may contain module atoms from optional dependencies
      # that are not loaded yet. The config table is local admin-owned data, and
      # decoding it once lets BEAM register those atoms so later safe decodes
      # work normally.
      try do
        {:ok, :erlang.binary_to_term(value)}
      rescue
        ArgumentError -> :error
      end
  end
end

# end of binary_value.ex
