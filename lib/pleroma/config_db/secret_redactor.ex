defmodule Pleroma.ConfigDB.SecretRedactor do
  @moduledoc """
  Project: Unfathomably configuration database
  ---------------------------------------------

  File: secret_redactor.ex

  Purpose:

      Keep credential values out of admin configuration responses without
      making a blank redacted field erase the saved credential on update.

  Responsibilities:

      - redact secret-bearing configuration keys in JSON-compatible values
      - preserve prior values when those fields are submitted blank

  This module intentionally does not contain:

      - configuration persistence or authorization policy
      - protocol-specific secret storage
  """

  @secret_words ~w(password passwd passphrase secret secrets token credential credentials bearer authorization)
  @secret_compounds ~w(api_key access_key client_key private_key signing_key secret_key consumer_key client_secret consumer_secret refresh_token access_token auth_token)

  def redact_json(value), do: redact(value)

  def preserve_blank(previous, incoming), do: preserve(previous, incoming)

  defp redact(value) when is_map(value) do
    case tuple_entry(value) do
      {:ok, key, child} when is_binary(key) ->
        redacted_child = if secret_key?(key), do: "", else: redact(child)

        Map.new(value, fn
          {"tuple", _tuple_value} ->
            {"tuple", [key, redacted_child]}

          {field, nested} ->
            if secret_key?(field), do: {field, ""}, else: {field, redact(nested)}
        end)

      _ ->
        Map.new(value, fn {key, child} ->
          if secret_key?(key), do: {key, ""}, else: {key, redact(child)}
        end)
    end
  end

  defp redact(value) when is_list(value), do: Enum.map(value, &redact/1)
  defp redact(value), do: value

  defp preserve(previous, incoming) when is_map(incoming) do
    case {tuple_entry(previous), tuple_entry(incoming)} do
      {{:ok, previous_key, previous_value}, {:ok, incoming_key, incoming_value}}
      when previous_key == incoming_key and is_binary(incoming_key) ->
        preserved_value =
          if secret_key?(incoming_key) and blank?(incoming_value) do
            previous_value
          else
            preserve(previous_value, incoming_value)
          end

        Map.new(incoming, fn
          {"tuple", _tuple_value} ->
            {"tuple", [incoming_key, preserved_value]}

          {key, child} ->
            previous_child = Map.get(previous, key)
            {key, preserve_field(previous_child, key, child)}
        end)

      _ ->
        Map.new(incoming, fn {key, child} ->
          previous_child = if is_map(previous), do: Map.get(previous, key), else: nil

          {key, preserve_field(previous_child, key, child)}
        end)
    end
  end

  defp preserve(previous, incoming) when is_list(incoming) do
    previous_list = if is_list(previous), do: previous, else: []

    incoming
    |> Enum.with_index()
    |> Enum.map(fn {child, index} ->
      previous_child =
        case tuple_entry(child) do
          {:ok, key, _value} ->
            Enum.find(previous_list, fn candidate -> tuple_key(candidate) == key end)

          :error ->
            Enum.at(previous_list, index)
        end

      preserve(previous_child, child)
    end)
  end

  defp preserve(_previous, incoming), do: incoming

  defp tuple_entry(%{"tuple" => [key, value]}), do: {:ok, key, value}

  defp tuple_entry(_value), do: :error

  defp tuple_key(value) do
    case tuple_entry(value) do
      {:ok, key, _value} -> key
      :error -> nil
    end
  end

  defp preserve_field(previous, key, incoming) do
    if secret_key?(key) and blank?(incoming) and not is_nil(previous) do
      previous
    else
      preserve(previous, incoming)
    end
  end

  defp secret_key?(key) when is_atom(key), do: key |> Atom.to_string() |> secret_key?()

  defp secret_key?(key) when is_binary(key) do
    normalized =
      key
      |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1_\\2")
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]+/, "_")
      |> String.trim("_")

    parts = String.split(normalized, "_", trim: true)

    Enum.any?(parts, &(&1 in @secret_words)) or
      Enum.any?(@secret_compounds, &(normalized == &1))
  end

  defp secret_key?(_key), do: false

  defp blank?(nil), do: true
  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(_value), do: false
end

# end of secret_redactor.ex
