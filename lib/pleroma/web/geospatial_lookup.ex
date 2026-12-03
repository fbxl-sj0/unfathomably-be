# Project: Unfathomably geospatial API
# File: geospatial_lookup.ex
# Purpose: Keep provider failures out of request and event mutation pipelines.
# Responsibilities: Bounded inputs, callback contracts and private diagnostics.
# Does not store events, perform retries or choose application HTTP responses.

defmodule Pleroma.Web.GeospatialLookup do
  alias Geospatial.Address
  alias Geospatial.ProviderLog
  alias Geospatial.Providers.Nominatim

  # Human address queries and opaque provider IDs must not grow without bound.
  @maximum_query_bytes 1024
  @maximum_identifier_bytes 2048

  @spec search(term(), keyword()) :: {:ok, [Address.t()]} | {:error, atom()}
  def search(query, options \\ []) do
    if valid_text?(query, @maximum_query_bytes) and valid_options?(options) do
      request(:search, String.trim(query), options)
    else
      {:error, :invalid_query}
    end
  end

  @spec get_by_id(term()) :: {:ok, [Address.t()]} | {:error, atom()}
  def get_by_id(identifier) do
    if valid_text?(identifier, @maximum_identifier_bytes),
      do: request(:get_by_id, identifier, []),
      else: {:error, :invalid_identifier}
  end

  defp request(operation, value, options) do
    provider = Geospatial.Service.service()

    options =
      if provider == Nominatim, do: Keyword.put(options, :return_errors, true), else: options

    case apply(provider, operation, [value, options]) do
      {:ok, addresses} when is_list(addresses) ->
        validate_result(addresses)

      addresses when is_list(addresses) ->
        validate_result(addresses)

      {:error, reason} ->
        if provider != Nominatim, do: ProviderLog.failure(provider, operation, reason)
        {:error, :unavailable}

      _result ->
        ProviderLog.failure(provider, operation, :invalid_response)
        {:error, :unavailable}
    end
  rescue
    error ->
      ProviderLog.failure(__MODULE__, operation, {:exception, error.__struct__})
      {:error, :unavailable}
  catch
    kind, _reason ->
      ProviderLog.failure(__MODULE__, operation, {:caught, kind})
      {:error, :unavailable}
  end

  defp validate_result(addresses) do
    if Enum.all?(addresses, &match?(%Address{}, &1)) do
      {:ok, addresses}
    else
      ProviderLog.failure(__MODULE__, :decode, :invalid_response)
      {:error, :unavailable}
    end
  end

  defp valid_options?(options) when is_list(options) do
    Keyword.keyword?(options) and
      case Keyword.get(options, :lang) do
        nil ->
          true

        language when is_binary(language) and byte_size(language) <= 128 ->
          Regex.match?(~r/\A[A-Za-z0-9_-]+\z/, language)

        _ ->
          false
      end
  end

  defp valid_options?(_options), do: false

  defp valid_text?(value, maximum) when is_binary(value) and byte_size(value) <= maximum,
    do: String.valid?(value) and String.trim(value) != ""

  defp valid_text?(_value, _maximum), do: false
end

# end of geospatial_lookup.ex
