# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: event_view.ex. Renders attendance requests and cached calendar exports.
# Does not fetch remote events or authorize attendance and calendar access.

defmodule Pleroma.Web.PleromaAPI.EventView do
  use Pleroma.Web, :view

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.PleromaAPI.EventCalendar

  def render("participation_requests.json", %{activities: activities} = opts) do
    render_many(
      activities,
      __MODULE__,
      "participation_request.json",
      Map.delete(opts, :activities)
    )
  end

  def render("participation_request.json", %{activity: activity} = opts) do
    user = CommonAPI.get_user(activity.data["actor"])

    %{
      account:
        AccountView.render("show.json", %{
          user: user,
          for: opts[:for]
        }),
      participation_message: activity.data["participationMessage"]
    }
  end

  def render("show.ics", %{activity: %Activity{actor: actor_ap_id} = activity}) do
    with %Object{} = object <- Object.normalize(activity, fetch: false),
         %User{} = user <- User.get_cached_by_ap_id(actor_ap_id) do
      EventCalendar.encode(object, user)
    else
      _ -> {:error, :not_found}
    end
  end
end

# end of event_view.ex
