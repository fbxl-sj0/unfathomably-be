# Project: Unfathomably marker API
# File: marker_controller.ex
# Purpose: Read and atomically save authenticated timeline positions.
# Responsibilities: OAuth-scoped requests and ordinary validation responses.
# This file does not acknowledge notifications outside the marker transaction.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.MarkerController do
  use Pleroma.Web, :controller
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:statuses"]}
    when action == :index
  )

  plug(OAuthScopesPlug, %{scopes: ["write:statuses"]} when action == :upsert)

  action_fallback(Pleroma.Web.MastodonAPI.FallbackController)

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.MarkerOperation

  # GET /api/v1/markers
  def index(%{assigns: %{user: user}} = conn, params) do
    markers = Pleroma.Marker.get_markers(user, params[:timeline])
    render(conn, "markers.json", %{markers: markers})
  end

  # POST /api/v1/markers
  def upsert(%{assigns: %{user: user}, body_params: params} = conn, _) do
    with {:ok, result} <-
           Pleroma.Marker.upsert(user, params, mark_notifications_read: true),
         markers <- Map.values(result) do
      render(conn, "markers.json", %{markers: markers})
    else
      {:error, _operation, %Ecto.Changeset{} = changeset, _changes} ->
        {:error, changeset}

      error ->
        error
    end
  end
end

# end of marker_controller.ex
