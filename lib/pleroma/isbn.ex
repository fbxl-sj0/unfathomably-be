# Unfathomably book metadata
# ---------------------------
#
# File: isbn.ex
#
# Purpose:
#
#   Validate ISBN identifiers shared by catalogue discovery and book shelves.
#
# Responsibilities:
#
#   * accept common human formatting without changing stored display text
#   * check ISBN-10 and ISBN-13 digits and check digits
#
# This file intentionally does NOT contain catalogue lookups or shelf state.

defmodule Pleroma.ISBN do
  @doc "Checks a formatted or compact ISBN-10 or ISBN-13."
  @spec valid?(term()) :: boolean()
  def valid?(value) when is_binary(value) do
    if String.valid?(value) do
      value
      |> String.replace(~r/[\s-]/u, "")
      |> String.upcase()
      |> valid_compact?()
    else
      false
    end
  end

  def valid?(_value), do: false

  defp valid_compact?(<<prefix::binary-size(3), _rest::binary>> = isbn)
       when prefix in ["978", "979"] and byte_size(isbn) == 13 do
    with {:ok, digits} <- decimal_digits(isbn),
         {body, [check_digit]} <- Enum.split(digits, 12) do
      weighted_sum =
        body
        |> Enum.with_index()
        |> Enum.reduce(0, fn {digit, index}, sum ->
          multiplier = if rem(index, 2) == 0, do: 1, else: 3
          sum + digit * multiplier
        end)

      rem(weighted_sum + check_digit, 10) == 0
    else
      _ -> false
    end
  end

  defp valid_compact?(isbn) when byte_size(isbn) == 10 do
    {body, check_character} = String.split_at(isbn, 9)

    with {:ok, digits} <- decimal_digits(body),
         {:ok, check_digit} <- isbn_10_check_digit(check_character) do
      weighted_sum =
        digits
        |> Enum.zip(10..2//-1)
        |> Enum.reduce(0, fn {digit, multiplier}, sum ->
          sum + digit * multiplier
        end)

      rem(weighted_sum + check_digit, 11) == 0
    else
      _ -> false
    end
  end

  defp valid_compact?(_isbn), do: false

  defp decimal_digits(value) do
    value
    |> String.to_charlist()
    |> Enum.reduce_while({:ok, []}, fn
      character, {:ok, digits} when character in ?0..?9 ->
        {:cont, {:ok, [character - ?0 | digits]}}

      _character, _accumulator ->
        {:halt, :error}
    end)
    |> case do
      {:ok, digits} -> {:ok, Enum.reverse(digits)}
      :error -> :error
    end
  end

  defp isbn_10_check_digit("X"), do: {:ok, 10}

  defp isbn_10_check_digit(character) do
    case decimal_digits(character) do
      {:ok, [digit]} -> {:ok, digit}
      _ -> :error
    end
  end
end

# end of isbn.ex
