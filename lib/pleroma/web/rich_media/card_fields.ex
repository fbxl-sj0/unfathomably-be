# Unfathomably rich-media storage
# File: card_fields.ex
# Purpose: Validate decoded preview metadata before JSONB persistence.
# Responsibilities: Display-text cleanup, URL integrity and optional pixel fields.
# Does not fetch URLs, authorize federation or modify preview identifiers.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.RichMedia.CardFields do
  alias Pleroma.Web.ActivityPub.JSONSafety

  @display_fields ~w[title description author_name provider_name site_name]
  @url_fields ~w[url image author_url provider_url embed_url]
  @dimension_fields ~w[width height image:width image:height image_width image_height]
  # The PNG integer ceiling also keeps preview pixel counts within signed
  # 32-bit client arithmetic. These fields are JSONB, not SQL integer columns.
  @maximum_dimension 2_147_483_647
  # JSONB numbers use PostgreSQL numeric, whose unconstrained integer part
  # supports up to 131072 decimal digits, rather than a signed bigint limit.
  @maximum_integer_digits 131_072
  @url_controls ~r/[\x00-\x20\x7F]/u

  @spec normalize(term()) :: {:ok, map()} | {:error, :invalid_metadata}
  def normalize(fields) when is_map(fields) do
    with {:ok, fields} <- clean_display_fields(fields),
         true <- JSONSafety.storable?(fields),
         fields = normalize_dimensions(fields),
         true <- postgres_value?(fields),
         true <- valid_urls?(fields),
         {:ok, _encoded} <- Jason.encode(fields) do
      {:ok, fields}
    else
      _ -> {:error, :invalid_metadata}
    end
  end

  def normalize(_fields), do: {:error, :invalid_metadata}

  @spec valid_url?(term()) :: boolean()
  def valid_url?(url) when is_binary(url) and url != "" do
    String.valid?(url) and not Regex.match?(@url_controls, url)
  end

  def valid_url?(_url), do: false

  defp clean_display_fields(fields) do
    Enum.reduce_while(@display_fields, {:ok, fields}, &clean_display_field/2)
  end

  defp clean_display_field(key, {:ok, fields}) do
    case Map.get(fields, key) do
      nil -> {:cont, {:ok, fields}}
      text when is_binary(text) -> clean_display_text(key, text, fields)
      _value -> {:halt, {:error, :invalid_metadata}}
    end
  end

  defp clean_display_text(key, text, fields) do
    if String.valid?(text) do
      {:cont, {:ok, Map.put(fields, key, String.replace(text, <<0>>, ""))}}
    else
      {:halt, {:error, :invalid_metadata}}
    end
  end

  # HTML-body filtering cannot catch a NUL introduced by entity or JSON
  # decoding. Only declared display text is cleaned; other metadata and URLs
  # are rejected rather than rewritten into a different identifier.
  defp postgres_value?(value) when is_binary(value) do
    String.valid?(value) and not String.contains?(value, <<0>>)
  end

  # A custom encoder does not make a typed struct validated preview JSON.
  # Reject it before Enumerable dispatch or any encoder callback can run.
  defp postgres_value?(value) when is_struct(value), do: false

  defp postgres_value?(value) when is_map(value) do
    Enum.all?(value, fn {key, item} ->
      is_binary(key) and postgres_value?(key) and postgres_value?(item)
    end)
  end

  defp postgres_value?(value) when is_list(value), do: Enum.all?(value, &postgres_value?/1)

  defp postgres_value?(value) when is_integer(value) do
    value |> abs() |> Integer.to_string() |> byte_size() <= @maximum_integer_digits
  end

  defp postgres_value?(value) when is_float(value) or is_boolean(value) or is_nil(value),
    do: true

  # An encoder accepting a tuple or custom term does not make its contents
  # validated JSON. Only the containers traversed above may contain leaves.
  defp postgres_value?(_value), do: false

  defp valid_urls?(fields) do
    Enum.all?(@url_fields, fn key -> valid_url_field?(key, Map.fetch(fields, key)) end)
  end

  defp valid_url_field?(_key, :error), do: true
  defp valid_url_field?("url", {:ok, value}), do: valid_url?(value)
  defp valid_url_field?(_key, {:ok, value}) when value in [nil, ""], do: true
  defp valid_url_field?(_key, {:ok, value}), do: valid_url?(value)

  defp normalize_dimensions(fields) do
    Enum.reduce(@dimension_fields, fields, &normalize_dimension_field/2)
  end

  defp normalize_dimension_field(key, fields) do
    case Map.fetch(fields, key) do
      :error -> fields
      {:ok, value} -> put_dimension(fields, key, dimension(value))
    end
  end

  defp put_dimension(fields, key, nil), do: Map.delete(fields, key)
  defp put_dimension(fields, key, value), do: Map.put(fields, key, value)

  defp dimension(value) when is_integer(value) and value > 0 and value <= @maximum_dimension,
    do: value

  defp dimension(value) when is_float(value) and value > 0 and value <= @maximum_dimension do
    integer = trunc(value)
    if integer == value, do: integer
  end

  # A pixel count needs at most ten decimal digits. Permit surrounding HTML
  # whitespace without parsing an attacker-supplied media-sized integer string.
  defp dimension(value) when is_binary(value) and byte_size(value) <= 32 do
    if String.valid?(value) do
      case value |> String.trim() |> Integer.parse() do
        {integer, ""} -> dimension(integer)
        _value -> nil
      end
    end
  end

  defp dimension(_value), do: nil
end

# end of card_fields.ex
