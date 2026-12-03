# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably moderation API
# File: status_view.ex
# Purpose: Enrich stored statuses for authenticated moderation inspection.
# Responsibilities: Preserve unavailable results and attach admin accounts.
# This file does not authorize requests or bypass nested quote permissions.

defmodule Pleroma.Web.AdminAPI.StatusView do
  use Pleroma.Web, :view

  alias Pleroma.Web.AdminAPI
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI

  defdelegate merge_account_views(user), to: AdminAPI.AccountView

  def render("index.json", %{total: total} = opts) do
    %{total: total, activities: safe_render_many(opts.activities, __MODULE__, "show.json", opts)}
  end

  def render("index.json", opts) do
    safe_render_many(opts.activities, __MODULE__, "show.json", opts)
  end

  def render("show.json", %{activity: %{data: %{"object" => _object}} = activity} = opts) do
    # The normal renderer deliberately returns nil for a deleted or missing
    # object. Preserve that result; do not turn an ordinary unavailable post
    # into a BadMapError while enriching an admin response.
    case MastodonAPI.StatusView.render_for_moderation(opts) do
      %{} = status ->
        user = CommonAPI.get_user(activity.data["actor"] || activity.actor)
        Map.put(status, :account, merge_account_views(user))

      nil ->
        nil
    end
  end
end

# End of status_view.ex.
