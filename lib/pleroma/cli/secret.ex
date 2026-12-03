# Unfathomably operator CLI
# File: secret.ex
# Purpose: Read a single secret without placing it in argv or diagnostic output.
# Responsibilities: Bounded input, line endings, encoding, and sanitized errors.
# This file does not contain account password policy or interactive terminal UI.

defmodule Pleroma.CLI.Secret do
  @moduledoc false

  # This is a transport bound, not a replacement for account password policy.
  # One extra byte allows a CRLF terminator after a maximum-length password.
  @max_bytes 4096

  @spec read_line(IO.device()) :: {:ok, binary()} | {:error, atom()}
  def read_line(device \\ :stdio) do
    read_bytes(device, [], 0)
  rescue
    _error in [ArgumentError, ErlangError] -> {:error, :read_failed}
  catch
    :exit, _reason -> {:error, :read_failed}
  end

  defp read_bytes(device, bytes, size) do
    case read_byte(device) do
      "\n" ->
        finish(bytes, :newline)

      :eof ->
        finish(bytes, :eof)

      byte when is_binary(byte) and byte_size(byte) == 1 and size <= @max_bytes ->
        read_bytes(device, [byte | bytes], size + 1)

      byte when is_binary(byte) ->
        {:error, :too_long}

      _error ->
        {:error, :read_failed}
    end
  end

  # Keep the IO request byte-oriented and its empty prompt real chardata.
  # IO.binread/2 on Elixir 1.20 can send an empty atom prompt that crashes
  # StringIO. Reading a line instead would lose the bounded-allocation contract.
  defp read_byte(device) do
    io_device =
      case device do
        :stdio -> :standard_io
        :stderr -> :standard_error
        other -> other
      end

    case :io.request(io_device, {:get_chars, :latin1, [], 1}) do
      value when is_list(value) -> IO.iodata_to_binary(value)
      value -> value
    end
  end

  defp finish(bytes, ending) do
    secret = bytes |> Enum.reverse() |> IO.iodata_to_binary()

    secret =
      if ending == :newline and String.ends_with?(secret, "\r") do
        binary_part(secret, 0, byte_size(secret) - 1)
      else
        secret
      end

    cond do
      secret == "" -> {:error, :empty}
      byte_size(secret) > @max_bytes -> {:error, :too_long}
      not String.valid?(secret) -> {:error, :invalid_encoding}
      String.contains?(secret, <<0>>) -> {:error, :invalid_character}
      true -> {:ok, secret}
    end
  end
end

# end of secret.ex
