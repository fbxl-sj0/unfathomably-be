# Unfathomably application settings API
# File: settings_controller.ex
# Purpose: expose OAuth-scoped per-application JSON settings.
# Responsibilities: validate requests and render settings operation results.
# Persistence, merge semantics and cache coherence belong to ApplicationSettings.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.PleromaAPI.SettingsController do
  use Pleroma.Web, :controller

  alias Pleroma.User.ApplicationSettings
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    OAuthScopesPlug,
    %{scopes: ["write:accounts"]} when action in [:update]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:accounts"]} when action in [:show]
  )

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.PleromaSettingsOperation

  @doc "GET /api/v1/pleroma/settings/:app"
  def show(%{assigns: %{user: user}} = conn, %{app: app} = _params) do
    render_settings(conn, ApplicationSettings.fetch(user, app))
  end

  @doc "PATCH /api/v1/pleroma/settings/:app"
  def update(%{assigns: %{user: user}, body_params: body_params} = conn, %{app: app} = _params) do
    render_settings(conn, ApplicationSettings.update(user, app, body_params))
  end

  defp render_settings(conn, {:ok, settings}), do: json(conn, settings)

  defp render_settings(conn, {:error, :not_found}) do
    conn
    |> put_status(:not_found)
    |> json(%{error: "Record not found"})
  end

  defp render_settings(conn, {:error, %Ecto.Changeset{}}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Could not update application settings"})
  end
end

# end of settings_controller.ex
