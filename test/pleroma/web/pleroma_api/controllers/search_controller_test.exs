# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: search_controller_test.exs. Exercise native geocoding response contracts with isolated HTTP fixtures. Does not call a public geocoder.

defmodule Pleroma.Web.PleromaAPI.SearchControllerTest do
  use Pleroma.Web.ConnCase
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory
  import Mock

  test "GET /api/v1/pleroma/search/location" do
    # The bounded QA image has no worldwide timezone data. Keep this response
    # contract deterministic while the provider's coordinate parsing stays real.
    with_mock TzWorld, [:passthrough],
      timezone_at: fn
        %Geo.Point{coordinates: {45.7285348, 38.212263}} -> {:ok, "Asia/Tehran"}
        point -> :meck.passthrough([point])
      end do
      Tesla.Mock.mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)

      user = insert(:user)
      %{conn: conn} = oauth_access([], user: user)

      conn =
        conn
        |> get("/api/v1/pleroma/search/location?q=Benis")

      assert [result | _] = json_response_and_validate_schema(conn, 200)

      assert result == %{
               "country" => "Iran",
               "description" => "Benis",
               "geom" => %{"coordinates" => [45.7285348, 38.212263], "srid" => 4326},
               "locality" => "بخش مرکزی",
               "origin_id" => "N3726208425",
               "origin_provider" => "nominatim",
               "postal_code" => nil,
               "region" => "East Azerbaijan Province",
               "street" => " ",
               "timezone" => "Asia/Tehran",
               "type" => "city",
               "url" => nil
             }
    end
  end
end

# end of search_controller_test.exs
