# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: status_controller.ex
# Purpose: Authorize and return administrative status operations.
# This file does not define ordinary reader or federation visibility rules.

defmodule Pleroma.Web.AdminAPI.StatusController do
  use Pleroma.Web, :controller

  alias Pleroma.Activity
  alias Pleroma.ModerationLog
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  require Logger

  plug(Pleroma.Web.ApiSpec.CastAndValidate)
  plug(OAuthScopesPlug, %{scopes: ["admin:read:statuses"]} when action in [:index, :show])

  plug(
    OAuthScopesPlug,
    %{scopes: ["admin:write:statuses"]} when action in [:update, :delete]
  )

  action_fallback(Pleroma.Web.AdminAPI.FallbackController)

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.Admin.StatusOperation

  def index(%{assigns: %{user: admin}} = conn, params) do
    activities =
      ActivityPub.fetch_statuses(nil, %{
        godmode: params.godmode,
        local_only: params.local_only,
        limit: params.page_size,
        offset: (params.page - 1) * params.page_size,
        exclude_reblogs: not params.with_reblogs
      })

    render(conn, "index.json", activities: activities, as: :activity, for: admin)
  end

  def show(%{assigns: %{user: admin}} = conn, %{id: id}) do
    with %Activity{} = activity <- Activity.get_by_id_with_object(id),
         %{} = status <-
           Pleroma.Web.AdminAPI.StatusView.render("show.json", %{activity: activity, for: admin}) do
      json(conn, status)
    else
      nil -> {:error, :not_found}
    end
  end

  def update(%{assigns: %{user: admin}, body_params: params} = conn, %{id: id}) do
    params = scope_params(params)

    with {:ok, activity} <- CommonAPI.update_activity_scope(id, params) do
      ModerationLog.insert_log(%{
        action: "status_update",
        actor: admin,
        subject: activity,
        sensitive: params[:sensitive],
        visibility: params[:visibility]
      })

      # Administrative scope changes can legitimately leave a post private.
      # Normal reader rendering must not turn that successful edit into a
      # null response; use the explicit moderation boundary instead.
      case MastodonAPI.StatusView.render_for_moderation(%{activity: activity, for: admin}) do
        %{} = status -> json(conn, status)
        nil -> {:error, :not_found}
      end
    end
  end

  # Cast request bodies may use string or atom keys. Normalize only the two
  # declared scope fields, preserve false values and never create input atoms.
  defp scope_params(params) do
    Enum.reduce([:sensitive, :visibility], %{}, fn key, result ->
      case Map.fetch(params, key) do
        {:ok, value} ->
          Map.put(result, key, value)

        :error ->
          case Map.fetch(params, Atom.to_string(key)) do
            {:ok, value} -> Map.put(result, key, value)
            :error -> result
          end
      end
    end)
  end

  def delete(%{assigns: %{user: user}} = conn, %{id: id}) do
    with {:ok, %Activity{}} <- CommonAPI.delete(id, user) do
      json(conn, %{})
    end
  end
end

# End of status_controller.ex.
