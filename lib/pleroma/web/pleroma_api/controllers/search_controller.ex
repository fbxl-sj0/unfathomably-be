# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: search_controller.ex. Serve native location search with validated inputs and explicit provider failures. Does not accept caller-selected endpoints or provider credentials.

defmodule Pleroma.Web.PleromaAPI.SearchController do
  use Pleroma.Web, :controller

  alias Pleroma.Web.GeospatialLookup
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(OAuthScopesPlug, %{scopes: [], op: :&, allow_any_scope: true} when action in [:location])

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.PleromaSearchOperation

  def location(conn, %{q: query} = params) do
    # Only documented API parameters become provider options. Endpoint and
    # credential overrides remain operator configuration, not request input.
    options = params |> Map.take([:type]) |> Map.to_list()
    options = if params[:locale], do: Keyword.put(options, :lang, params[:locale]), else: options

    case GeospatialLookup.search(query, options) do
      {:ok, result} ->
        render(conn, "index_locations.json", locations: result)

      {:error, :invalid_query} ->
        render_error(conn, :bad_request, "Invalid location query or locale")

      {:error, :unavailable} ->
        render_error(conn, :service_unavailable, "Location search is temporarily unavailable")
    end
  end
end

# end of search_controller.ex
