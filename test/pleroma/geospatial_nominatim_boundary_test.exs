# Project: Unfathomably geospatial provider boundary
# File: geospatial_nominatim_boundary_test.exs
# Purpose: Protect geocoding privacy, query boundaries, and OSM identity.
# Responsibilities: Wire encoding, malformed data, and legacy callback behavior.
# This file does not contact public Nominatim or test other providers' formats.

defmodule Pleroma.GeospatialNominatimBoundaryTest do
  use Pleroma.DataCase

  alias Geospatial.Address
  alias Geospatial.Providers.Nominatim

  import ExUnit.CaptureLog

  setup do
    previous = Application.get_env(:geospatial, Nominatim)

    Application.put_env(:geospatial, Nominatim,
      endpoint: "https://geo-070.example",
      api_key: "secret&extra=credential"
    )

    on_exit(fn ->
      if is_nil(previous),
        do: Application.delete_env(:geospatial, Nominatim),
        else: Application.put_env(:geospatial, Nominatim, previous)
    end)

    :ok
  end

  test "query values and credentials cannot inject additional parameters" do
    owner = self()

    Tesla.Mock.mock(fn %{url: url} ->
      send(owner, {:provider_request, url})
      provider_response(%{"features" => []})
    end)

    assert [] = Nominatim.search("library&limit=999+annex")
    assert_receive {:provider_request, url}
    query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    assert query["q"] == "library&limit=999+annex"
    assert query["limit"] == "10"
    assert query["key"] == "secret&extra=credential"
    refute Map.has_key?(query, "extra")
  end

  test "provider errors do not log locations, endpoint URLs, secrets, or bodies" do
    Tesla.Mock.mock(fn _ -> provider_response("sensitive provider body", 503) end)

    log = capture_log(fn -> assert [] = Nominatim.search("123 private street") end)
    assert log =~ "503"

    for private <- ["123 private street", "geo-070.example", "secret", "sensitive provider body"] do
      refute log =~ private
    end
  end

  for {kind, prefix} <- [{"node", "N"}, {"way", "W"}, {"relation", "R"}] do
    test "#{kind} identifiers retain their OSM namespace" do
      item = feature(%{"osm_type" => unquote(kind)})
      Tesla.Mock.mock(fn _ -> provider_response(%{"features" => [item]}) end)
      assert [%Address{origin_id: identifier}] = Nominatim.search("library")
      assert identifier == unquote(prefix) <> "123"
    end
  end

  test "qualified lookup requests only the selected OSM object" do
    owner = self()

    Tesla.Mock.mock(fn %{url: url} ->
      send(owner, {:provider_request, url})
      provider_response(%{"features" => []})
    end)

    assert [] = Nominatim.get_by_id("R123")
    assert_receive {:provider_request, url}
    query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    assert query["osm_ids"] == "R123"
  end

  test "legacy numeric identifiers retain the three-namespace fallback" do
    owner = self()

    Tesla.Mock.mock(fn %{url: url} ->
      send(owner, {:provider_request, url})
      provider_response(%{"features" => []})
    end)

    assert [] = Nominatim.get_by_id("123")
    assert_receive {:provider_request, url}
    query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    assert query["osm_ids"] == "N123,R123,W123"
  end

  test "an office without address or namedetails remains usable" do
    item = feature(%{"category" => "office", "address" => nil, "namedetails" => nil})
    Tesla.Mock.mock(fn _ -> provider_response(%{"features" => [item]}) end)
    assert [%Address{description: "Library"}] = Nominatim.search("library")
  end

  test "one malformed feature cannot discard its valid neighbor" do
    Tesla.Mock.mock(fn _ ->
      provider_response(%{"features" => [%{"geometry" => nil}, feature()]})
    end)

    log = capture_log(fn -> assert [%Address{}] = Nominatim.search("library") end)
    assert log =~ "malformed"
  end

  test "invalid coordinates return an explicit error to opted-in callers" do
    item = Map.put(feature(), "geometry", %{"coordinates" => [181, 91]})
    Tesla.Mock.mock(fn _ -> provider_response(%{"features" => [item]}) end)
    assert {:error, _} = Nominatim.search("library", return_errors: true)
  end

  test "numeric coordinate strings and house numbers remain usable" do
    item =
      feature(%{"housenumber" => 12, "road" => "Library Street"})
      |> Map.put("geometry", %{"coordinates" => ["0.0", "0.0"]})

    Tesla.Mock.mock(fn _ -> provider_response(%{"features" => [item]}) end)

    assert [%Address{street: "12 Library Street", geom: %Geo.Point{coordinates: coordinates}}] =
             Nominatim.search("library")

    assert coordinates == {0.0, 0.0}
  end

  test "legacy callers still receive an empty list on provider failure" do
    Tesla.Mock.mock(fn _ -> provider_response("limited", 429) end)
    assert [] = Nominatim.search("library")
  end

  test "a bounded Retry-After allows a limited Nominatim retry" do
    requests = :atomics.new(1, [])

    Tesla.Mock.mock(fn _request ->
      case :atomics.add_get(requests, 1, 1) do
        1 -> %Tesla.Env{status: 429, body: "limited", headers: [{"retry-after", "0"}]}
        _ -> provider_response(%{"features" => []})
      end
    end)

    assert [] = Nominatim.search("library", endpoint: "https://nominatim.openstreetmap.org")
    assert :atomics.get(requests, 1) == 2
  end

  test "an HTTP-date Retry-After allows a limited Nominatim retry" do
    requests = :atomics.new(1, [])

    retry_after =
      DateTime.utc_now()
      |> DateTime.add(2, :second)
      |> Calendar.strftime("%a, %d %b %Y %H:%M:%S GMT")

    Tesla.Mock.mock(fn _request ->
      case :atomics.add_get(requests, 1, 1) do
        1 -> %Tesla.Env{status: 429, body: "limited", headers: [{"retry-after", retry_after}]}
        _ -> provider_response(%{"features" => []})
      end
    end)

    assert [] = Nominatim.search("library", endpoint: "https://nominatim.openstreetmap.org")
    assert :atomics.get(requests, 1) == 2
  end

  test "transient public Nominatim transport failures retry within the bounded budget" do
    requests = :atomics.new(1, [])

    Tesla.Mock.mock(fn _request ->
      case :atomics.add_get(requests, 1, 1) do
        1 -> {:error, :timeout}
        _ -> provider_response(%{"features" => []})
      end
    end)

    assert [] = Nominatim.search("library", endpoint: "https://nominatim.openstreetmap.org")
    assert :atomics.get(requests, 1) == 2
  end

  test "unbounded Retry-After values are not retried" do
    requests = :atomics.new(1, [])

    Tesla.Mock.mock(fn _request ->
      :atomics.add(requests, 1, 1)
      %Tesla.Env{status: 429, body: "limited", headers: [{"retry-after", "31"}]}
    end)

    assert [] = Nominatim.search("library", endpoint: "https://nominatim.openstreetmap.org")
    assert :atomics.get(requests, 1) == 1
  end

  test "rate-limited responses retry no more than twice" do
    requests = :atomics.new(1, [])

    Tesla.Mock.mock(fn _request ->
      :atomics.add(requests, 1, 1)
      %Tesla.Env{status: 429, body: "limited", headers: [{"retry-after", "0"}]}
    end)

    assert [] = Nominatim.search("library", endpoint: "https://nominatim.openstreetmap.org")
    assert :atomics.get(requests, 1) == 3
  end

  defp feature(extra \\ %{}) do
    %{
      "geometry" => %{"coordinates" => [0, 0]},
      "properties" => %{
        "geocoding" => Map.merge(%{"osm_id" => 123, "name" => "Library"}, extra)
      }
    }
  end

  defp provider_response(body, status \\ 200),
    do: %Tesla.Env{
      status: status,
      body: Jason.encode!(body),
      headers: [{"content-type", "application/json"}]
    }
end

# end of geospatial_nominatim_boundary_test.exs
