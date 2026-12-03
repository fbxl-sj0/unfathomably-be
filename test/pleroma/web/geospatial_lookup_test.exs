# Project: Unfathomably event venue lookup
# File: geospatial_lookup_test.exs
# Purpose: Exercise lookup failures through the native event and search APIs.
# Responsibilities: Input limits, provider isolation, and non-mutating failures.
# This file does not contact a public geocoder or create production events.

defmodule Pleroma.Web.GeospatialLookupTest do
  use Pleroma.Web.ConnCase

  alias Geospatial.Providers.Nominatim
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.GeospatialLookup

  import ExUnit.CaptureLog

  setup do
    previous_service = Application.get_env(:geospatial, Geospatial.Service)
    previous_provider = Application.get_env(:geospatial, Nominatim)
    Application.put_env(:geospatial, Geospatial.Service, service: Nominatim)

    Application.put_env(:geospatial, Nominatim,
      endpoint: "https://geo-070.example",
      api_key: "private-provider-key"
    )

    on_exit(fn ->
      restore_env(Geospatial.Service, previous_service)
      restore_env(Nominatim, previous_provider)
    end)

    :ok
  end

  test "invalid search values never reach the provider" do
    Tesla.Mock.mock(fn _ -> flunk("invalid query reached HTTP") end)

    for query <- [nil, 7, "", " ", String.duplicate("a", 1025), <<255>>] do
      assert {:error, :invalid_query} = GeospatialLookup.search(query)
    end
  end

  test "invalid venue identifiers never reach the provider" do
    Tesla.Mock.mock(fn _ -> flunk("invalid identifier reached HTTP") end)

    for identifier <- [nil, 7, "", " ", String.duplicate("a", 2049)] do
      assert {:error, :invalid_identifier} = GeospatialLookup.get_by_id(identifier)
    end
  end

  test "a locale cannot inject provider parameters" do
    Tesla.Mock.mock(fn _ -> flunk("invalid locale reached HTTP") end)
    assert {:error, :invalid_query} = GeospatialLookup.search("library", lang: "en&limit=99")
  end

  test "a genuine empty collection is a successful search" do
    Tesla.Mock.mock(fn _ -> provider_response(%{"features" => []}) end)
    assert {:ok, []} = GeospatialLookup.search("library")
  end

  test "provider HTTP failures retain useful diagnostics" do
    Tesla.Mock.mock(fn _ -> provider_response("private upstream response", 503) end)

    log =
      capture_log(fn -> assert {:error, :unavailable} = GeospatialLookup.search("library") end)

    assert log =~ "503"
    refute log =~ "private upstream response"
  end

  test "transport failures do not masquerade as empty results" do
    Tesla.Mock.mock(fn _ -> {:error, :timeout} end)

    log =
      capture_log(fn -> assert {:error, :unavailable} = GeospatialLookup.search("library") end)

    assert log =~ "transport_error"
  end

  test "the search API returns a declared provider-unavailable response" do
    %{conn: conn} = oauth_access(["read"])
    Tesla.Mock.mock(fn _ -> provider_response("limited", 429) end)
    conn = get(conn, "/api/v1/pleroma/search/location", %{"q" => "library"})
    assert %{"error" => _} = json_response_and_validate_schema(conn, 503)
  end

  test "the search API rejects blank queries" do
    %{conn: conn} = oauth_access(["read"])
    Tesla.Mock.mock(fn _ -> flunk("blank query reached HTTP") end)
    conn = get(conn, "/api/v1/pleroma/search/location", %{"q" => " "})
    assert %{"error" => _} = json_response_and_validate_schema(conn, 400)
  end

  test "HTTP search maps the locale and rejects caller-selected provider parameters" do
    %{conn: conn} = oauth_access(["read"])
    owner = self()

    Tesla.Mock.mock(fn %{url: url} ->
      send(owner, {:provider_request, url})
      provider_response(%{"features" => []})
    end)

    valid = get(conn, "/api/v1/pleroma/search/location", %{"q" => "library", "locale" => "fr"})
    assert [] = json_response_and_validate_schema(valid, 200)
    assert_receive {:provider_request, url}
    uri = URI.parse(url)
    query = URI.decode_query(uri.query)
    assert uri.host == "geo-070.example"
    assert query["accept-language"] == "fr"
    assert query["key"] == "private-provider-key"
    Tesla.Mock.mock(fn _ -> flunk("unadvertised parameters reached the provider") end)
    %{conn: conn} = oauth_access(["read"])

    conn =
      get(conn, "/api/v1/pleroma/search/location", %{
        "q" => "library",
        "locale" => "fr",
        "endpoint" => "https://attacker.invalid",
        "api_key" => "caller-key"
      })

    assert %{"error" => _} = json_response_and_validate_schema(conn, 400)
  end

  test "creating an event cannot silently lose a venue during an outage" do
    %{conn: conn} = oauth_access(["write"])
    Tesla.Mock.mock(fn _ -> provider_response("unavailable", 503) end)
    before_count = Repo.aggregate(Activity, :count)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/pleroma/events", event_params("R123"))

    assert %{"error" => _} = json_response_and_validate_schema(conn, 503)
    assert Repo.aggregate(Activity, :count) == before_count
  end

  test "a missing selected venue is reported without creating an event" do
    %{conn: conn} = oauth_access(["write"])
    Tesla.Mock.mock(fn _ -> provider_response(%{"features" => []}) end)
    before_count = Repo.aggregate(Activity, :count)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/pleroma/events", event_params("R123"))

    assert %{"error" => _} = json_response_and_validate_schema(conn, 422)
    assert Repo.aggregate(Activity, :count) == before_count
  end

  test "failed venue replacement leaves the original event unchanged" do
    %{conn: conn, user: user} = oauth_access(["write"])

    {:ok, activity} =
      CommonAPI.event(user, %{
        name: "Original event",
        status: "Existing description",
        start_time: ~U[2030-01-01 12:00:00Z]
      })

    object = Object.normalize(activity, fetch: false)
    original = Repo.get!(Object, object.id)
    Tesla.Mock.mock(fn _ -> provider_response("unavailable", 503) end)

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> put("/api/v1/pleroma/events/#{activity.id}", %{
        "name" => "Must not persist",
        "location_id" => "R123"
      })

    assert %{"error" => _} = json_response_and_validate_schema(conn, 503)
    assert Repo.get!(Object, original.id).data == original.data
  end

  defp event_params(identifier) do
    %{
      "name" => "Venue outage fixture",
      "status" => "A selected venue must survive validation",
      "start_time" => "2030-01-01T12:00:00Z",
      "location_id" => identifier
    }
  end

  defp restore_env(key, nil), do: Application.delete_env(:geospatial, key)
  defp restore_env(key, value), do: Application.put_env(:geospatial, key, value)

  # Tesla's JSON middleware consumes the encoded wire body, not a decoded map.
  defp provider_response(body, status \\ 200),
    do: %Tesla.Env{
      status: status,
      body: Jason.encode!(body),
      headers: [{"content-type", "application/json"}]
    }
end

# end of geospatial_lookup_test.exs
