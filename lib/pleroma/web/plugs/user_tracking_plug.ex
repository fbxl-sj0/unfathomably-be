# Project: Unfathomably BE local account activity
# File: user_tracking_plug.ex
# Purpose: Refresh local authenticated account activity at a bounded cadence.
# Responsibilities: Local active-account filtering and connection assignment.
# This file does not track remote actor activity or authorize staff requests.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.UserTrackingPlug do
  alias Pleroma.User

  import Plug.Conn, only: [assign: 3]

  @update_interval :timer.hours(24)

  def init(opts), do: opts

  # Remote actors never pass through the local-account activity updater, even
  # when a stale or synthetic authenticated assignment reaches this plug.
  def call(
        %{assigns: %{user: %User{id: id, local: true, is_active: true} = user}} = conn,
        _
      )
      when not is_nil(id) do
    with true <- needs_update?(user),
         {:ok, user} <- User.update_last_active_at(user) do
      assign(conn, :user, user)
    else
      _ -> conn
    end
  end

  def call(conn, _), do: conn

  defp needs_update?(%User{last_active_at: nil}), do: true

  defp needs_update?(%User{last_active_at: last_active_at}) do
    NaiveDateTime.diff(NaiveDateTime.utc_now(), last_active_at, :millisecond) >= @update_interval
  end
end

# End of user_tracking_plug.ex
