# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.AdminAPI.FederationHealthController do
  use Pleroma.Web, :controller

  alias Pleroma.Instances.Health
  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(OAuthScopesPlug, %{scopes: ["admin:read"]} when action in [:show])
  plug(OAuthScopesPlug, %{scopes: ["admin:write"]} when action in [:reset])

  def show(conn, _params) do
    json(conn, Health.snapshot())
  end

  def reset(conn, %{"host" => host}) when is_binary(host) and byte_size(host) <= 2_048 do
    case Instances.reset_delivery_circuit(host, source: "admin_federation_health") do
      {:ok, %Instance{host: normalized_host}} ->
        json(conn, %{host: normalized_host, reset: true})

      {:error, nil} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "Invalid remote host"})

      {:error, _reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: "Could not reset delivery circuit"})
    end
  end

  def reset(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "A remote host is required"})
  end
end
