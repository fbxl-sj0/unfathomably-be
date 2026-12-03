# Project: Unfathomably BE
# File: notification_controller.ex
# Purpose: Handle explicit notification read acknowledgements.
# Notification persistence and stream publication belong to the domain modules.
#
# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.PleromaAPI.NotificationController do
  use Pleroma.Web, :controller

  alias Pleroma.Notification

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    Pleroma.Web.Plugs.OAuthScopesPlug,
    %{scopes: ["write:notifications"]} when action == :mark_as_read
  )

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.PleromaNotificationOperation

  def mark_as_read(%{assigns: %{user: user}} = conn, params) do
    params = request_params(conn, params)

    # Choose the operation by field presence before interpreting its value.
    # A bad single ID must never fall through to a bulk acknowledgement.
    case {fetch_param(params, :id), fetch_param(params, :max_id)} do
      {{:ok, id}, :error} -> acknowledge(conn, id, &Notification.read_one(user, &1))
      {:error, {:ok, id}} -> acknowledge(conn, id, &Notification.set_read_up_to(user, &1))
      {:error, :error} -> bad_request(conn, "Notification id is required")
      _ -> bad_request(conn, "Provide either id or max_id")
    end
  end

  defp acknowledge(conn, value, write) do
    with {:ok, id} <- Notification.parse_id(value),
         {:ok, _} <- write.(id) do
      json(conn, "ok")
    else
      :error -> bad_request(conn, "Invalid notification id")
      {:error, message} when is_binary(message) -> bad_request(conn, message)
      _ -> bad_request(conn, "Cannot mark notification as read")
    end
  end

  defp bad_request(conn, message) do
    conn
    |> put_status(:bad_request)
    |> json(%{"error" => message})
  end

  defp request_params(%{body_params: body_params}, params) do
    Map.merge(params || %{}, body_params || %{})
  end

  defp fetch_param(params, key) do
    case Map.fetch(params, Atom.to_string(key)) do
      :error -> Map.fetch(params, key)
      result -> result
    end
  end
end

# end of notification_controller.ex
