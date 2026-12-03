# Project: Geospatial, Unfathomably fork
# File: nominatim.ex
# Purpose: Resolve Nominatim locations with private, bounded diagnostics.
# Responsibilities: Query encoding, typed OSM identities and feature decoding.
# Does not select application HTTP responses or log private lookup URLs.
# This file is derived from Mobilizon:
# SPDX-License-Identifier: AGPL-3.0-only
# Upstream: https://framagit.org/framasoft/mobilizon/-/blob/main/lib/service/geospatial/nominatim.ex

defmodule Geospatial.Providers.Nominatim do
  @moduledoc """
  [Nominatim](https://wiki.openstreetmap.org/wiki/Nominatim) backend.
  """

  alias Geospatial.Address
  alias Geospatial.ProviderLog
  alias Geospatial.Providers.Provider
  alias Geospatial.HTTP
  import Geospatial.Providers.Provider, only: [endpoint: 1]
  require Logger
  use Provider

  @behaviour Provider

  @public_nominatim_host "nominatim.openstreetmap.org"
  @public_request_interval_ms 1_000
  @maximum_retry_after_seconds 30
  @maximum_retry_after_header_bytes 128
  @maximum_rate_limit_retries 2

  @impl Provider
  @doc """
  Nominatim implementation for `c:Geospatial.Providers.Provider.geocode/3`.
  """
  @spec geocode(String.t(), keyword()) :: list(Address.t())
  def geocode(lon, lat, options \\ []) do
    :geocode
    |> build_url(%{lon: lon, lat: lat}, options)
    |> fetch_features(options)
  end

  @impl Provider
  @doc """
  Nominatim implementation for `c:Geospatial.Providers.Provider.search/2`.
  """
  @spec search(String.t(), keyword()) :: list(Address.t())
  def search(q, options \\ []) do
    :search
    |> build_url(%{q: q}, options)
    |> fetch_features(options)
  end

  @impl Provider
  @doc """
  Nominatim implementation for `c:Geospatial.Providers.Provider.get_by_id/2`.
  """
  @spec get_by_id(String.t(), keyword()) :: list(Address.t())
  def get_by_id(id, options \\ []) do
    :get_by_id
    |> build_url(%{id: id}, options)
    |> fetch_features(options)
  end

  @spec build_url(atom(), map(), list()) :: String.t()
  defp build_url(method, args, options) do
    limit = Keyword.get(options, :limit, 10)
    lang = Keyword.get(options, :lang, "en")
    endpoint = Keyword.get(options, :endpoint, endpoint(__MODULE__))

    {path, parameters} =
      case method do
        :search ->
          {"search", [q: args.q, limit: limit, "accept-language": lang]}

        :geocode ->
          {"reverse", [lat: args.lat, lon: args.lon, "accept-language": lang]}

        :get_by_id ->
          {"lookup", [osm_ids: lookup_ids(args.id), "accept-language": lang]}
      end

    parameters = [format: "geocodejson"] ++ parameters ++ [addressdetails: 1, namedetails: 1]

    parameters =
      if method == :geocode, do: add_parameter(parameters, options, :zoom), else: parameters

    parameters =
      parameters
      |> add_parameter(options, :country_code)
      |> add_parameter(options, :api_key, api_key())

    # Encode each value, not the whole URL: names containing '&' or '+' must
    # remain one query value and must not override limits or provider keys.
    uri = URI.parse(endpoint)
    path = String.trim_trailing(uri.path || "", "/") <> "/" <> path
    query = URI.encode_query(parameters)
    query = if uri.query in [nil, ""], do: query, else: uri.query <> "&" <> query
    URI.to_string(%{uri | path: path, query: query, fragment: nil})
  end

  defp fetch_features(url, options) do
    ProviderLog.request(__MODULE__, :lookup)

    case get(url) do
      {:ok, %{status: 200, body: %{"features" => features}}} when is_list(features) ->
        addresses = features |> Enum.map(&process_feature/1) |> Enum.reject(&is_nil/1)
        skipped = length(features) - length(addresses)
        if skipped > 0, do: ProviderLog.skipped(__MODULE__, skipped)

        if addresses == [] and skipped > 0,
          do: failed(:invalid_response, options),
          else: addresses

      {:ok, %{status: status}} when status != 200 ->
        failed({:http_error, status}, options)

      {:ok, _response} ->
        failed(:invalid_response, options)

      {:error, _reason} ->
        failed(:transport_error, options)
    end
  end

  defp get(url) do
    host = URI.parse(url).host || ""

    if String.downcase(host) == @public_nominatim_host do
      public_get(url)
    else
      HTTP.get(url)
    end
  end

  defp public_get(url) do
    lock = {{__MODULE__, @public_nominatim_host}, self()}

    case :global.trans(lock, fn ->
           try do
             get_with_rate_limit_retries(url, 0)
           after
             # Keep a full request interval between callers, even when the
             # public service responds immediately or returns an error.
             Process.sleep(@public_request_interval_ms)
           end
         end) do
      :aborted -> {:error, :rate_limit_lock_unavailable}
      response -> response
    end
  end

  defp get_with_rate_limit_retries(url, retries) do
    case HTTP.get(url) do
      {:ok, %{status: 429, headers: headers}} = response
      when retries < @maximum_rate_limit_retries ->
        case retry_after_seconds(headers) do
          {:ok, seconds} ->
            Process.sleep(max(seconds * 1_000, @public_request_interval_ms))
            get_with_rate_limit_retries(url, retries + 1)

          :error ->
            response
        end

      {:error, _reason} when retries < @maximum_rate_limit_retries ->
        Process.sleep(@public_request_interval_ms)
        get_with_rate_limit_retries(url, retries + 1)

      response ->
        response
    end
  end

  defp retry_after_seconds(headers) when is_list(headers) do
    retry_after =
      headers
      |> Enum.take(64)
      |> Enum.find_value(fn
        {name, value}
        when is_binary(name) and is_binary(value) and
               byte_size(name) <= @maximum_retry_after_header_bytes and
               byte_size(value) <= @maximum_retry_after_header_bytes ->
          if String.valid?(name) and String.valid?(value) and
               String.downcase(name) == "retry-after",
             do: String.trim(value)

        _header ->
          nil
      end)

    case retry_after do
      value when is_binary(value) ->
        parse_retry_after(value)

      _missing ->
        :error
    end
  end

  defp retry_after_seconds(_headers), do: :error

  defp parse_retry_after(value) do
    case Integer.parse(value) do
      {seconds, ""} when seconds >= 0 and seconds <= @maximum_retry_after_seconds ->
        {:ok, seconds}

      _invalid_or_unbounded ->
        parse_retry_after_date(value)
    end
  end

  defp parse_retry_after_date(value) do
    with {{_, _, _}, {_, _, _}} = date <-
           :httpd_util.convert_request_date(String.to_charlist(value)),
         {:ok, naive} <- NaiveDateTime.from_erl(date),
         {:ok, target} <- DateTime.from_naive(naive, "Etc/UTC") do
      seconds = DateTime.diff(target, DateTime.utc_now())

      if seconds <= @maximum_retry_after_seconds,
        do: {:ok, max(seconds, 0)},
        else: :error
    else
      _invalid_date -> :error
    end
  rescue
    ArgumentError -> :error
  catch
    _, _ -> :error
  end

  # Existing library callers keep the list contract. Native API callers opt
  # into errors so an outage is distinguishable from a genuine empty search.
  defp failed(reason, options) do
    ProviderLog.failure(__MODULE__, :lookup, reason)
    if Keyword.get(options, :return_errors, false), do: {:error, reason}, else: []
  end

  defp process_feature(%{
         "geometry" => %{"coordinates" => coordinates},
         "properties" => %{"geocoding" => geocoding}
       })
       when is_map(geocoding) do
    with %Geo.Point{} = point <- safe_coordinates(coordinates) do
      address = process_address(geocoding)
      %Address{address | geom: point, timezone: Provider.timezone(point)}
    else
      _ -> nil
    end
  end

  defp process_feature(_feature), do: nil

  defp safe_coordinates([longitude, latitude]) do
    with {:ok, longitude} <- coordinate(longitude),
         {:ok, latitude} <- coordinate(latitude),
         true <- longitude >= -180 and longitude <= 180,
         true <- latitude >= -90 and latitude <= 90 do
      Provider.coordinates([longitude, latitude])
    else
      _ -> nil
    end
  end

  defp safe_coordinates(_coordinates), do: nil

  defp coordinate(value) when is_number(value), do: {:ok, value}

  defp coordinate(value) when is_binary(value) do
    case Float.parse(value) do
      {number, ""} -> {:ok, number}
      _ -> :error
    end
  end

  defp coordinate(_value), do: :error

  defp process_address(geocoding) do
    %Address{
      country: Map.get(geocoding, "country"),
      locality:
        Map.get(geocoding, "city") || Map.get(geocoding, "town") || Map.get(geocoding, "county"),
      region: Map.get(geocoding, "state"),
      description: description(geocoding),
      postal_code: Map.get(geocoding, "postcode"),
      type: Map.get(geocoding, "type"),
      street: street_address(geocoding),
      origin_id: origin_id(geocoding),
      origin_provider: "nominatim"
    }
  end

  @spec street_address(map()) :: String.t()
  defp street_address(body) do
    road =
      cond do
        Map.has_key?(body, "road") ->
          Map.get(body, "road")

        Map.has_key?(body, "street") ->
          Map.get(body, "street")

        Map.has_key?(body, "pedestrian") ->
          Map.get(body, "pedestrian")

        true ->
          ""
      end

    text(Map.get(body, "housenumber", "")) <> " " <> text(road)
  end

  @address29_classes ["amenity", "shop", "tourism", "leisure"]
  @address29_categories ["office"]

  @spec description(map()) :: String.t()
  defp description(body) do
    description = text(Map.get(body, "name"))
    address = Map.get(body, "address")

    description =
      case Map.get(body, "namedetails") do
        %{"name" => name} when is_binary(name) and name != "" -> name
        _ -> description
      end

    description = if description == "", do: street_address(body), else: description

    if (Map.get(body, "category") in @address29_categories or
          Map.get(body, "class") in @address29_classes) and is_map(address) and
         is_binary(Map.get(address, "address29")) do
      Map.get(address, "address29")
    else
      description
    end
  end

  defp origin_id(geocoding) do
    id = text(Map.get(geocoding, "osm_id"))
    prefix = %{"node" => "N", "way" => "W", "relation" => "R"}[Map.get(geocoding, "osm_type")]
    if prefix && id != "", do: prefix <> id, else: id
  end

  defp lookup_ids(id) do
    # New IDs retain their OSM namespace. Old numeric IDs retain the historical
    # three-namespace lookup because already stored events lack that metadata.
    if Regex.match?(~r/\A[NRW][0-9]+\z/, id), do: id, else: "N#{id},R#{id},W#{id}"
  end

  defp text(value) when is_binary(value), do: value
  defp text(value) when is_number(value), do: to_string(value)
  defp text(_value), do: ""

  defp add_parameter(parameters, options, key, default \\ nil) do
    value = Keyword.get(options, key, default)

    if is_nil(value), do: parameters, else: do_add_parameter(parameters, key, value)
  end

  defp do_add_parameter(parameters, :zoom, zoom), do: parameters ++ [zoom: zoom]

  defp do_add_parameter(parameters, :country_code, country_code),
    do: parameters ++ [countrycodes: country_code]

  defp do_add_parameter(parameters, :api_key, api_key), do: parameters ++ [key: api_key]

  defp api_key do
    Application.get_env(:geospatial, __MODULE__) |> get_in([:api_key])
  end
end

# end of nominatim.ex
